part of 'store.dart';

const _linkedContracts = '''
  WITH RECURSIVE linked(id) AS (
    SELECT ?
    UNION
    SELECT CASE WHEN e.rental_id=l.id THEN e.next_rental_id ELSE e.rental_id END
    FROM rental_events e JOIN linked l ON e.rental_id=l.id OR e.next_rental_id=l.id
    WHERE e.next_rental_id IS NOT NULL
  )
''';

extension SmartStore on Store {
  Future<List<Record>> availableRooms({String? property}) async {
    final blocked = (await rows(
      'SELECT DISTINCT room_id FROM rentals WHERE closed=0',
    )).map((r) => r.str('room_id')).toSet();
    return (await rooms(property: property))
        .where((r) => r.str('active_id').isEmpty && !blocked.contains(r.id))
        .toList();
  }

  Future<List<Record>> availableTenants() async {
    final blocked = (await rows(
      'SELECT DISTINCT tenant_id FROM rentals WHERE closed=0',
    )).map((r) => r.str('tenant_id')).toSet();
    return (await tenants())
        .where(
          (row) => row.str('active_id').isEmpty && !blocked.contains(row.id),
        )
        .toList();
  }

  Future<bool> hasBill(String rental, String period) async {
    final (start, end) = billPeriodBounds(period);
    final matches = await rows(
      '$_linkedContracts SELECT b.period FROM bills b JOIN linked l ON l.id=b.rental_id',
      [rental],
    );
    return matches.any((row) {
      final (left, right) = billPeriodBounds(row.str('period'));
      return left.compareTo(end) <= 0 && right.compareTo(start) >= 0;
    });
  }

  Future<List<Record>> linkedBills(String rental) async {
    final ids = (await rows('$_linkedContracts SELECT id FROM linked', [
      rental,
    ])).map((r) => r.id).toSet();
    return (await bills())
        .where((b) => ids.contains(b.str('rental_id')))
        .toList();
  }

  Future<List<Record>> depositBalances(String rental) => rows(
    '''
    $_linkedContracts
    SELECT c.rental_id, c.property_id, p.name AS property,
      SUM(CASE c.kind WHEN 'deposit' THEN c.amount ELSE -c.amount END) AS balance
    FROM cash_entries c JOIN linked l ON l.id=c.rental_id
      JOIN properties p ON p.id=c.property_id
    WHERE c.kind IN ('deposit','refund')
    GROUP BY c.rental_id,c.property_id,p.name HAVING balance>0
  ''',
    [rental],
  );

  Future<void> savePropertyDefaults(String property, int rate, String notes) =>
      db.transaction(() async {
        if (rate < 0) throw const KosmanError('Tarif tidak valid.');
        await _one('SELECT id FROM properties WHERE id=?', [property]);
        await setSetting('property_rate_$property', rate.toString());
        await setSetting('property_notes_$property', notes);
      });

  Future<(int, String)> propertyDefaults(String property) async => (
    int.tryParse(await setting('property_rate_$property', '0')) ?? 0,
    await setting('property_notes_$property'),
  );

  Future<int> addRooms(String property, List<Record> items) =>
      db.transaction(() async {
        if (items.isEmpty || items.length > 500) {
          throw const KosmanError('Pilih 1–500 kamar dalam satu proses.');
        }
        final seen = <String>{};
        for (final item in items) {
          final name = item.str('name').trim();
          if (!seen.add(name.toLowerCase())) {
            throw KosmanError('Nama kamar ganda: $name.');
          }
          await saveRoom(
            property: property,
            name: name,
            rate: item.num('rate'),
            dailyRate: item.num('daily_rate'),
            weeklyRate: item.num('weekly_rate'),
            notes: item.str('notes'),
          );
        }
        return items.length;
      });

  Future<int> importTenants(List<Record> items) => db.transaction(() async {
    if (items.isEmpty || items.length > 500) {
      throw const KosmanError('Pilih 1–500 penghuni dalam satu proses.');
    }
    final existing = await tenants(includeArchived: true);
    String key(Record row) =>
        '${row.str('name').trim().toLowerCase()}|${row.str('phone').replaceAll(RegExp(r'[^0-9]'), '')}';
    final seen = existing.map(key).toSet();
    for (final row in items) {
      if (!seen.add(key(row))) {
        throw KosmanError('Penghuni ganda: ${row.str('name')}.');
      }
      final id = await saveTenant(
        name: row.str('name'),
        phone: row.str('phone'),
        emergency: row.str('emergency'),
        notes: row.str('notes'),
      );
      if (row.str('identity').isNotEmpty) {
        await setSetting('tenant_identity_$id', row.str('identity'));
      }
    }
    return items.length;
  });

  Future<String> recordPayment({
    required String bill,
    required PayChoice choice,
    int amount = 0,
    required String date,
    required String method,
    String notes = '',
    AttachmentInput? file,
  }) => db.transaction(() async {
    if (choice == PayChoice.unpaid) return '';
    final current = (await bills()).firstWhere(
      (r) => r.id == bill,
      orElse: () => throw const KosmanError('Tagihan tidak ditemukan.'),
    );
    final remaining = current.num('balance');
    if (remaining <= 0) throw const KosmanError('Tagihan sudah lunas.');
    final value = choice == PayChoice.full ? remaining : amount;
    if (choice == PayChoice.partial && (value <= 0 || value >= remaining)) {
      throw const KosmanError(
        'Nominal sebagian harus lebih dari nol dan kurang dari sisa tagihan. Pilih lunas untuk pelunasan.',
      );
    }
    final id = await pay(
      bill: bill,
      amount: value,
      date: date,
      method: method,
      notes: notes,
      file: file,
    );
    await setSetting('last_method', method);
    return id;
  });

  /// All related rows commit together, so a failed payment or conflicting
  /// room cannot leave a tenant, contract, invoice, or deposit half-created.
  Future<String> registerLease({
    String? tenant,
    String name = '',
    String phone = '',
    String emergency = '',
    String identity = '',
    String notes = '',
    AttachmentInput? file,
    required String room,
    required String start,
    required String end,
    required int rate,
    required int firstAmount,
    required String due,
    LeaseUnit unit = LeaseUnit.monthly,
    String? firstPeriod,
    String? depositDate,
    String? prospect,
    int deposit = 0,
    PayChoice payment = PayChoice.unpaid,
    int partialAmount = 0,
    String? paymentDate,
    String method = 'Tunai',
  }) => db.transaction(() async {
    if (deposit < 0) throw const KosmanError('Deposit tidak valid.');
    if (prospect != null) {
      final lead = await _one('SELECT status FROM prospects WHERE id=?', [
        prospect,
      ]);
      if (lead.str('status') != 'open') {
        throw const KosmanError('Calon penghuni sudah diproses.');
      }
    }
    final person =
        tenant ??
        await saveTenant(
          name: name,
          phone: phone,
          emergency: emergency,
          notes: notes,
          file: file,
        );
    if (tenant == null && identity.trim().isNotEmpty) {
      await setSetting('tenant_identity_$person', identity.trim());
    }
    final lease = await createRental(
      tenant: person,
      room: room,
      start: start,
      end: end,
      rate: rate,
      unit: unit,
    );
    final bill = await createBill(
      rental: lease,
      period:
          firstPeriod ??
          (unit == LeaseUnit.monthly ? start.substring(0, 7) : '$start/$end'),
      due: due,
      amount: firstAmount,
      description: 'Tagihan sewa awal',
    );
    final date = paymentDate ?? today();
    if (deposit > 0) {
      final property = await _one('SELECT property_id FROM rooms WHERE id=?', [
        room,
      ]);
      await addCash(
        property: property.str('property_id'),
        date: depositDate ?? date,
        kind: 'deposit',
        description: 'Titipan deposit sewa',
        amount: deposit,
        rental: lease,
      );
    }
    await recordPayment(
      bill: bill,
      choice: payment,
      amount: partialAmount,
      date: date,
      method: method,
    );
    if (prospect != null) {
      await _update('prospects', prospect, {
        'status': 'converted',
        'rental_id': lease,
      });
    }
    return lease;
  });

  Future<List<Record>> batchCandidates(
    String period, {
    String? property,
  }) async {
    if (!validDay('$period-01')) {
      throw const KosmanError('Periode tagihan tidak valid.');
    }
    final result = <Record>[];
    for (final row in await rentals()) {
      if (leaseUnit(row.str('cadence')) != LeaseUnit.monthly ||
          row.num('closed') == 1 ||
          row.num('property_archived') == 1 ||
          row.num('room_archived') == 1 ||
          (property != null && row.str('property_id') != property) ||
          row.str('start').substring(0, 7).compareTo(period) > 0 ||
          row.str('end').substring(0, 7).compareTo(period) < 0) {
        continue;
      }
      if (!await hasBill(row.id, period)) result.add(row);
    }
    return result;
  }

  Future<int> createBillBatch(
    String period,
    String due,
    List<String> selected,
  ) => db.transaction(() async {
    Store._date(due);
    if (selected.isEmpty) {
      throw const KosmanError('Pilih minimal satu penyewaan.');
    }
    final candidates = {
      for (final row in await batchCandidates(period)) row.id: row,
    };
    for (final id in selected.toSet()) {
      final row = candidates[id];
      if (row == null) {
        throw const KosmanError(
          'Daftar penyewaan berubah. Perbarui pratinjau tagihan.',
        );
      }
      await createBill(
        rental: id,
        period: period,
        due: due,
        amount: row.num('rate'),
        description: 'Tagihan sewa bulanan',
      );
    }
    return selected.toSet().length;
  });

  Future<void> checkout({
    required String rental,
    required String date,
    required bool allowDebt,
    required bool returnDeposit,
    String note = '',
  }) => db.transaction(() async {
    final debt = (await linkedBills(
      rental,
    )).fold(0, (sum, row) => sum + row.num('balance'));
    if (debt > 0 && !allowDebt) {
      throw const KosmanError(
        'Masih ada tagihan belum lunas. Catat pembayaran atau setujui bahwa piutang tetap terbuka.',
      );
    }
    if (returnDeposit) {
      for (final entry in await depositBalances(rental)) {
        await addCash(
          property: entry.str('property_id'),
          date: date,
          kind: 'refund',
          description: 'Pengembalian deposit checkout',
          amount: entry.num('balance'),
          rental: entry.str('rental_id'),
        );
      }
    }
    await changeRental(rental, RentalChange.checkout, date, note: note);
  });
}
