part of 'store.dart';

enum ImportDisposition { ready, skipped, issue }

class ImportOutcome {
  const ImportOutcome(
    this.row,
    this.disposition,
    this.message, {
    this.reusableTenant = false,
  });
  final ImportInput row;
  final ImportDisposition disposition;
  final String message;
  final bool reusableTenant;
}

class _ImportRollback implements Exception {
  const _ImportRollback(this.outcomes);
  final List<ImportOutcome> outcomes;
}

class _ExistingTenant implements Exception {
  const _ExistingTenant();
}

extension ImportStore on Store {
  /// The review uses the same checks and row savepoints as commit. Nothing
  /// written during a review survives the outer transaction's rollback.
  Future<List<ImportOutcome>> processImport(
    List<ImportInput> input, {
    String? property,
    Set<String> skipped = const {},
    Set<String> reuse = const {},
    bool allowNewProperties = false,
    required bool preview,
    bool onlyValid = false,
  }) async {
    try {
      return await db.transaction(() async {
        final result = <ImportOutcome>[];
        for (final row in input) {
          if (skipped.contains(row.id)) {
            result.add(
              ImportOutcome(
                row,
                ImportDisposition.skipped,
                'Dilewati sesuai pilihan.',
              ),
            );
            continue;
          }
          try {
            final outcome = await db.transaction(
              () => _importRow(
                row,
                property,
                reuse.contains(row.id),
                allowNewProperties,
              ),
            );
            result.add(outcome);
          } on _ExistingTenant {
            result.add(
              ImportOutcome(
                row,
                ImportDisposition.issue,
                'Nama dan nomor cocok dengan profil yang sudah ada. Pilih pakai profil atau lewati.',
                reusableTenant: true,
              ),
            );
          } on KosmanError catch (error) {
            result.add(
              ImportOutcome(row, ImportDisposition.issue, error.message),
            );
          }
        }
        if (preview ||
            (!onlyValid &&
                result.any((r) => r.disposition == ImportDisposition.issue))) {
          throw _ImportRollback(result);
        }
        return result;
      });
    } on _ImportRollback catch (result) {
      return result.outcomes;
    }
  }

  Future<ImportOutcome> _importRow(
    ImportInput row,
    String? property,
    bool useExisting,
    bool allowNewProperties,
  ) async {
    String key(String value) =>
        value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    final name = row.value('name');
    if (name.isEmpty) {
      throw KosmanError('${importColumnLabel(row.kind, 'name')}: wajib diisi.');
    }
    if (row.formulas.isNotEmpty) {
      final labels = row.formulas
          .map((key) => importColumnLabel(row.kind, key))
          .join(', ');
      throw KosmanError(
        '$labels: gunakan nilai hasil, lalu tempel sebagai nilai.',
      );
    }
    final properties = await this.properties(includeArchived: true);
    Future<String> resolveProperty({bool create = false}) async {
      final wanted = row.value('property');
      if (wanted.isEmpty && property != null) return property;
      if (wanted.isEmpty &&
          properties.where((r) => r.num('archived') == 0).length == 1) {
        return properties.firstWhere((r) => r.num('archived') == 0).id;
      }
      if (wanted.isEmpty) {
        throw const KosmanError('Properti: isi nama properti.');
      }
      final matches = properties
          .where((r) => r.id == wanted || key(r.str('name')) == key(wanted))
          .toList();
      if (matches.length > 1) {
        throw const KosmanError(
          'Properti: ada nama yang sama. Gunakan kode properti yang tepat.',
        );
      }
      if (matches.isNotEmpty) {
        if (matches.single.num('archived') == 1) {
          throw const KosmanError('Properti: properti sudah diarsipkan.');
        }
        if (property != null &&
            row.kind == ImportKind.rooms &&
            matches.single.id != property) {
          throw const KosmanError(
            'Properti: berbeda dari properti yang sedang dibuka.',
          );
        }
        return matches.single.id;
      }
      if (!create || !allowNewProperties || property != null) {
        throw KosmanError(
          'Properti: “$wanted” belum ada. Periksa namanya atau tambahkan di tab Kamar.',
        );
      }
      return saveProperty(name: wanted, address: '', notes: '');
    }

    int amount(String column) => parseImportMoney(
      row.value(column),
      importColumnLabel(row.kind, column),
    );
    String date(String column) =>
        parseImportDate(row.value(column), importColumnLabel(row.kind, column));

    if (row.kind == ImportKind.rooms) {
      final target = await resolveProperty(create: true);
      final existing = (await rooms(
        property: target,
        includeArchived: true,
      )).where((r) => key(r.str('name')) == key(name)).firstOrNull;
      if (existing != null) {
        if (existing.num('archived') == 1) {
          throw const KosmanError('Nama kamar: kamar sudah diarsipkan.');
        }
        return ImportOutcome(
          row,
          ImportDisposition.skipped,
          'Kamar sudah ada dan bisa dipakai.',
        );
      }
      await saveRoom(
        property: target,
        name: name,
        rate: amount('rate'),
        dailyRate: amount('daily_rate'),
        weeklyRate: amount('weekly_rate'),
        notes: row.value('notes'),
      );
      return ImportOutcome(row, ImportDisposition.ready, 'Kamar baru · $name');
    }

    final phone = row.value('phone');
    String normalizePhone(String value) {
      var digits = value.replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.startsWith('0')) digits = '62${digits.substring(1)}';
      if (digits.startsWith('8') && !value.startsWith('+')) {
        digits = '62$digits';
      }
      return digits;
    }

    final normalizedPhone = normalizePhone(phone);
    if (phone.isNotEmpty &&
        (!RegExp(r'^\+?[0-9 ()-]+$').hasMatch(phone) ||
            normalizedPhone.length < 8 ||
            normalizedPhone.length > 15)) {
      throw const KosmanError(
        'Nomor WhatsApp: isi nomor valid dan simpan sebagai teks di Excel.',
      );
    }
    final fileCode = row.value('code');
    final fingerprint = jsonEncode([
      'penghuni',
      property ?? '',
      key(name),
      normalizedPhone,
      for (final col in importColumns(row.kind))
        if (!['name', 'phone', 'code'].contains(col.key)) row.value(col.key),
    ]);
    Future<String> hash(String value) async =>
        base64UrlEncode((await Sha256().hash(utf8.encode(value))).bytes);
    final signature = await hash(fingerprint);
    final receiptId = fileCode.isEmpty
        ? 'data:$signature'
        : 'kode:${await hash(key(fileCode))}';
    final receipts = await rows(
      'SELECT id,signature FROM import_receipts WHERE id=? OR signature=?',
      [receiptId, signature],
    );
    if (receipts.any(
      (r) => r.id == receiptId && r.str('signature') != signature,
    )) {
      throw const KosmanError(
        'Kode impor: pernah dipakai untuk data yang berbeda. Periksa kode ini.',
      );
    }
    if (receipts.isNotEmpty) {
      return ImportOutcome(
        row,
        ImportDisposition.skipped,
        'Data ini sudah tersimpan.',
      );
    }
    final matching = (await tenants(includeArchived: true))
        .where(
          (r) =>
              key(r.str('name')) == key(name) &&
              normalizePhone(r.str('phone')) == normalizedPhone,
        )
        .toList();
    if (matching.length > 1) {
      throw const KosmanError(
        'Nama / WhatsApp: beberapa profil cocok. Periksa sebelum mengimpor.',
      );
    }
    final existing = matching.firstOrNull;
    if (existing?.num('archived') == 1) {
      throw const KosmanError('Nama penghuni: profil cocok sudah diarsipkan.');
    }

    const rentalColumns = [
      'property',
      'room',
      'start',
      'end',
      'duration',
      'unit',
      'rate',
      'total',
      'first_end',
      'due',
      'received',
      'paid_date',
      'method',
      'deposit',
      'deposit_date',
    ];
    final leased = rentalColumns.any((column) => row.value(column).isNotEmpty);
    if (!leased) {
      if (existing != null && !useExisting) throw const _ExistingTenant();
      if (existing != null) {
        return ImportOutcome(
          row,
          ImportDisposition.skipped,
          'Profil yang sudah ada tetap digunakan.',
        );
      }
      final person = await saveTenant(
        name: name,
        phone: phone,
        emergency: row.value('emergency'),
        notes: row.value('notes'),
      );
      if (row.value('identity').isNotEmpty) {
        await setSetting('tenant_identity_$person', row.value('identity'));
      }
      await _writeRow('import_receipts', {
        'id': receiptId,
        'signature': signature,
        'created': stamp(),
      });
      return ImportOutcome(
        row,
        ImportDisposition.ready,
        'Profil penghuni baru',
      );
    }

    final roomName = row.value('room');
    final start = date('start');
    if (roomName.isEmpty) {
      throw const KosmanError('Nomor kamar: wajib diisi untuk sewa.');
    }
    if (start.isEmpty) {
      throw const KosmanError('Tanggal masuk: wajib diisi untuk sewa.');
    }
    final target = await resolveProperty();
    final matchingRoom = (await rooms(property: target))
        .where((r) => r.id == roomName || key(r.str('name')) == key(roomName))
        .toList();
    if (matchingRoom.length != 1) {
      throw KosmanError(
        'Nomor kamar: “$roomName” belum ada di properti ini atau tidak unik.',
      );
    }
    final room = matchingRoom.single;
    final unit = switch (importKey(row.value('unit'))) {
      '' || 'bulanan' || 'monthly' || 'bulan' => LeaseUnit.monthly,
      'harian' || 'daily' || 'hari' => LeaseUnit.daily,
      'mingguan' || 'weekly' || 'minggu' => LeaseUnit.weekly,
      'custom' || 'khusus' || 'periode' => LeaseUnit.custom,
      _ => throw const KosmanError(
        'Jenis sewa: pilih Harian, Mingguan, Bulanan, atau Custom.',
      ),
    };
    final duration = row.value('duration');
    var end = date('end');
    if (duration.isNotEmpty) {
      final count = int.tryParse(duration);
      if (count == null || count <= 0 || count > 3660) {
        throw const KosmanError(
          'Durasi: gunakan angka 1–3660 sesuai jenis sewa.',
        );
      }
      final calculated = leaseEnd(start, unit, count);
      if (end.isNotEmpty && end != calculated) {
        throw KosmanError(
          'Durasi / Hari terakhir sewa: seharusnya ${dateLabel(calculated)}.',
        );
      }
      end = calculated;
    }
    if (end.isEmpty || start.compareTo(end) > 0) {
      throw const KosmanError(
        'Hari terakhir sewa: isi tanggal akhir atau durasi yang valid.',
      );
    }
    if (existing != null) {
      final existingLease = (await rentals(
        tenant: existing.id,
        room: room.id,
      )).any((r) => r.str('start') == start && r.str('end') == end);
      if (existingLease) {
        return ImportOutcome(
          row,
          ImportDisposition.skipped,
          'Sewa dengan kamar dan tanggal yang sama sudah tercatat. Tinjau pembayaran melalui detail sewa.',
        );
      }
      if (!useExisting) throw const _ExistingTenant();
    }

    final explicitTotal = amount('total');
    final explicitRate = amount('rate');
    final rate = explicitRate > 0
        ? explicitRate
        : unit == LeaseUnit.custom
        ? explicitTotal
        : roomRate(room, unit);
    if (rate <= 0) {
      throw const KosmanError(
        'Tarif sewa: isi tarif sesuai jenis sewa, atau total harga untuk Custom.',
      );
    }
    final specifiedFirstEnd = date('first_end');
    if (specifiedFirstEnd.isNotEmpty &&
        (unit == LeaseUnit.monthly || unit == LeaseUnit.custom)) {
      throw const KosmanError(
        'Akhir tagihan pertama: isi hanya untuk sewa harian atau mingguan.',
      );
    }
    final firstEnd = specifiedFirstEnd.isEmpty ? end : specifiedFirstEnd;
    if (firstEnd.compareTo(start) < 0 || firstEnd.compareTo(end) > 0) {
      throw const KosmanError(
        'Akhir tagihan pertama: tanggal harus berada dalam masa sewa.',
      );
    }
    if (unit == LeaseUnit.weekly) leasePrice(unit, rate, start, end);
    final total = leasePrice(unit, rate, start, firstEnd);
    final initial = explicitTotal > 0 ? explicitTotal : total;
    final due = date('due');
    final received = amount('received');
    final paid = date('paid_date');
    final deposit = amount('deposit');
    final depositDate = date('deposit_date');
    if (received > initial) {
      throw const KosmanError('Uang masuk: nominal melebihi total tagihan.');
    }
    if (received > 0 && (paid.isEmpty || paid.compareTo(today()) > 0)) {
      throw const KosmanError(
        'Tanggal bayar: isi tanggal uang diterima, paling lambat hari ini.',
      );
    }
    if (deposit > 0 &&
        (depositDate.isEmpty || depositDate.compareTo(today()) > 0)) {
      throw const KosmanError(
        'Tanggal deposit: isi tanggal titipan diterima, paling lambat hari ini.',
      );
    }
    final method = switch (importKey(row.value('method'))) {
      '' || 'tunai' || 'cash' => 'Tunai',
      'transfer' || 'bank' || 'transferbank' => 'Transfer',
      _ => 'Lainnya',
    };
    await registerLease(
      tenant: existing?.id,
      name: name,
      phone: phone,
      notes: row.value('notes'),
      identity: row.value('identity'),
      emergency: row.value('emergency'),
      room: room.id,
      start: start,
      end: end,
      unit: unit,
      rate: rate,
      firstAmount: initial,
      firstPeriod: unit == LeaseUnit.monthly ? null : '$start/$firstEnd',
      due: due.isEmpty ? start : due,
      deposit: deposit,
      payment: received == 0
          ? PayChoice.unpaid
          : received == initial
          ? PayChoice.full
          : PayChoice.partial,
      partialAmount: received,
      paymentDate: paid.isEmpty ? null : paid,
      method: method,
      depositDate: depositDate.isEmpty ? null : depositDate,
    );
    await _writeRow('import_receipts', {
      'id': receiptId,
      'signature': signature,
      'created': stamp(),
    });
    return ImportOutcome(
      row,
      ImportDisposition.ready,
      '${room.str('name')} · ${dateLabel(start)} – ${dateLabel(end)}\n'
      'Tagihan ${rupiah(initial)} · Diterima ${rupiah(received)} · Sisa ${rupiah(initial - received)}'
      '${deposit > 0 ? '\nDeposit ${rupiah(deposit)}' : ''}',
    );
  }
}
