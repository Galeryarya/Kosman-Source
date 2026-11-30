part of 'store.dart';

extension OperationsStore on Store {
  Future<List<Record>> prospects({String? property, String? room}) => rows(
    '''
    SELECT x.*, COALESCE(r.name,'') AS room, COALESCE(p.name,'') AS property,
      COALESCE(p.id,'') AS property_id
    FROM prospects x LEFT JOIN rooms r ON r.id=x.room_id
    LEFT JOIN properties p ON p.id=r.property_id
    WHERE (?='' OR p.id=?) AND (?='' OR x.room_id=?)
    ORDER BY (x.status<>'open'), (x.visit=''), x.visit, x.created DESC
    ''',
    [property ?? '', property ?? '', room ?? '', room ?? ''],
  );

  Future<void> saveProspect({
    String? id,
    required String name,
    required String phone,
    required String room,
    required String desired,
    required String visit,
    required String notes,
    bool active = true,
  }) => db.transaction(() async {
    Store._required(name, 'Nama calon penghuni');
    for (final value in [desired, visit]) {
      if (value.isNotEmpty) Store._date(value);
    }
    final fields = {
      'name': name.trim(),
      'phone': phone.trim(),
      'room_id': room.isEmpty ? null : room,
      'desired': desired,
      'visit': visit,
      'notes': notes.trim(),
      'status': active ? 'open' : 'lost',
    };
    if (id == null) {
      await _insert('prospects', fields);
    } else {
      final old = await _one('SELECT status FROM prospects WHERE id=?', [id]);
      if (old.str('status') == 'converted') {
        throw const KosmanError('Calon penghuni sudah menjadi penyewa.');
      }
      await _update('prospects', id, fields);
    }
    await _audit('Calon penghuni disimpan');
  });

  Future<void> planCheckout(String id, String date) => db.transaction(() async {
    final lease = await _one('SELECT * FROM rentals WHERE id=?', [id]);
    if (lease.num('closed') == 1) {
      throw const KosmanError('Penyewaan sudah ditutup.');
    }
    if (date.isNotEmpty) {
      Store._date(date);
      if (date.compareTo(lease.str('start')) < 0 ||
          date.compareTo(today()) < 0) {
        throw const KosmanError(
          'Pilih tanggal mulai hari ini atau lebih baru, setelah penghuni masuk.',
        );
      }
    }
    await _update('rentals', id, {'checkout_plan': date});
    await _audit(
      date.isEmpty ? 'Jadwal checkout dihapus' : 'Checkout dijadwalkan',
    );
  });

  Future<List<Record>> calendarEntries(String month, {String? property}) {
    final (start, end) = billPeriodBounds(month);
    return rows(
      '''
      WITH calendar AS (
        SELECT s.id AS target, r.property_id, r.name AS room, t.name AS title,
          s.start AS date, 'Masuk' AS kind, '' AS detail
        FROM rentals s JOIN rooms r ON r.id=s.room_id JOIN tenants t ON t.id=s.tenant_id
        WHERE NOT EXISTS (SELECT 1 FROM rental_events e WHERE e.next_rental_id=s.id)
        UNION ALL
        SELECT s.id,r.property_id,r.name,t.name,s.end,'Akhir sewa','Akhir kontrak'
        FROM rentals s JOIN rooms r ON r.id=s.room_id JOIN tenants t ON t.id=s.tenant_id
        WHERE s.closed=0
        UNION ALL
        SELECT s.id,r.property_id,r.name,t.name,s.checkout_plan,'Checkout','Terjadwal'
        FROM rentals s JOIN rooms r ON r.id=s.room_id JOIN tenants t ON t.id=s.tenant_id
        WHERE s.closed=0 AND s.checkout_plan<>''
        UNION ALL
        SELECT s.id,r.property_id,r.name,t.name,e.date,'Checkout','Selesai'
        FROM rental_events e JOIN rentals s ON s.id=e.rental_id
        JOIN rooms r ON r.id=s.room_id JOIN tenants t ON t.id=s.tenant_id
        WHERE e.action='Penyewaan diakhiri'
        UNION ALL
        SELECT s.id,r.property_id,r.name,t.name,e.date,'Pindah','Masuk kamar tujuan'
        FROM rental_events e JOIN rentals s ON s.id=e.next_rental_id
        JOIN rooms r ON r.id=s.room_id JOIN tenants t ON t.id=s.tenant_id
        WHERE e.action='Penghuni pindah kamar'
        UNION ALL
        SELECT b.id,r.property_id,r.name,t.name,b.due,'Tagihan',
          CASE WHEN b.amount>COALESCE((SELECT SUM(x.amount) FROM payments x WHERE x.bill_id=b.id),0)
            THEN 'Ada sisa tagihan' ELSE 'Lunas' END
        FROM bills b JOIN rentals s ON s.id=b.rental_id
        JOIN rooms r ON r.id=s.room_id JOIN tenants t ON t.id=s.tenant_id
        UNION ALL
        SELECT m.id,r.property_id,r.name,m.title,m.scheduled,'Perawatan',m.status
        FROM maintenance m JOIN rooms r ON r.id=m.room_id WHERE m.scheduled<>''
        UNION ALL
        SELECT x.id,COALESCE(r.property_id,''),COALESCE(r.name,''),x.name,x.visit,'Survei','Calon penghuni'
        FROM prospects x LEFT JOIN rooms r ON r.id=x.room_id WHERE x.status='open' AND x.visit<>''
      )
      SELECT c.*,COALESCE(p.name,'') AS property
      FROM calendar c LEFT JOIN properties p ON p.id=c.property_id
      WHERE c.date BETWEEN ? AND ? AND (?='' OR c.property_id=?)
      ORDER BY c.date,c.kind,c.title
      ''',
      [start, end, property ?? '', property ?? ''],
    );
  }
}
