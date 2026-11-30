import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosman/data/models.dart';
import 'package:kosman/data/schema.dart';
import 'package:kosman/data/store.dart';
import 'package:kosman/services/import_excel.dart';
import 'package:kosman/services/reminders.dart';
import 'package:kosman/services/whatsapp.dart';

void main() {
  late Store store;
  setUp(() => store = Store(KosmanDatabase(NativeDatabase.memory())));
  tearDown(() => store.db.close());

  test(
    'file contoh lama terbaca sebagai delapan profil tanpa formula palsu',
    () async {
      const sample = String.fromEnvironment('KOSMAN_V3_XLSX');
      if (sample.isEmpty) return;
      final sheets = readImportWorkbook(await File(sample).readAsBytes());
      final sheet = sheets.single;
      final header = sheet.headerIndex(ImportKind.tenants);
      final rows = sheet.inputs(
        ImportKind.tenants,
        header,
        sheet.mapping(ImportKind.tenants, header),
      );
      expect(rows, hasLength(8));
      expect(
        rows.every((r) => r.formulas.isEmpty && r.value('name').isNotEmpty),
        isTrue,
      );
      final result = await store.processImport(rows, preview: false);
      expect(
        result.every((r) => r.disposition == ImportDisposition.ready),
        isTrue,
        reason: result.map((r) => r.message).join('\n'),
      );
      expect(await store.tenants(), hasLength(8));
    },
  );

  test('judul Excel di baris kedua dan urutan kolom bebas', () {
    final workbook = Excel.createExcel();
    final sheet = workbook['Sheet1'];
    sheet.appendRow([TextCellValue('Daftar penghuni')]);
    sheet.appendRow([
      TextCellValue('WA'),
      TextCellValue('Notes custom'),
      TextCellValue('Nama lengkap'),
    ]);
    sheet.appendRow([
      TextCellValue('081234567890'),
      TextCellValue('tes'),
      TextCellValue('Rina'),
    ]);
    final bytes = workbook.encode()!;
    final import = readImportWorkbook(Uint8List.fromList(bytes)).single;
    final header = import.headerIndex(ImportKind.tenants);
    final mapping = import.mapping(ImportKind.tenants, header);
    expect(header, 1);
    final row = import.inputs(ImportKind.tenants, header, {
      ...mapping,
      'notes': 1,
    }).single;
    expect(row.number, 3);
    expect(row.value('name'), 'Rina');
    expect(row.value('phone'), '081234567890');
    expect(row.value('notes'), 'tes');
  });

  test(
    'impor kamar dan sewa mingguan, pembayaran, deposit, perbaikan baris, ulang',
    () async {
      final start = '${monthNow()}-01';
      final firstEnd = leaseEnd(start, LeaseUnit.weekly, 1);
      final end = leaseEnd(start, LeaseUnit.weekly, 2);
      final input = [
        ImportInput('Kamar', 2, ImportKind.rooms, {
          'name': 'A1',
          'property': 'Kos Cendana',
          'weekly_rate': 'Rp450.000',
        }),
        ImportInput('Penghuni', 2, ImportKind.tenants, {
          'name': 'Rina',
          'phone': '081234567890',
          'property': 'Kos Cendana',
          'room': 'A1',
          'unit': 'Mingguan',
          'start': start,
          'duration': '2',
          'first_end': firstEnd,
          'received': 'Rp 300.000',
          'paid_date': today(),
          'method': 'Transfer',
          'deposit': '100.000',
          'deposit_date': today(),
        }),
        ImportInput('Penghuni', 3, ImportKind.tenants, {
          'name': 'Bayu',
          'property': 'Kos Cendana',
          'room': 'A1',
          'start': start,
          'end': end,
          'unit': 'mingguan',
        }),
      ];
      final preview = await store.processImport(
        input,
        allowNewProperties: true,
        preview: true,
      );
      expect(preview.map((r) => r.disposition), [
        ImportDisposition.ready,
        ImportDisposition.ready,
        ImportDisposition.issue,
      ]);
      expect(preview.last.message, contains('bertabrakan'));
      expect(await store.properties(), isEmpty);
      final rescinded = await store.processImport(
        input,
        allowNewProperties: true,
        preview: false,
      );
      expect(rescinded.last.disposition, ImportDisposition.issue);
      expect(await store.properties(), isEmpty);
      final committed = await store.processImport(
        input,
        allowNewProperties: true,
        preview: false,
        onlyValid: true,
      );
      expect(committed.map((r) => r.disposition), [
        ImportDisposition.ready,
        ImportDisposition.ready,
        ImportDisposition.issue,
      ]);
      final lease = (await store.rentals()).single;
      final bill = (await store.bills()).single;
      expect(lease.str('cadence'), 'weekly');
      expect(lease.str('end'), end);
      expect(bill.str('period'), '$start/$firstEnd');
      expect(bill.num('balance'), 150000);
      expect((await store.summary()).received, 300000);
      expect((await store.summary()).deposits, 100000);
      expect(await store.batchCandidates(monthNow()), isEmpty);
      await store.createBill(
        rental: lease.id,
        period: '${nextDay(firstEnd)}/$end',
        due: nextDay(firstEnd),
        amount: 450000,
      );
      await expectLater(
        store.createBill(
          rental: lease.id,
          period: '${addDays(firstEnd, -1)}/$end',
          due: today(),
          amount: 450000,
        ),
        throwsA(isA<KosmanError>()),
      );
      final repeat = await store.processImport(
        input.take(2).toList(),
        allowNewProperties: true,
        preview: false,
      );
      expect(
        repeat.every((r) => r.disposition == ImportDisposition.skipped),
        isTrue,
      );
      expect(await store.tenants(), hasLength(1));
      expect(await store.payments(), hasLength(1));
      expect(await store.cashEntries(), hasLength(1));
    },
  );

  test(
    'survei, jadwal checkout, dan perawatan terhubung ke kalender',
    () async {
      final prop = await store.saveProperty(
        name: 'Kos Cendana',
        address: '',
        notes: '',
      );
      final room = await store.saveRoom(
        property: prop,
        name: 'A1',
        rate: 0,
        dailyRate: 80000,
        notes: '',
      );
      final visit = today();
      await store.saveProspect(
        name: 'Yuni',
        phone: '081234567891',
        room: room,
        desired: visit,
        visit: visit,
        notes: '',
      );
      final prospect = (await store.prospects()).single;
      expect(
        (await store.calendarEntries(monthNow())).single.str('kind'),
        'Survei',
      );
      expect((await reminders(store)).first.bucket, 'Survei');
      expect(
        (await reminderSchedule(
          store,
          current: visit,
          leadDays: {0},
        )).single.payload,
        'prospect:${prospect.id}',
      );
      expect(
        reminderMessage(MessageKind.visit, prospect, 'Kosman'),
        contains(dateLabel(visit)),
      );
      final lease = await store.registerLease(
        name: 'Yuni',
        phone: '081234567891',
        room: room,
        start: visit,
        end: visit,
        unit: LeaseUnit.daily,
        rate: 80000,
        firstAmount: 80000,
        due: visit,
        prospect: prospect.id,
      );
      await store.planCheckout(lease, visit);
      await store.saveMaintenance(
        room: room,
        title: 'AC',
        priority: 'Sedang',
        status: 'Dilaporkan',
        estimate: 0,
        actual: 0,
        paid: false,
        notes: '',
        scheduled: visit,
      );
      expect((await store.prospects()).single.str('status'), 'converted');
      final agenda = await store.calendarEntries(monthNow(), property: prop);
      expect(agenda.map((r) => r.str('kind')).toSet(), {
        'Masuk',
        'Akhir sewa',
        'Checkout',
        'Tagihan',
        'Perawatan',
      });
      expect(
        agenda.firstWhere((r) => r.str('kind') == 'Checkout').str('detail'),
        'Terjadwal',
      );
      await store.checkout(
        rental: lease,
        date: visit,
        allowDebt: true,
        returnDeposit: false,
      );
      expect(
        (await store.calendarEntries(
          monthNow(),
          property: prop,
        )).firstWhere((r) => r.str('kind') == 'Checkout').str('detail'),
        'Selesai',
      );
    },
  );

  test('migrasi database dan pemulihan cadangan v0.3', () async {
    final database = KosmanDatabase(
      NativeDatabase.memory(
        setup: (db) {
          for (final entry in schema.entries) {
            if (v4NewTables.contains(entry.key)) continue;
            var statement = entry.value;
            statement = statement.replaceAll(
              RegExp(
                r'monthly_rate INTEGER, daily_rate INTEGER NOT NULL DEFAULT 0, weekly_rate INTEGER NOT NULL DEFAULT 0,',
              ),
              '',
            );
            statement = statement.replaceAll(
              "cadence TEXT NOT NULL DEFAULT 'monthly', checkout_plan TEXT NOT NULL DEFAULT '',",
              '',
            );
            statement = statement.replaceAll(
              "scheduled TEXT NOT NULL DEFAULT '',",
              '',
            );
            db.execute(statement);
          }
          db.execute(
            "INSERT INTO properties VALUES('p','Kos Lama','','',0,'2026-01-01')",
          );
          db.execute(
            "INSERT INTO rooms VALUES('r','p','101',1000000,'',0,'2026-01-01')",
          );
          db.execute('PRAGMA user_version=1');
        },
      ),
    );
    addTearDown(database.close);
    final old = Store(database);
    expect(roomRate((await old.rooms()).single, LeaseUnit.monthly), 1000000);
    final snapshot = await old.snapshot();
    for (final table in v4NewTables) {
      snapshot.remove(table);
    }
    for (final table in v4AddedColumns.entries) {
      for (final row in snapshot[table.key]!) {
        row.removeWhere((key, _) => table.value.containsKey(key));
      }
    }
    await store.replaceSnapshot(snapshot);
    expect(roomRate((await store.rooms()).single, LeaseUnit.monthly), 1000000);
    expect(await store.prospects(), isEmpty);
  });
}
