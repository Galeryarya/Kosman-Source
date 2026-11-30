import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart' show Sha256;
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'models.dart';
import '../services/import_excel.dart';
import 'schema.dart';

part 'smart_store.dart';
part 'operations_store.dart';
part 'import_store.dart';

class KosmanDatabase extends GeneratedDatabase {
  KosmanDatabase(super.executor);

  static Future<KosmanDatabase> open() async {
    final dir = await getApplicationSupportDirectory();
    return KosmanDatabase(
      NativeDatabase.createInBackground(
        File(path.join(dir.path, 'kosman.sqlite')),
      ),
    );
  }

  @override
  int get schemaVersion => 2;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      for (final sql in [...schema.values, ...indexes]) {
        await customStatement(sql);
      }
    },
    onUpgrade: (_, from, to) async {
      if (from >= 2) return;
      await transaction(() async {
        for (final entry in v4AddedColumns.entries) {
          for (final column in entry.value.entries) {
            await customStatement(
              'ALTER TABLE ${entry.key} ADD COLUMN ${column.key} ${column.value}',
            );
          }
        }
        for (final table in v4NewTables) {
          await customStatement(schema[table]!);
        }
      });
    },
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );
}

class Store {
  Store(this.db);
  final KosmanDatabase db;
  static const _uuid = Uuid();

  Future<List<Record>> rows(String sql, [List<Object> args = const []]) async {
    final values = await db
        .customSelect(sql, variables: args.map(Variable.new).toList())
        .get();
    return values.map((row) => row.data).toList();
  }

  Future<Record> _one(String sql, [List<Object> args = const []]) async {
    final result = await rows(sql, args);
    if (result.isEmpty) throw const KosmanError('Data tidak ditemukan.');
    return result.first;
  }

  Future<String> _insert(String table, Record data) async {
    final values = <String, Object?>{
      'id': _uuid.v4(),
      'created': stamp(),
      ...data,
    };
    await _writeRow(table, values);
    return values.id;
  }

  Future<void> _writeRow(String table, Record values) => db.customStatement(
    'INSERT INTO $table (${values.keys.join(',')}) '
    'VALUES (${List.filled(values.length, '?').join(',')})',
    values.values.toList(),
  );

  Future<void> _update(
    String table,
    String id,
    Record data,
  ) => db.customStatement(
    'UPDATE $table SET ${data.keys.map((key) => '$key = ?').join(',')} WHERE id = ?',
    [...data.values, id],
  );

  Future<void> _audit(String message) async {
    await _insert('audit', {'message': message});
  }

  Future<String> setting(String key, [String fallback = '']) async {
    final result = await rows('SELECT value FROM settings WHERE id = ?', [key]);
    return result.isEmpty ? fallback : result.first.str('value');
  }

  Future<void> setSetting(String key, String value) => db.customStatement(
    'INSERT INTO settings(id,value) VALUES(?,?) ON CONFLICT(id) DO UPDATE SET value=excluded.value',
    [key, value],
  );

  Future<List<Record>> properties({bool includeArchived = false}) => rows(
    'SELECT p.*, (SELECT COUNT(*) FROM rooms WHERE property_id=p.id AND archived=0) AS total '
    'FROM properties p ${includeArchived ? '' : 'WHERE p.archived=0'} ORDER BY p.archived, p.name',
  );

  Future<List<Record>> rooms({
    String? property,
    String? date,
    bool includeArchived = false,
  }) {
    final when = date ?? today();
    return rows(
      '''
      SELECT r.*, p.name AS property, p.archived AS property_archived, t.name AS occupant, t.id AS occupant_id,
             active.id AS active_id, active.end AS lease_end, active.start AS lease_start,
             EXISTS(SELECT 1 FROM rentals future WHERE future.room_id=r.id AND future.closed=0 AND future.start>?) AS reserved
      FROM rooms r JOIN properties p ON p.id=r.property_id
      LEFT JOIN rentals active ON active.id=(
        SELECT x.id FROM rentals x WHERE x.room_id=r.id AND x.start<=?
        AND (x.closed=0 OR (x.end>=? AND NOT EXISTS(
          SELECT 1 FROM rental_events e WHERE e.rental_id=x.id
            AND e.action='Penyewaan diakhiri' AND e.date<=?
        ))) ORDER BY x.start DESC,x.created DESC LIMIT 1
      )
      LEFT JOIN tenants t ON t.id=active.tenant_id
      WHERE (? = '' OR r.property_id = ?)
        AND (r.archived=0 OR ?=1)
        AND (p.archived=0 OR ?=1)
      ORDER BY r.archived, p.name, r.name
    ''',
      [
        when,
        when,
        when,
        when,
        property ?? '',
        property ?? '',
        includeArchived ? 1 : 0,
        includeArchived ? 1 : 0,
      ],
    );
  }

  Future<List<Record>> tenants({bool includeArchived = false}) => rows(
    '''
    SELECT t.*, r.name AS room, p.name AS property, p.id AS property_id,
           s.id AS active_id, s.end AS lease_end, s.start AS lease_start, planned.id AS planned_id, planned.start AS planned_start
    FROM tenants t LEFT JOIN rentals s ON s.id=(
      SELECT x.id FROM rentals x WHERE x.tenant_id=t.id AND x.start<=?
      AND (x.closed=0 OR (x.end>=? AND NOT EXISTS(
          SELECT 1 FROM rental_events e WHERE e.rental_id=x.id
            AND e.action='Penyewaan diakhiri' AND e.date<=?
      ))) ORDER BY x.start DESC,x.created DESC LIMIT 1
    )
    LEFT JOIN rentals planned ON planned.id=(SELECT x.id FROM rentals x WHERE x.tenant_id=t.id AND x.closed=0 AND x.start>? ORDER BY x.start LIMIT 1)
    LEFT JOIN rooms r ON r.id=COALESCE(s.room_id,planned.room_id) LEFT JOIN properties p ON p.id=r.property_id
    WHERE t.archived=0 OR ?=1 ORDER BY t.archived,t.name
  ''',
    [today(), today(), today(), today(), includeArchived ? 1 : 0],
  );

  Future<String> saveProperty({
    String? id,
    required String name,
    required String address,
    required String notes,
    AttachmentInput? file,
  }) => db.transaction(() async {
    _required(name, 'Nama properti');
    final data = {
      'name': name.trim(),
      'address': address.trim(),
      'notes': notes.trim(),
    };
    final key = id ?? await _insert('properties', data);
    if (id != null) await _update('properties', id, data);
    await _attach('property_id', key, file);
    await _audit(
      '${id == null ? 'Properti ditambahkan' : 'Properti diperbarui'} · $name',
    );
    return key;
  });

  Future<String> saveRoom({
    String? id,
    required String property,
    required String name,
    required int rate,
    int dailyRate = 0,
    int weeklyRate = 0,
    required String notes,
    AttachmentInput? file,
  }) => db.transaction(() async {
    _required(name, 'Nama kamar');
    for (final amount in [rate, dailyRate, weeklyRate]) {
      if (amount != 0) _positive(amount);
    }
    if (rate + dailyRate + weeklyRate == 0) {
      throw const KosmanError('Isi minimal satu tarif kamar.');
    }
    final owner = await _one('SELECT * FROM properties WHERE id=?', [property]);
    if (owner.num('archived') == 1) {
      throw const KosmanError('Properti sudah diarsipkan.');
    }
    final duplicate = await rows(
      'SELECT id FROM rooms WHERE property_id=? AND name=? AND id<>?',
      [property, name.trim(), id ?? ''],
    );
    if (duplicate.isNotEmpty) {
      throw const KosmanError('Nama kamar sudah digunakan di properti ini.');
    }
    final fields = {
      'name': name.trim(),
      'rent': rate > 0 ? rate : (dailyRate > 0 ? dailyRate : weeklyRate),
      'monthly_rate': rate,
      'daily_rate': dailyRate,
      'weekly_rate': weeklyRate,
      'notes': notes.trim(),
    };
    final key =
        id ?? await _insert('rooms', {...fields, 'property_id': property});
    if (id != null) await _update('rooms', id, fields);
    await _attach('room_id', key, file);
    await _audit(
      '${id == null ? 'Kamar ditambahkan' : 'Kamar diperbarui'} · $name',
    );
    return key;
  });

  Future<String> saveTenant({
    String? id,
    required String name,
    required String phone,
    required String emergency,
    required String notes,
    AttachmentInput? file,
  }) => db.transaction(() async {
    _required(name, 'Nama penghuni');
    final data = {
      'name': name.trim(),
      'phone': phone.trim(),
      'emergency': emergency.trim(),
      'notes': notes.trim(),
    };
    final key = id ?? await _insert('tenants', data);
    if (id != null) await _update('tenants', id, data);
    await _attach('tenant_id', key, file);
    await _audit(
      '${id == null ? 'Penghuni ditambahkan' : 'Penghuni diperbarui'} · $name',
    );
    return key;
  });

  Future<void> archive(
    String table,
    String id,
    bool archived,
  ) => db.transaction(() async {
    final filter = switch (table) {
      'properties' => 'room_id IN (SELECT id FROM rooms WHERE property_id=?)',
      'rooms' => 'room_id=?',
      'tenants' => 'tenant_id=?',
      _ => throw ArgumentError.value(table),
    };
    if (archived) {
      final open = await rows(
        '''SELECT id FROM rentals WHERE $filter AND (closed=0 OR (end>=? AND NOT EXISTS(
          SELECT 1 FROM rental_events e WHERE e.rental_id=rentals.id AND e.action='Penyewaan diakhiri' AND e.date<=?)))''',
        [id, today(), today()],
      );
      if (open.isNotEmpty) {
        throw const KosmanError(
          'Akhiri atau pindahkan penyewaan yang masih berjalan terlebih dahulu.',
        );
      }
    }
    await _update(table, id, {'archived': archived ? 1 : 0});
    await _audit(archived ? 'Data diarsipkan' : 'Data dipulihkan dari arsip');
  });

  Future<List<Record>> rentals({String? tenant, String? room}) => rows(
    '''
    SELECT s.*, t.name AS tenant, t.phone AS phone, r.name AS room, p.name AS property, p.id AS property_id, p.archived AS property_archived, r.archived AS room_archived
    FROM rentals s JOIN tenants t ON t.id=s.tenant_id JOIN rooms r ON r.id=s.room_id
    JOIN properties p ON p.id=r.property_id
    WHERE (?='' OR s.tenant_id=?) AND (?='' OR s.room_id=?)
    ORDER BY s.start DESC,s.created DESC
  ''',
    [tenant ?? '', tenant ?? '', room ?? '', room ?? ''],
  );

  Future<List<Record>> rentalHistory(String id) => rows(
    'SELECT * FROM rental_events WHERE rental_id=? OR next_rental_id=? ORDER BY created DESC',
    [id, id],
  );

  Future<void> _checkRental(
    String tenant,
    String room,
    String start,
    String end, [
    String omit = '',
  ]) async {
    _date(start);
    _date(end);
    if (start.compareTo(end) > 0) {
      throw const KosmanError(
        'Tanggal akhir harus sama dengan atau sesudah tanggal mulai.',
      );
    }
    final selectedRoom = await _one(
      '''
      SELECT r.archived,p.archived AS property_archived FROM rooms r
      JOIN properties p ON p.id=r.property_id WHERE r.id=?
    ''',
      [room],
    );
    final person = await _one('SELECT archived FROM tenants WHERE id=?', [
      tenant,
    ]);
    if (selectedRoom.num('archived') +
            selectedRoom.num('property_archived') +
            person.num('archived') >
        0) {
      throw const KosmanError(
        'Properti, kamar, atau penghuni sudah diarsipkan.',
      );
    }
    final conflict = await rows(
      '''
      SELECT id FROM rentals
      WHERE (room_id=? OR tenant_id=?) AND id<>?
      AND (closed=0 OR (start<=? AND (end>? OR (end=? AND NOT EXISTS(
        SELECT 1 FROM rental_events e WHERE e.rental_id=rentals.id
          AND e.action='Penyewaan diakhiri' AND e.date=end
      )))))
    ''',
      [room, tenant, omit, end, start, start],
    );
    if (conflict.isNotEmpty) {
      throw const KosmanError(
        'Periode ini bertabrakan dengan sewa kamar atau penghuni.',
      );
    }
  }

  Future<String> createRental({
    required String tenant,
    required String room,
    required String start,
    required String end,
    required int rate,
    LeaseUnit unit = LeaseUnit.monthly,
  }) => db.transaction(() async {
    _positive(rate);
    await _checkRental(tenant, room, start, end);
    final id = await _insert('rentals', {
      'tenant_id': tenant,
      'room_id': room,
      'start': start,
      'end': end,
      'rate': rate,
      'cadence': unit.name,
    });
    await _audit('Penyewaan baru dibuat');
    return id;
  });

  Future<void> changeRental(
    String id,
    RentalChange change,
    String date, {
    String? room,
    String note = '',
  }) => db.transaction(() async {
    _date(date);
    final rental = await _one('SELECT * FROM rentals WHERE id=?', [id]);
    if (rental.num('closed') == 1) {
      throw const KosmanError('Penyewaan sudah ditutup.');
    }
    final start = rental.str('start');
    final end = rental.str('end');
    final tenant = rental.str('tenant_id');
    final currentRoom = rental.str('room_id');
    String? next;
    switch (change) {
      case RentalChange.extend:
        if (date.compareTo(end) <= 0) {
          throw const KosmanError(
            'Tanggal perpanjangan harus sesudah akhir sewa.',
          );
        }
        await _checkRental(tenant, currentRoom, start, date, id);
        await _update('rentals', id, {
          'end': date,
          if (rental.str('checkout_plan').isNotEmpty &&
              rental.str('checkout_plan').compareTo(date) <= 0)
            'checkout_plan': '',
        });
      case RentalChange.move:
        if (room == null || room == currentRoom) {
          throw const KosmanError('Pilih kamar tujuan yang berbeda.');
        }
        if (date.compareTo(start) <= 0 ||
            date.compareTo(end) > 0 ||
            date.compareTo(today()) > 0) {
          throw const KosmanError(
            'Tanggal pindah harus sesudah tanggal mulai dan masih dalam periode sewa.',
          );
        }
        await _checkRental(tenant, room, date, end, id);
        final parsed = DateTime.parse(date);
        final last = day(DateTime(parsed.year, parsed.month, parsed.day - 1));
        await _update('rentals', id, {'end': last, 'closed': 1});
        next = await _insert('rentals', {
          'tenant_id': tenant,
          'room_id': room,
          'start': date,
          'end': end,
          'rate': rental.num('rate'),
          'cadence': rental.str('cadence'),
          'checkout_plan': rental.str('checkout_plan'),
        });
      case RentalChange.checkout:
        if (date.compareTo(start) < 0 || date.compareTo(today()) > 0) {
          throw const KosmanError(
            'Tanggal checkout harus sejak tanggal masuk hingga hari ini.',
          );
        }
        if (date.compareTo(end) > 0) {
          final overlaps = await rows(
            'SELECT id FROM rentals WHERE (room_id=? OR tenant_id=?) AND id<>? AND start<=? AND start>? AND end>=?',
            [currentRoom, tenant, id, date, end, end],
          );
          if (overlaps.isNotEmpty) {
            throw const KosmanError(
              'Terdapat sewa berikutnya. Pilih tanggal checkout sebelum sewa berikutnya.',
            );
          }
        }
        await _update('rentals', id, {'end': date, 'closed': 1});
    }
    final label = switch (change) {
      RentalChange.extend => 'Sewa diperpanjang',
      RentalChange.move => 'Penghuni pindah kamar',
      RentalChange.checkout => 'Penyewaan diakhiri',
    };
    await _insert('rental_events', {
      'rental_id': id,
      'next_rental_id': next,
      'action': label,
      'date': date,
      'detail': [
        if (change == RentalChange.extend || change == RentalChange.checkout)
          'Akhir sebelumnya ${dateLabel(end)}',
        if (note.isNotEmpty) note,
      ].join(' · '),
    });
    await _audit(label);
  });

  Future<List<Record>> bills({String? property}) => rows(
    '''
    SELECT b.*, p.id AS property_id, p.name AS property, r.name AS room, t.name AS tenant, t.id AS tenant_id, t.phone AS phone,
      b.amount-COALESCE((SELECT SUM(x.amount) FROM payments x WHERE x.bill_id=b.id),0) AS balance
    FROM bills b JOIN rentals s ON s.id=b.rental_id JOIN rooms r ON r.id=s.room_id
    JOIN properties p ON p.id=r.property_id JOIN tenants t ON t.id=s.tenant_id
    WHERE (?='' OR p.id=?) ORDER BY b.due ASC,b.created DESC
  ''',
    [property ?? '', property ?? ''],
  );

  Future<String> createBill({
    required String rental,
    required String period,
    required String due,
    required int amount,
    String description = '',
  }) => db.transaction(() async {
    _positive(amount);
    _date(due);
    final lease = await _one('SELECT * FROM rentals WHERE id=?', [rental]);
    final bounds = billPeriodBounds(period);
    if (period.contains('/')) {
      if (bounds.$1.compareTo(lease.str('start')) < 0 ||
          bounds.$2.compareTo(lease.str('end')) > 0) {
        throw const KosmanError(
          'Tanggal tagihan harus berada dalam masa sewa.',
        );
      }
    } else {
      if (leaseUnit(lease.str('cadence')) != LeaseUnit.monthly) {
        throw const KosmanError('Isi rentang tanggal untuk sewa ini.');
      }
      if (bounds.$1.compareTo(lease.str('end')) > 0 ||
          bounds.$2.compareTo(lease.str('start')) < 0) {
        throw const KosmanError('Bulan tagihan harus berada dalam masa sewa.');
      }
    }
    if (await hasBill(rental, period)) {
      throw const KosmanError('Tagihan sewa untuk periode ini sudah ada.');
    }
    final id = await _insert('bills', {
      'rental_id': rental,
      'period': period,
      'due': due,
      'amount': amount,
      'description': description.trim(),
    });
    await _audit('Tagihan sewa dibuat · ${rupiah(amount)}');
    return id;
  });

  Future<List<Record>> payments({
    String? bill,
    String? tenant,
    String? property,
    int? limit,
  }) => rows(
    '''
    SELECT x.*, p.id AS property_id, p.name AS property, r.name AS room, t.name AS tenant, t.id AS tenant_id, t.phone AS phone, b.period, b.amount-COALESCE((SELECT SUM(y.amount) FROM payments y WHERE y.bill_id=b.id),0) AS bill_balance,
      EXISTS(SELECT 1 FROM payments z WHERE z.reversal_of=x.id) AS reversed
    FROM payments x JOIN bills b ON b.id=x.bill_id JOIN rentals s ON s.id=b.rental_id
    JOIN rooms r ON r.id=s.room_id JOIN properties p ON p.id=r.property_id JOIN tenants t ON t.id=s.tenant_id
    WHERE (?='' OR x.bill_id=?) AND (?='' OR s.tenant_id=?) AND (?='' OR p.id=?)
    ORDER BY x.date DESC,x.created DESC LIMIT ?
  ''',
    [
      bill ?? '',
      bill ?? '',
      tenant ?? '',
      tenant ?? '',
      property ?? '',
      property ?? '',
      limit ?? -1,
    ],
  );

  Future<String> pay({
    required String bill,
    required int amount,
    required String date,
    required String method,
    String notes = '',
    AttachmentInput? file,
  }) => db.transaction(() async {
    _positive(amount);
    _transactionDate(date);
    final row = await _one(
      '''
      WITH daily AS (
        SELECT date, SUM(amount) AS amount FROM payments WHERE bill_id=? GROUP BY date
      ), running AS (
        SELECT date, SUM(amount) OVER (ORDER BY date) AS received FROM daily
      )
      SELECT amount-MAX(
        COALESCE((SELECT MAX(received) FROM running WHERE date>=?),0),
        COALESCE((SELECT received FROM running WHERE date<? ORDER BY date DESC LIMIT 1),0)
      ) AS balance
      FROM bills b WHERE id=?
    ''',
      [bill, date, date, bill],
    );
    if (amount > row.num('balance')) {
      throw const KosmanError('Pembayaran melebihi sisa tagihan.');
    }
    final id = await _insert('payments', {
      'bill_id': bill,
      'amount': amount,
      'date': date,
      'method': method,
      'notes': notes.trim(),
    });
    await _attach('payment_id', id, file);
    await _audit('Pembayaran diterima · ${rupiah(amount)}');
    return id;
  });

  Future<void> refundPayment(
    String id,
    String date,
    String notes,
  ) => db.transaction(() async {
    _transactionDate(date);
    _required(notes, 'Alasan refund');
    final source = await _one('SELECT * FROM payments WHERE id=?', [id]);
    if (source.num('amount') < 0 ||
        (await rows('SELECT id FROM payments WHERE reversal_of=?', [
          id,
        ])).isNotEmpty) {
      throw const KosmanError(
        'Pembayaran ini sudah dikembalikan atau merupakan transaksi refund.',
      );
    }
    if (date.compareTo(source.str('date')) < 0) {
      throw const KosmanError('Tanggal refund mendahului pembayaran.');
    }
    await _insert('payments', {
      'bill_id': source.str('bill_id'),
      'amount': -source.num('amount'),
      'date': date,
      'method': source.str('method'),
      'notes': notes.trim(),
      'reversal_of': id,
    });
    await _audit('Refund pembayaran · ${rupiah(source.num('amount'))}');
  });

  Future<List<Record>> cashEntries({String? property, int? limit}) => rows(
    '''
    SELECT c.*, p.name AS property FROM cash_entries c JOIN properties p ON p.id=c.property_id
    WHERE (?='' OR c.property_id=?) ORDER BY c.date DESC,c.created DESC LIMIT ?
  ''',
    [property ?? '', property ?? '', limit ?? -1],
  );

  Future<void> addCash({
    required String property,
    required String date,
    required String kind,
    required String description,
    required int amount,
    String? rental,
  }) => db.transaction(() async {
    _transactionDate(date);
    _positive(amount);
    _required(description, 'Keterangan transaksi');
    if (!['income', 'expense', 'deposit', 'refund'].contains(kind)) {
      throw ArgumentError.value(kind);
    }
    if (kind == 'deposit' || kind == 'refund') {
      if (rental == null) {
        throw const KosmanError('Pilih penyewaan untuk deposit.');
      }
      final contract = await _one(
        '''
        SELECT r.property_id FROM rentals s JOIN rooms r ON r.id=s.room_id WHERE s.id=?
      ''',
        [rental],
      );
      if (property != contract.str('property_id')) {
        throw const KosmanError('Properti tidak sesuai dengan penyewaan.');
      }
      if (kind == 'refund') {
        final data = await _one(
          '''
          SELECT COALESCE(SUM(CASE kind WHEN 'deposit' THEN amount WHEN 'refund' THEN -amount ELSE 0 END),0) AS balance
          FROM cash_entries WHERE rental_id=? AND date<=?
        ''',
          [rental, date],
        );
        final future = await rows(
          "SELECT id FROM cash_entries WHERE rental_id=? AND kind='refund' AND date>?",
          [rental, date],
        );
        if (amount > data.num('balance') || future.isNotEmpty) {
          throw const KosmanError(
            'Refund melebihi saldo deposit atau mendahului refund yang sudah dicatat.',
          );
        }
      }
    }
    await _insert('cash_entries', {
      'property_id': property,
      'date': date,
      'kind': kind,
      'description': description.trim(),
      'amount': amount,
      'rental_id': rental,
    });
    await _audit('Transaksi dicatat · $description');
  });

  Future<CashSummary> summary({String? property, String? month}) async {
    final p = property ?? '';
    final m = month ?? '';
    final cash = await _one(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN kind='income' THEN amount ELSE 0 END),0) AS other,
        COALESCE(SUM(CASE WHEN kind='expense' THEN amount ELSE 0 END),0) AS spent,
        COALESCE(SUM(CASE WHEN kind='deposit' THEN amount ELSE 0 END),0) AS deposits,
        COALESCE(SUM(CASE WHEN kind='refund' THEN amount ELSE 0 END),0) AS refunds
      FROM cash_entries WHERE (?='' OR property_id=?) AND (?='' OR substr(date,1,7)=?)
    ''',
      [p, p, m, m],
    );
    final finance = await _one(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN ?='' OR substr(b.period,1,7)=? THEN b.amount ELSE 0 END),0) AS recognized,
        COALESCE(SUM((SELECT SUM(x.amount) FROM payments x WHERE x.bill_id=b.id
          AND (?='' OR substr(x.date,1,7)=?))),0) AS received
      FROM bills b JOIN rentals s ON s.id=b.rental_id JOIN rooms r ON r.id=s.room_id
      WHERE (?='' OR r.property_id=?)
    ''',
      [m, m, m, m, p, p],
    );
    return CashSummary(
      received: finance.num('received'),
      otherIncome: cash.num('other'),
      spent: cash.num('spent'),
      deposits: cash.num('deposits'),
      refunds: cash.num('refunds'),
      recognized: finance.num('recognized'),
    );
  }

  Future<List<Record>> maintenance() => rows('''
    SELECT m.*, r.name AS room, p.name AS property, p.id AS property_id
    FROM maintenance m JOIN rooms r ON r.id=m.room_id JOIN properties p ON p.id=r.property_id
    ORDER BY (m.status='Selesai'),m.created DESC
  ''');

  Future<List<Record>> maintenanceHistory(String id) => rows(
    'SELECT * FROM maintenance_events WHERE request_id=? ORDER BY created DESC',
    [id],
  );

  Future<void> saveMaintenance({
    String? id,
    required String room,
    required String title,
    required String priority,
    required String status,
    required int estimate,
    required int actual,
    required bool paid,
    required String notes,
    String? scheduled,
    AttachmentInput? file,
  }) => db.transaction(() async {
    _required(title, 'Judul laporan');
    if (scheduled != null && scheduled.isNotEmpty) _date(scheduled);
    if (estimate < 0 || actual < 0) {
      throw const KosmanError('Nominal biaya tidak valid.');
    }
    if (paid && actual == 0) {
      throw const KosmanError(
        'Isi biaya aktual sebelum menandai biaya dibayar.',
      );
    }
    final data = {
      'room_id': room,
      'title': title.trim(),
      'priority': priority,
      'status': status,
      'estimate': estimate,
      'actual': actual,
      'paid': paid ? 1 : 0,
      'notes': notes.trim(),
      if (scheduled != null) 'scheduled': scheduled,
    };
    final key = id ?? await _insert('maintenance', data);
    if (id != null) await _update('maintenance', id, data);
    await _insert('maintenance_events', {
      'request_id': key,
      'status': status,
      'actual': actual,
      'paid': paid ? 1 : 0,
      'notes': notes.trim(),
    });
    await _attach('maintenance_id', key, file);
    await _audit('Pemeliharaan · $title');
  });

  Future<void> _attach(String column, String id, AttachmentInput? file) async {
    if (file == null) return;
    if (file.bytes.isEmpty || file.bytes.length > 5 * 1024 * 1024) {
      throw const KosmanError('Ukuran lampiran harus antara 1 byte dan 5 MB.');
    }
    await _insert('attachments', {
      column: id,
      'name': file.name,
      'bytes': file.bytes,
    });
  }

  Future<List<Record>> attachments(String id) => rows(
    '''
    SELECT id,name,length(bytes) AS size FROM attachments
    WHERE ? IN (property_id,room_id,tenant_id,payment_id,maintenance_id) ORDER BY created DESC
  ''',
    [id],
  );

  Future<AttachmentInput> readAttachment(String id) async {
    final result = await _one('SELECT name,bytes FROM attachments WHERE id=?', [
      id,
    ]);
    return AttachmentInput(result.str('name'), result['bytes'] as Uint8List);
  }

  Future<List<Record>> audit() =>
      rows('SELECT * FROM audit ORDER BY created DESC LIMIT 8');

  Future<Map<String, List<Record>>> snapshot() => db.transaction(() async {
    final size = await _one(
      'SELECT COALESCE(SUM(length(bytes)),0) AS total FROM attachments',
    );
    if (size.num('total') > 24 * 1024 * 1024) {
      throw const KosmanError(
        'Lampiran melebihi kapasitas cadangan versi ini (24 MB).',
      );
    }
    return {
      for (final table in schema.keys)
        table: (await rows('SELECT * FROM $table'))
            .map(
              (row) => <String, Object?>{
                ...row,
                if (table == 'attachments')
                  'bytes': base64Encode(row['bytes'] as Uint8List),
              },
            )
            .toList(),
    };
  });

  Future<void> replaceSnapshot(Map<String, dynamic> data) => db.transaction(
    () async {
      final legacy = v4NewTables.every((table) => !data.containsKey(table));
      final validTables = schema.keys
          .where((t) => !legacy || !v4NewTables.contains(t))
          .toSet();
      if (data.length != validTables.length ||
          !validTables.every(data.containsKey)) {
        throw const KosmanError(
          'Struktur cadangan tidak sesuai dengan versi Kosman ini.',
        );
      }
      for (final table in schema.keys.toList().reversed) {
        await db.customStatement('DELETE FROM $table');
      }
      for (final table in schema.keys) {
        final columns = (await rows(
          'PRAGMA table_info($table)',
        )).map((r) => r.str('name')).toSet();
        if (!validTables.contains(table)) continue;
        final list = data[table] as List;
        for (final dynamic value in list) {
          final record = Map<String, Object?>.from(value as Map);
          final expected = legacy
              ? columns.difference(
                  v4AddedColumns[table]?.keys.toSet() ?? const <String>{},
                )
              : columns;
          if (record.length != expected.length ||
              !record.keys.every(expected.contains)) {
            throw const KosmanError('Kolom dalam file cadangan tidak sesuai.');
          }
          if (table == 'attachments') {
            record['bytes'] = base64Decode(record.str('bytes'));
          }
          await _writeRow(table, record);
        }
      }
      if ((await rows('PRAGMA foreign_key_check')).isNotEmpty) {
        throw const KosmanError('Relasi data dalam file cadangan rusak.');
      }
      await setSetting('last_restore', today());
      await _audit('Cadangan dipulihkan');
    },
  );

  static void _required(String value, String label) {
    if (value.trim().isEmpty) throw KosmanError('$label wajib diisi.');
  }

  static void _positive(int value) {
    if (value <= 0 || value > 999999999999) {
      throw const KosmanError(
        'Masukkan nominal antara Rp 1 dan Rp 999.999.999.999.',
      );
    }
  }

  static void _date(String value) {
    if (!validDay(value)) {
      throw const KosmanError('Gunakan tanggal yang valid.');
    }
  }

  static void _transactionDate(String value) {
    _date(value);
    if (value.compareTo(today()) > 0) {
      throw const KosmanError('Tanggal transaksi tidak boleh di masa depan.');
    }
  }
}
