import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosman/data/models.dart';
import 'package:kosman/data/store.dart';
import 'package:kosman/services/files.dart';
import 'package:kosman/services/reminders.dart';
import 'package:kosman/services/reports.dart';
import 'package:kosman/services/security.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const rate = 1750000;
  const period = '2025-01';
  const transaction = '2025-01-15';

  late Store store;
  setUp(() {
    store = Store(KosmanDatabase(NativeDatabase.memory()));
  });
  tearDown(() async => store.db.close());

  Future<(String, List<String>, String)> propertyWithRooms(int count) async {
    final property = await store.saveProperty(
      name: 'Kos Melati',
      address: '',
      notes: '',
    );
    final rooms = <String>[];
    for (var i = 0; i < count; i++) {
      rooms.add(
        await store.saveRoom(
          property: property,
          name: 'A-${i + 1}',
          rate: rate,
          notes: '',
        ),
      );
    }
    final tenant = await store.saveTenant(
      name: 'Ayu',
      phone: '08123',
      emergency: '',
      notes: '',
    );
    return (property, rooms, tenant);
  }

  test(
    '10 kamar, cicilan, pengeluaran, deposit, laporan, cadangan dan pulih',
    () async {
      final (property, rooms, tenant) = await propertyWithRooms(10);
      expect(await store.rooms(property: property), hasLength(10));
      final rental = await store.createRental(
        tenant: tenant,
        room: rooms.first,
        start: '2025-01-01',
        end: '2025-02-28',
        rate: rate,
      );
      final bill = await store.createBill(
        rental: rental,
        period: period,
        due: '2025-01-20',
        amount: rate,
      );
      final remindersInJanuary = await reminders(store, DateTime(2025, 1, 18));
      expect(remindersInJanuary.single.target, bill);

      expect((await store.summary(month: period)).income, 0);
      expect((await store.summary(month: period)).profit, rate);
      final proof = Uint8List.fromList([1, 2, 3, 4, 5]);
      final first = await store.pay(
        bill: bill,
        date: transaction,
        amount: 750000,
        method: 'Tunai',
        file: AttachmentInput('bukti.pdf', proof),
      );
      expect((await store.bills()).single.num('balance'), 1000000);
      await expectLater(
        store.pay(
          bill: bill,
          date: transaction,
          amount: 1000001,
          method: 'Tunai',
        ),
        throwsA(isA<KosmanError>()),
      );
      await store.pay(
        bill: bill,
        date: transaction,
        amount: 1000000,
        method: 'Transfer',
      );
      expect((await store.bills()).single.num('balance'), 0);
      expect(await reminders(store, DateTime(2025, 1, 18)), isEmpty);

      await store.addCash(
        property: property,
        date: transaction,
        kind: 'expense',
        description: 'Listrik',
        amount: 300000,
      );
      await store.addCash(
        property: property,
        date: transaction,
        kind: 'deposit',
        description: 'Titipan',
        amount: 200000,
        rental: rental,
      );
      await store.addCash(
        property: property,
        date: transaction,
        kind: 'refund',
        description: 'Pengembalian titipan',
        amount: 50000,
        rental: rental,
      );
      final summary = await store.summary(property: property, month: period);
      expect(summary.income, rate);
      expect(summary.netCash, 1600000);
      expect(summary.profit, 1450000);

      final report = Report(
        'Arus kas dan laba rugi',
        'Januari 2025',
        ['Keterangan', 'Nominal'],
        [
          ['Laba', summary.profit],
          ['Arus kas', summary.netCash],
        ],
      );
      expect(String.fromCharCodes((await report.asPdf()).take(4)), '%PDF');
      expect(report.asExcel().take(2), [0x50, 0x4b]);

      final backup = BackupService(store);
      final output = await backup.export('kata-sandi-cadangan');
      await expectLater(
        backup.decode(output, 'kata-sandi-salah'),
        throwsA(isA<KosmanError>()),
      );
      final corrupted = Uint8List.fromList(output)..[0] = 0;
      await expectLater(
        backup.decode(corrupted, 'kata-sandi-cadangan'),
        throwsA(isA<KosmanError>()),
      );

      final restored = Store(KosmanDatabase(NativeDatabase.memory()));
      addTearDown(restored.db.close);
      await restored.replaceSnapshot(
        await backup.decode(output, 'kata-sandi-cadangan'),
      );
      expect(await restored.rooms(property: property), hasLength(10));
      expect((await restored.bills()).single.num('balance'), 0);
      expect(
        (await restored.summary(property: property, month: period)).netCash,
        1600000,
      );
      final attachment = (await restored.attachments(first)).single;
      expect((await restored.readAttachment(attachment.id)).bytes, proof);

      final invalid = await backup.decode(output, 'kata-sandi-cadangan');
      (invalid['rooms'] as List).first['property_id'] = 'broken-link';
      await expectLater(restored.replaceSnapshot(invalid), throwsA(anything));
      expect((await restored.rooms(property: property)), hasLength(10));
      expect((await restored.bills()).single.num('balance'), 0);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'masa sewa, perpindahan, arsip, tarif historis dan tagihan duplikat',
    () async {
      final (property, rooms, tenant) = await propertyWithRooms(3);
      final rental = await store.createRental(
        tenant: tenant,
        room: rooms.first,
        start: '2025-01-01',
        end: '2025-02-28',
        rate: rate,
      );
      await expectLater(
        store.createRental(
          tenant: tenant,
          room: rooms[1],
          start: '2025-01-15',
          end: '2025-03-28',
          rate: rate,
        ),
        throwsA(isA<KosmanError>()),
      );
      await store.createBill(
        rental: rental,
        period: period,
        due: '2025-01-15',
        amount: rate,
      );
      await store.changeRental(
        rental,
        RentalChange.move,
        '2025-01-15',
        room: rooms[1],
      );
      final moved = (await store.rentals(tenant: tenant)).first;
      await store.changeRental(
        moved.id,
        RentalChange.move,
        '2025-01-25',
        room: rooms[2],
      );
      final current = (await store.rentals(tenant: tenant)).first;
      await expectLater(
        store.createBill(
          rental: current.id,
          period: period,
          due: '2025-01-28',
          amount: rate,
        ),
        throwsA(isA<KosmanError>()),
      );

      await store.saveRoom(
        id: rooms[2],
        property: property,
        name: 'A-3',
        rate: 999000,
        notes: '',
      );
      final currentRoom = (await store.rooms(
        property: property,
        date: '2025-01-25',
      )).singleWhere((row) => row.id == rooms[2]);
      expect(currentRoom.str('occupant'), 'Ayu');
      expect(current.num('rate'), rate);
      expect((await store.rentalHistory(current.id)), hasLength(1));
      await store.changeRental(current.id, RentalChange.extend, '2025-03-31');
      await store.changeRental(current.id, RentalChange.checkout, '2025-03-15');
      expect(
        (await store.rentals(tenant: tenant)).first.str('end'),
        '2025-03-15',
      );

      await store.archive('properties', property, true);
      expect(await store.properties(), isEmpty);
      expect(await store.rentals(tenant: tenant), hasLength(3));
    },
  );

  test('reversal, transaksi bersamaan dan pengaruh tanggal', () async {
    final (property, rooms, tenant) = await propertyWithRooms(1);
    final rental = await store.createRental(
      tenant: tenant,
      room: rooms.single,
      start: '2025-01-01',
      end: '2025-03-31',
      rate: rate,
    );
    final bill = await store.createBill(
      rental: rental,
      period: period,
      due: '2025-01-31',
      amount: rate,
    );
    final id = await store.pay(
      bill: bill,
      date: transaction,
      amount: rate,
      method: 'Tunai',
    );
    await store.refundPayment(id, '2025-02-03', 'Salah rekening');
    expect((await store.bills()).single.num('balance'), rate);
    await expectLater(
      store.pay(bill: bill, date: '2025-02-01', amount: 100, method: 'Tunai'),
      throwsA(isA<KosmanError>()),
    );
    final results = await Future.wait(
      List.generate(2, (_) async {
        try {
          await store.pay(
            bill: bill,
            date: '2025-02-04',
            amount: rate,
            method: 'Transfer',
          );
          return true;
        } on KosmanError {
          return false;
        }
      }),
    );
    expect(results.where((r) => r), hasLength(1));
    expect((await store.bills()).single.num('balance'), 0);
    expect(
      (await store.summary(property: property, month: period)).income,
      rate,
    );
    expect(
      (await store.summary(property: property, month: '2025-02')).income,
      0,
    );
  });

  test('SQLite bertahan setelah koneksi ditutup', () async {
    final dir = await Directory.systemTemp.createTemp('kosman-test-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/test.sqlite');
    final writer = Store(KosmanDatabase(NativeDatabase(file)));
    await writer.saveProperty(name: 'Kos Persisten', address: '', notes: '');
    await writer.db.close();
    final reader = Store(KosmanDatabase(NativeDatabase(file)));
    addTearDown(reader.db.close);
    expect((await reader.properties()).single.str('name'), 'Kos Persisten');
  });

  test(
    'PIN 4 digit, ubah PIN dan lockout persisten',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final pin = PinService();
      expect(await pin.hasPin(), false);
      await expectLater(pin.create('123'), throwsA(isA<KosmanError>()));
      await pin.create('7531');
      await pin.unlock('7531');
      await pin.create('3579', oldPin: '7531');
      for (var i = 0; i < 5; i++) {
        await expectLater(pin.unlock('0000'), throwsA(isA<KosmanError>()));
      }
      final reopened = PinService();
      await expectLater(
        reopened.unlock('3579'),
        throwsA(
          isA<KosmanError>().having(
            (e) => e.message,
            'pesan',
            contains('terkunci'),
          ),
        ),
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
