import 'dart:typed_data';
import 'package:drift/native.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosman/data/models.dart';
import 'package:kosman/data/store.dart';
import 'package:kosman/services/import_excel.dart';
import 'package:kosman/services/reminders.dart';
import 'package:kosman/services/whatsapp.dart';

void main() {
  late Store store;
  setUp(() => store = Store(KosmanDatabase(NativeDatabase.memory())));
  tearDown(() => store.db.close());
  Future<String> property() =>
      store.saveProperty(name: 'Kos Uji', address: '', notes: '');
  Future<String> room(String property, String name) => store.saveRoom(
    property: property,
    name: name,
    rate: 1500000,
    notes: 'AC',
  );

  test(
    'registrasi terpadu commit, rollback ketika konflik, pembayaran dan deposit',
    () async {
      final p = await property();
      final r = await room(p, '101');
      final start = today();
      final lease = await store.registerLease(
        name: 'Raka',
        phone: '08123456789',
        identity: 'ID-01',
        room: r,
        start: start,
        end: endAfterMonths(start, 1),
        rate: 1500000,
        firstAmount: 1500000,
        due: start,
        deposit: 250000,
        payment: PayChoice.partial,
        partialAmount: 500000,
        method: 'Transfer',
      );
      final rental = (await store.rentals()).single;
      expect(rental.id, lease);
      expect(
        await store.setting('tenant_identity_${rental.str('tenant_id')}'),
        'ID-01',
      );
      final invoice = (await store.bills()).single;
      expect(invoice.num('balance'), 1000000);
      expect((await store.summary()).netCash, 750000);
      expect((await store.rooms()).single.str('active_id'), lease);
      expect(await store.availableRooms(), isEmpty);
      await expectLater(
        store.registerLease(
          name: 'Duplikat',
          room: r,
          start: start,
          end: endAfterMonths(start, 1),
          rate: 1500000,
          firstAmount: 1500000,
          due: start,
        ),
        throwsA(isA<KosmanError>()),
      );
      expect(await store.tenants(), hasLength(1));
      expect(await store.bills(), hasLength(1));
      await store.recordPayment(
        bill: invoice.id,
        choice: PayChoice.unpaid,
        date: start,
        method: 'Tunai',
      );
      expect(await store.payments(), hasLength(1));
      await expectLater(
        store.recordPayment(
          bill: invoice.id,
          choice: PayChoice.partial,
          amount: 1000000,
          date: start,
          method: 'Tunai',
        ),
        throwsA(isA<KosmanError>()),
      );
      await store.recordPayment(
        bill: invoice.id,
        choice: PayChoice.full,
        date: start,
        method: 'Tunai',
      );
      expect((await store.bills()).single.num('balance'), 0);
      expect((await store.summary()).income, 1500000);
      expect((await store.summary()).netCash, 1750000);
      expect(await store.setting('last_method'), 'Tunai');
      await store.checkout(
        rental: lease,
        date: start,
        allowDebt: false,
        returnDeposit: true,
      );
      expect((await store.rooms()).single.str('active_id'), '');
      expect(await store.availableRooms(), hasLength(1));
      expect(await store.depositBalances(lease), isEmpty);
      expect((await store.summary()).netCash, 1500000);
      // Same-day turnover is explicitly allowed after checkout.
      final next = await store.registerLease(
        name: 'Sinta',
        room: r,
        start: start,
        end: endAfterMonths(start, 1),
        rate: 1500000,
        firstAmount: 1500000,
        due: start,
      );
      expect((await store.rooms()).single.str('active_id'), next);
    },
  );

  test(
    'sewa habis tetap terisi, checkout utang harus disetujui, reservasi tidak dihitung tersedia',
    () async {
      final p = await property();
      final r = await room(p, '101');
      final r2 = await room(p, '102');
      final now = DateTime.now();
      final start = day(DateTime(now.year, now.month, now.day - 20));
      final end = day(DateTime(now.year, now.month, now.day - 2));
      final expired = await store.registerLease(
        name: 'Ayu',
        room: r,
        start: start,
        end: end,
        rate: 1500000,
        firstAmount: 1500000,
        due: start,
      );
      final future = nextDay(today());
      final planned = await store.registerLease(
        name: 'Budi',
        room: r2,
        start: future,
        end: endAfterMonths(future, 1),
        rate: 1500000,
        firstAmount: 1500000,
        due: future,
      );
      final rows = await store.rooms();
      expect(rows.firstWhere((x) => x.id == r).str('active_id'), expired);
      expect(rows.firstWhere((x) => x.id == r2).num('reserved'), 1);
      expect(
        (await store.tenants())
            .firstWhere((t) => t.str('name') == 'Budi')
            .str('planned_id'),
        planned,
      );
      expect(await store.availableRooms(), isEmpty);
      expect((await reminders(store)).any((x) => x.target == expired), true);
      await expectLater(
        store.checkout(
          rental: expired,
          date: today(),
          allowDebt: false,
          returnDeposit: false,
        ),
        throwsA(isA<KosmanError>()),
      );
      await store.checkout(
        rental: expired,
        date: today(),
        allowDebt: true,
        returnDeposit: false,
      );
      expect((await store.availableRooms()).single.id, r);
      expect((await store.linkedBills(expired)).single.num('balance'), 1500000);
    },
  );

  test(
    'tagihan massal tidak menggandakan periode dan perubahan kamar',
    () async {
      final p = await property();
      final r = await room(p, '101');
      final r2 = await room(p, '102');
      final now = DateTime.now();
      final start = day(DateTime(now.year, now.month, now.day - 2));
      final end = endAfterMonths(start, 3);
      final lease = await store.registerLease(
        name: 'Ayu',
        room: r,
        start: start,
        end: end,
        rate: 1500000,
        firstAmount: 1500000,
        due: start,
      );
      expect(await store.batchCandidates(start.substring(0, 7)), isEmpty);
      final next = day(DateTime(now.year, now.month + 1, 1));
      final period = next.substring(0, 7);
      expect((await store.batchCandidates(period)).single.id, lease);
      await store.createBillBatch(period, next, [lease]);
      expect(await store.batchCandidates(period), isEmpty);
      await store.changeRental(lease, RentalChange.move, today(), room: r2);
      final nextLease = (await store.rentals()).first;
      expect(await store.hasBill(nextLease.id, period), true);
      expect(await store.linkedBills(nextLease.id), hasLength(2));
      expect(await store.batchCandidates(period), isEmpty);
      await expectLater(
        store.createBillBatch(period, next, [nextLease.id]),
        throwsA(isA<KosmanError>()),
      );
    },
  );

  test('default properti, impor kamar dan penghuni Excel atomik', () async {
    final p = await property();
    await store.savePropertyDefaults(p, 1750000, 'AC');
    expect(await store.propertyDefaults(p), (1750000, 'AC'));
    final workbook = Excel.decodeBytes(importTemplate(ImportKind.rooms));
    workbook['Kamar'].appendRow([
      TextCellValue('101'),
      IntCellValue(1750000),
      TextCellValue('AC'),
    ]);
    workbook['Kamar'].appendRow([
      TextCellValue('102'),
      IntCellValue(1500000),
      TextCellValue(''),
    ]);
    final items = parseImport(
      Uint8List.fromList(workbook.encode()!),
      ImportKind.rooms,
    );
    expect(items.length, 2);
    expect(items.first.num('rate'), 1750000);
    await store.addRooms(p, items);
    await expectLater(
      store.addRooms(p, [
        {'name': '103', 'rate': 1000000, 'notes': ''},
        items.first,
      ]),
      throwsA(isA<KosmanError>()),
    );
    expect(await store.rooms(), hasLength(2));
    final tenants = Excel.decodeBytes(importTemplate(ImportKind.tenants));
    tenants['Penghuni'].appendRow([
      TextCellValue('Ayu'),
      TextCellValue('081234567890'),
      TextCellValue('01234'),
      TextCellValue(''),
      TextCellValue(''),
    ]);
    final data = parseImport(
      Uint8List.fromList(tenants.encode()!),
      ImportKind.tenants,
    );
    expect(data.first.str('phone'), '081234567890');
    await store.importTenants(data);
    final added = (await store.tenants()).single;
    expect(await store.setting('tenant_identity_${added.id}'), '01234');
    await expectLater(store.importTenants(data), throwsA(isA<KosmanError>()));
  });

  test('jadwal notifikasi lintas bulan dan target penghuni', () async {
    final p = await property();
    final r = await room(p, '101');
    final now = DateTime.now();
    final start = today();
    final end = day(DateTime(now.year, now.month, now.day + 45));
    final lease = await store.registerLease(
      name: 'Ayu',
      phone: '081234567890',
      room: r,
      start: start,
      end: end,
      rate: 1500000,
      firstAmount: 1500000,
      due: start,
      payment: PayChoice.full,
    );
    final schedule = await reminderSchedule(
      store,
      current: start,
      leadDays: {7, 3, 1, 0},
    );
    final row = (await store.rentals()).single;
    for (final offset in [7, 3, 1, 0]) {
      final d = DateTime.parse(end);
      final expected = day(DateTime(d.year, d.month, d.day - offset));
      expect(
        schedule.any(
          (x) =>
              x.day == expected &&
              x.payload == 'tenant:${row.str('tenant_id')}',
        ),
        true,
      );
    }
    await store.checkout(
      rental: lease,
      date: start,
      allowDebt: false,
      returnDeposit: false,
    );
    expect(
      await reminderSchedule(store, current: start, leadDays: {7, 3, 1, 0}),
      isEmpty,
    );
  });

  test('durasi kalender, hitung hari, dan pesan WhatsApp terisi', () {
    expect(endAfterMonths('2024-01-31', 1), '2024-02-29');
    expect(endAfterMonths('2025-01-01', 1), '2025-01-31');
    expect(daysRemaining('2026-11-30', '2026-11-25'), 5);
    expect(remainingLabel('2026-11-23', '2026-11-25'), 'Lewat 2 hari');
    final uri = whatsappUri('0812 3456-7890', 'Halo & ini pesan');
    expect(uri.host, 'wa.me');
    expect(uri.path, '/6281234567890');
    expect(uri.queryParameters['text'], 'Halo & ini pesan');
    expect(() => whatsappNumber('salah'), throwsA(isA<KosmanError>()));
  });
}
