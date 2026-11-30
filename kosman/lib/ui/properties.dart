import 'agenda.dart';
import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../services/import_excel.dart';
import '../services/whatsapp.dart';
import 'message.dart';
import 'bulk.dart';
import 'operations.dart';
import '../services/files.dart';
import 'components.dart';
import 'rentals.dart';
import 'profile.dart';
import 'finance.dart';
import 'session.dart';

class PropertiesPage extends StatefulWidget {
  const PropertiesPage({super.key});
  @override
  State<PropertiesPage> createState() => _PropertiesPageState();
}

class _PropertiesPageState extends State<PropertiesPage> {
  final filters = ValueNotifier((query: '', status: 'Semua'));

  @override
  void dispose() {
    filters.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DataScreen(
    read: (s) async => (
      await s.store.properties(includeArchived: true),
      await s.store.rooms(includeArchived: true),
    ),
    render: (context, s, data) {
      final (properties, rooms) = data;
      final active = properties.where((p) => p.num('archived') == 0);
      final totalRooms = rooms
          .where(
            (r) => r.num('archived') == 0 && r.num('property_archived') == 0,
          )
          .length;
      return PageList([
        Row(
          children: [
            Expanded(
              child: Text(
                '${active.length} properti aktif · $totalRooms kamar',
                style: const TextStyle(
                  color: subdued,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (properties.isNotEmpty)
              FilledButton.icon(
                onPressed: () => propertyForm(context, s),
                icon: const Icon(Icons.add, size: 19),
                label: const Text('Tambah properti'),
              ),
          ],
        ),
        if (properties.isEmpty)
          Empty(
            Icons.apartment_outlined,
            'Belum ada properti',
            'Tambahkan properti sebelum membuat daftar kamar.',
            action: 'Tambah properti',
            onAction: () => propertyForm(context, s),
          )
        else ...[
          TextField(
            onChanged: (value) => filters.value = (
              query: value.trim().toLowerCase(),
              status: filters.value.status,
            ),
            style: const TextStyle(color: charcoal, fontSize: 14),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Cari properti atau alamat',
            ),
          ),
          ValueListenableBuilder(
            valueListenable: filters,
            builder: (context, filter, _) {
              final visible = properties.where((p) {
                final pRooms = rooms.where(
                  (r) => r.str('property_id') == p.id && r.num('archived') == 0,
                );
                final archived = p.num('archived') == 1;
                return '${p.str('name')} ${p.str('address')}'
                        .toLowerCase()
                        .contains(filter.query) &&
                    switch (filter.status) {
                      'Tersedia' =>
                        !archived &&
                            pRooms.any(
                              (r) =>
                                  r.str('active_id').isEmpty &&
                                  r.num('reserved') == 0,
                            ),
                      'Arsip' => archived,
                      _ => true,
                    };
              }).toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final name in ['Semua', 'Tersedia', 'Arsip'])
                          Padding(
                            padding: const EdgeInsets.only(right: 7),
                            child: ChoiceChip(
                              label: Text(name),
                              selected: name == filter.status,
                              showCheckmark: false,
                              onSelected: (_) => filters.value = (
                                query: filter.query,
                                status: name,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (visible.isEmpty)
                    const Empty(
                      Icons.search_off_rounded,
                      'Tidak ada properti',
                      'Coba ubah kata kunci atau filter.',
                    ),
                  for (final row in visible)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: PropertyCard(
                        row: row,
                        rooms: rooms
                            .where(
                              (r) =>
                                  r.str('property_id') == row.id &&
                                  r.num('archived') == 0,
                            )
                            .toList(),
                        session: s,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ]);
    },
  );
}

class PropertyCard extends StatelessWidget {
  const PropertyCard({
    super.key,
    required this.row,
    required this.rooms,
    required this.session,
  });
  final Record row;
  final List<Record> rooms;
  final Session session;

  @override
  Widget build(BuildContext context) {
    final occupied = rooms.where((r) => r.str('active_id').isNotEmpty).length;
    final ratio = rooms.isEmpty ? 0.0 : occupied / rooms.length;
    return Surface(
      padding: EdgeInsets.zero,
      onTap: () => go(context, PropertyPage(row.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PropertyThumbnail(session: session, id: row.id),
          Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        row.str('name'),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (row.num('archived') == 1)
                      const Status('Arsip')
                    else
                      Status('${(ratio * 100).round()}% terisi'),
                  ],
                ),
                if (row.str('address').isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.place_outlined,
                        size: 16,
                        color: subdued,
                      ),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          row.str('address'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: subdued, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 6,
                    color: forest,
                    backgroundColor: sage,
                  ),
                ),
                const SizedBox(height: 12),
                RoomCounts(
                  total: rooms.length,
                  occupied: occupied,
                  reserved: rooms
                      .where(
                        (r) =>
                            r.str('active_id').isEmpty &&
                            r.num('reserved') == 1,
                      )
                      .length,
                ),
                if (rooms.any(
                  (r) => r.str('active_id').isEmpty && r.num('reserved') == 1,
                ))
                  const Text(
                    'Ada kamar terjadwal',
                    style: TextStyle(color: subdued, fontSize: 12),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PropertyThumbnail extends StatelessWidget {
  const PropertyThumbnail({super.key, required this.session, required this.id});
  final Session session;
  final String id;

  Future<AttachmentInput?> load() async {
    final files = await session.store.attachments(id);
    final file = files
        .where(
          (r) => RegExp(
            r'\.(png|jpe?g|webp|gif)$',
            caseSensitive: false,
          ).hasMatch(r.str('name')),
        )
        .firstOrNull;
    return file == null ? null : session.store.readAttachment(file.id);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<AttachmentInput?>(
    future: load(),
    builder: (context, snapshot) {
      final image = snapshot.data;
      if (image == null) {
        return Container(
          height: 65,
          width: double.infinity,
          color: softGreen,
          child: const Stack(
            children: [
              Positioned(
                left: 15,
                top: 12,
                child: Icon(Icons.apartment_rounded, color: forest, size: 39),
              ),
              Positioned(
                right: 14,
                top: 22,
                child: Icon(Icons.chevron_right_rounded, color: forest),
              ),
            ],
          ),
        );
      }
      return SizedBox(
        height: 132,
        width: double.infinity,
        child: Image.memory(
          image.bytes,
          fit: BoxFit.cover,
          cacheWidth: 720,
          errorBuilder: (_, __, ___) => const ColoredBox(
            color: softGreen,
            child: Center(
              child: Icon(Icons.apartment_rounded, color: forest, size: 38),
            ),
          ),
        ),
      );
    },
  );
}

Future<void> propertyForm(
  BuildContext context,
  Session s, [
  Record? row,
]) async {
  final defaults = row == null
      ? (0, '')
      : await s.store.propertyDefaults(row.id);
  if (!context.mounted) return;
  await edit(
    context,
    s,
    row == null ? 'Tambah properti' : 'Edit properti',
    [
      Field('name', 'Nama properti', initial: row?.str('name') ?? ''),
      Field(
        'address',
        'Alamat',
        initial: row?.str('address') ?? '',
        required: false,
        multiline: true,
      ),
      Field(
        'notes',
        'Fasilitas dan catatan properti',
        initial: row?.str('notes') ?? '',
        required: false,
        multiline: true,
      ),
      Field(
        'rate',
        'Tarif standar kamar',
        kind: FieldKind.money,
        required: false,
        initial: defaults.$1 > 0 ? defaults.$1.toString() : '',
        help: 'Terisi otomatis ketika menambah kamar.',
      ),
      Field(
        'roomNotes',
        'Fasilitas / aturan sewa standar',
        initial: defaults.$2,
        required: false,
        multiline: true,
      ),
      const Field(
        'file',
        'Lampirkan foto',
        kind: FieldKind.file,
        required: false,
      ),
    ],
    (v) => s.store.db.transaction(() async {
      final id = await s.store.saveProperty(
        id: row?.id,
        name: v['name'],
        address: v['address'],
        notes: v['notes'],
        file: v.file,
      );
      await s.store.savePropertyDefaults(id, v.amount('rate'), v['roomNotes']);
    }),
  );
}

class PropertyPage extends StatelessWidget {
  const PropertyPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Detail properti',
    read: (s) async => (
      (await s.store.properties(
        includeArchived: true,
      )).firstWhere((row) => row.id == id),
      await s.store.rooms(property: id, includeArchived: true),
    ),
    render: (context, s, data) {
      final (row, rooms) = data;
      final active = rooms.where((r) => r.num('archived') == 0);
      final occupied = active
          .where((r) => r.str('active_id').isNotEmpty)
          .length;
      return PageList([
        Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: PropertyThumbnail(session: s, id: id),
              ),
              const SizedBox(height: 12),
              Text(
                row.str('name'),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              if (row.str('address').isNotEmpty) Text(row.str('address')),
              if (row.str('notes').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(row.str('notes')),
                ),
              const SizedBox(height: 10),
            ],
          ),
        ),
        OccupancyCard(
          title: 'Okupansi kamar',
          total: active.length,
          occupied: occupied,
          reserved: active
              .where(
                (r) => r.str('active_id').isEmpty && r.num('reserved') == 1,
              )
              .length,
        ),
        actionRow(
          'Edit properti',
          () => propertyForm(context, s, row),
          row,
          context,
          s,
          'properties',
        ),
        Attachments(id),
        if (row.num('archived') == 0)
          Surface(
            padding: const EdgeInsets.all(8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: FeatureButton(
                    Icons.add_home_work_outlined,
                    'Tambah kamar',
                    onTap: () => roomForm(context, s, id),
                  ),
                ),
                Expanded(
                  child: FeatureButton(
                    Icons.playlist_add_rounded,
                    'Kamar massal',
                    onTap: () => bulkRooms(context, s, id),
                  ),
                ),
                Expanded(
                  child: FeatureButton(
                    Icons.table_view_outlined,
                    'Impor Excel',
                    onTap: () => go(
                      context,
                      ExcelImportPage(ImportKind.rooms, property: id),
                    ),
                  ),
                ),
              ],
            ),
          ),
        Section(
          'Daftar kamar',
          action: row.num('archived') == 0 ? 'Tambah' : null,
          onAction: () => roomForm(context, s, id),
        ),
        if (rooms.isEmpty)
          const Empty(
            Icons.meeting_room_outlined,
            'Belum ada kamar',
            'Simpan kode kamar dan harga sewanya.',
          ),
        for (final room in rooms) roomTile(context, room),
      ]);
    },
  );
}

Widget roomTile(BuildContext context, Record row) => Tile(
  Icons.meeting_room_outlined,
  row.str('name'),
  subtitle: [
    if (row.str('occupant').isNotEmpty) row.str('occupant'),
    if (row.str('lease_end').isNotEmpty) remainingLabel(row.str('lease_end')),
    roomRatesLabel(row),
  ].join(' · '),
  trailing: Status(
    row.num('archived') == 1
        ? 'Arsip'
        : row.str('occupant').isEmpty
        ? (row.num('reserved') == 1 ? 'Terjadwal' : 'Tersedia')
        : 'Terisi',
  ),
  onTap: () => go(context, RoomPage(row.id)),
);

Future<void> roomForm(
  BuildContext context,
  Session s,
  String property, [
  Record? row,
  bool duplicate = false,
]) async {
  final defaults = await s.store.propertyDefaults(property);
  if (!context.mounted) return;
  final editing = row != null && !duplicate;
  await edit(
    context,
    s,
    editing
        ? 'Edit kamar'
        : duplicate
        ? 'Duplikat kamar'
        : 'Tambah kamar',
    [
      Field(
        'name',
        'Nama atau nomor kamar',
        initial: editing ? row.str('name') : '',
      ),
      Field(
        'rate',
        'Tarif bulanan',
        kind: FieldKind.money,
        required: false,
        initial: row == null
            ? (defaults.$1 > 0 ? defaults.$1.toString() : '')
            : (roomRate(row, LeaseUnit.monthly) > 0
                  ? roomRate(row, LeaseUnit.monthly).toString()
                  : ''),
        help: 'Isi minimal satu tarif. Harga custom diatur saat membuat sewa.',
      ),
      Field(
        'daily',
        'Tarif harian',
        kind: FieldKind.money,
        required: false,
        initial: row?.str('daily_rate') ?? '',
      ),
      Field(
        'weekly',
        'Tarif mingguan',
        kind: FieldKind.money,
        required: false,
        initial: row?.str('weekly_rate') ?? '',
      ),
      Field(
        'notes',
        'Fasilitas dan catatan',
        initial: row?.str('notes') ?? defaults.$2,
        required: false,
        multiline: true,
      ),
      const Field(
        'file',
        'Lampirkan foto',
        kind: FieldKind.file,
        required: false,
      ),
    ],
    (v) => s.store.saveRoom(
      id: editing ? row.id : null,
      property: property,
      name: v['name'],
      rate: v.amount('rate'),
      dailyRate: v.amount('daily'),
      weeklyRate: v.amount('weekly'),
      notes: v['notes'],
      file: v.file,
    ),
    repeat: !editing,
  );
}

class RoomPage extends StatelessWidget {
  const RoomPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Detail kamar',
    read: (s) async => (
      (await s.store.rooms(
        includeArchived: true,
      )).firstWhere((row) => row.id == id),
      await s.store.rentals(room: id),
    ),
    render: (context, s, data) {
      final (row, rentals) = data;
      return PageList([
        Tile(
          Icons.meeting_room_outlined,
          row.str('name'),
          subtitle: [row.str('property'), roomRatesLabel(row)].join('\n'),
        ),
        if (row.str('active_id').isNotEmpty) ...[
          Tile(
            Icons.person_outline,
            row.str('occupant'),
            subtitle: remainingLabel(row.str('lease_end')),
            onTap: () => go(context, TenantPage(row.str('occupant_id'))),
          ),
          FilledButton.icon(
            onPressed: () => go(context, RentalPage(row.str('active_id'))),
            icon: const Icon(Icons.event_note_outlined),
            label: const Text('Kelola penyewaan aktif'),
          ),
        ] else if (row.num('archived') + row.num('property_archived') == 0 &&
            row.num('reserved') == 0)
          FilledButton.icon(
            onPressed: () => rentalForm(context, s, room: id),
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Daftarkan penghuni & sewa'),
          ),
        if (row.str('active_id').isEmpty && row.num('reserved') == 1)
          const Tile(
            Icons.event_outlined,
            'Kamar terjadwal',
            subtitle: 'Buka riwayat penyewaan untuk melihat jadwal masuk.',
          ),
        if (row.num('archived') + row.num('property_archived') == 0)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () =>
                    roomForm(context, s, row.str('property_id'), row, true),
                child: const Text('Duplikat kamar'),
              ),
              OutlinedButton(
                onPressed: () => maintenanceForm(context, s, null, id),
                child: const Text('Catat pemeliharaan'),
              ),
            ],
          ),
        if (row.str('notes').isNotEmpty) Surface(child: Text(row.str('notes'))),
        Tile(
          Icons.person_search_outlined,
          'Calon penghuni kamar ini',
          onTap: () => go(context, ProspectsPage(room: id)),
        ),
        if (row.num('property_archived') == 0)
          actionRow(
            'Edit kamar',
            () => roomForm(context, s, row.str('property_id'), row),
            row,
            context,
            s,
            'rooms',
          ),
        Attachments(id),
        Section(
          'Riwayat penyewaan',
          action: null,
          onAction: () => rentalForm(context, s, room: id),
        ),
        if (rentals.isEmpty)
          const Empty(
            Icons.event_note_outlined,
            'Belum ada penyewaan',
            'Riwayat penyewaan kamar tampil di sini.',
          ),
        for (final record in rentals) rentalTile(context, record),
      ]);
    },
  );
}

class TenantsPage extends StatefulWidget {
  const TenantsPage({super.key});
  @override
  State<TenantsPage> createState() => _TenantsPageState();
}

class _TenantsPageState extends State<TenantsPage> {
  final filters = ValueNotifier((query: '', status: 'Semua', property: ''));
  @override
  void dispose() {
    filters.dispose();
    super.dispose();
  }

  bool active(Record r) =>
      r.num('archived') == 0 && r.str('active_id').isNotEmpty;
  @override
  Widget build(BuildContext context) => DataScreen(
    read: (s) async => (
      await s.store.tenants(includeArchived: true),
      await s.store.properties(includeArchived: true),
    ),
    render: (context, s, data) {
      final (rows, properties) = data;
      return PageList([
        Row(
          children: [
            Expanded(
              child: Text(
                '${rows.where(active).length} penghuni aktif',
                style: const TextStyle(
                  color: subdued,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (rows.isNotEmpty)
              FilledButton.icon(
                onPressed: () => tenantForm(context, s),
                icon: const Icon(Icons.person_add_alt_1, size: 19),
                label: const Text('Tambah penghuni'),
              ),
          ],
        ),
        Surface(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Expanded(
                child: FeatureButton(
                  Icons.person_add_alt_1,
                  'Penghuni + sewa',
                  onTap: () => rentalForm(context, s),
                ),
              ),
              Expanded(
                child: FeatureButton(
                  Icons.table_view_outlined,
                  'Impor Excel',
                  onTap: () =>
                      go(context, const ExcelImportPage(ImportKind.tenants)),
                ),
              ),
            ],
          ),
        ),
        Tile(
          Icons.person_search_outlined,
          'Calon penghuni',
          subtitle: 'Minat kamar dan jadwal survei',
          onTap: () => go(context, const ProspectsPage()),
        ),
        if (rows.isEmpty)
          Empty(
            Icons.groups_outlined,
            'Belum ada penghuni',
            'Simpan data penghuni sebelum membuat penyewaan.',
            action: 'Tambah penghuni',
            onAction: () => tenantForm(context, s),
          )
        else ...[
          TextField(
            onChanged: (value) {
              final f = filters.value;
              filters.value = (
                query: value.trim().toLowerCase(),
                status: f.status,
                property: f.property,
              );
            },
            style: const TextStyle(color: charcoal, fontSize: 14),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Cari nama, kamar, atau telepon',
            ),
          ),
          DropdownButtonFormField<String>(
            value: properties.any((p) => p.id == filters.value.property)
                ? filters.value.property
                : '',
            isExpanded: true,
            dropdownColor: Colors.white,
            style: const TextStyle(
              color: charcoal,
              fontFamily: 'Inter',
              fontSize: 14,
            ),
            decoration: const InputDecoration(labelText: 'Properti'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Semua properti')),
              for (final p in properties)
                DropdownMenuItem(
                  value: p.id,
                  child: Text(p.str('name'), overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (value) {
              final f = filters.value;
              filters.value = (
                query: f.query,
                status: f.status,
                property: value ?? '',
              );
            },
          ),
          ValueListenableBuilder(
            valueListenable: filters,
            builder: (context, f, _) {
              final filtered = rows.where((r) {
                final status = r.num('archived') == 1
                    ? 'Arsip'
                    : active(r)
                    ? 'Aktif'
                    : r.str('planned_id').isNotEmpty
                    ? 'Terjadwal'
                    : 'Nonaktif';
                return '${r.str('name')} ${r.str('phone')} ${r.str('room')} ${r.str('property')}'
                        .toLowerCase()
                        .contains(f.query) &&
                    (f.property.isEmpty ||
                        r.str('property_id') == f.property) &&
                    (f.status == 'Semua' || f.status == status);
              }).toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final status in [
                          'Semua',
                          'Aktif',
                          'Nonaktif',
                          'Terjadwal',
                          'Arsip',
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 7),
                            child: ChoiceChip(
                              label: Text(status),
                              selected: f.status == status,
                              showCheckmark: false,
                              onSelected: (_) => filters.value = (
                                query: f.query,
                                status: status,
                                property: f.property,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (filtered.isEmpty)
                    const Empty(
                      Icons.search_off,
                      'Penghuni tidak ditemukan',
                      'Coba kata kunci atau filter lain.',
                    ),
                  for (final row in filtered)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Surface(
                        onTap: () => go(context, TenantPage(row.id)),
                        child: Row(
                          children: [
                            ProfileAvatar(
                              OwnerProfile(row.str('name'), 'name').initials,
                              size: 42,
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    row.str('name'),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                  if (row.str('room').isNotEmpty)
                                    Text(
                                      '${row.str('property')} · ${row.str('room')}',
                                      style: const TextStyle(
                                        color: subdued,
                                        fontSize: 12,
                                      ),
                                    ),
                                  if (row.str('lease_end').isNotEmpty)
                                    Text(
                                      remainingLabel(row.str('lease_end')),
                                      style: TextStyle(
                                        color:
                                            daysRemaining(
                                                  row.str('lease_end'),
                                                ) <=
                                                0
                                            ? danger
                                            : daysRemaining(
                                                    row.str('lease_end'),
                                                  ) <=
                                                  7
                                            ? warning
                                            : forest,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  if (row.str('active_id').isEmpty &&
                                      row.str('planned_start').isNotEmpty)
                                    Text(
                                      'Masuk ${dateLabel(row.str('planned_start'))}',
                                      style: const TextStyle(
                                        color: subdued,
                                        fontSize: 12,
                                      ),
                                    ),
                                  if (row.str('phone').isNotEmpty)
                                    Text(
                                      row.str('phone'),
                                      style: const TextStyle(
                                        color: subdued,
                                        fontSize: 12,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Status(
                              row.num('archived') == 1
                                  ? 'Arsip'
                                  : active(row)
                                  ? 'Aktif'
                                  : row.str('planned_id').isNotEmpty
                                  ? 'Terjadwal'
                                  : 'Nonaktif',
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ]);
    },
  );
}

Future<void> tenantForm(BuildContext context, Session s, [Record? row]) async {
  final identity = row == null
      ? ''
      : await s.store.setting('tenant_identity_${row.id}');
  if (!context.mounted) return;
  await edit(
    context,
    s,
    row == null ? 'Tambah penghuni' : 'Edit penghuni',
    [
      Field('name', 'Nama lengkap', initial: row?.str('name') ?? ''),
      Field(
        'phone',
        'Nomor WhatsApp',
        phone: true,
        required: false,
        initial: row?.str('phone') ?? '',
      ),
      Field('identity', 'Nomor identitas', required: false, initial: identity),
      Field(
        'emergency',
        'Kontak darurat',
        required: false,
        initial: row?.str('emergency') ?? '',
      ),
      Field(
        'notes',
        'Catatan',
        required: false,
        multiline: true,
        initial: row?.str('notes') ?? '',
      ),
      const Field(
        'file',
        'Lampirkan dokumen',
        required: false,
        kind: FieldKind.file,
      ),
    ],
    (v) => s.store.db.transaction(() async {
      final id = await s.store.saveTenant(
        id: row?.id,
        name: v['name'],
        phone: v['phone'],
        emergency: v['emergency'],
        notes: v['notes'],
        file: v.file,
      );
      await s.store.setSetting('tenant_identity_$id', v['identity']);
    }),
    repeat: row == null,
  );
}

class TenantPage extends StatelessWidget {
  const TenantPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Detail penghuni',
    read: (s) async {
      final row = (await s.store.tenants(
        includeArchived: true,
      )).firstWhere((r) => r.id == id);
      final rentals = await s.store.rentals(tenant: id);
      final current =
          rentals.where((r) => r.id == row.str('active_id')).firstOrNull ??
          rentals.where((r) => r.num('closed') == 0).firstOrNull;
      return (
        row,
        rentals,
        current,
        await s.store.payments(tenant: id),
        (await s.store.bills()).where((b) => b.str('tenant_id') == id).toList(),
        current == null ? <Record>[] : await s.store.linkedBills(current.id),
        current == null
            ? <Record>[]
            : await s.store.depositBalances(current.id),
        await s.store.setting('tenant_identity_$id'),
      );
    },
    render: (context, s, data) {
      final (
        row,
        rentals,
        current,
        payments,
        bills,
        leaseBills,
        deposits,
        identity,
      ) = data;
      final open = bills.where((b) => b.num('balance') > 0).toList();
      return PageList([
        Surface(
          child: Row(
            children: [
              ProfileAvatar(
                OwnerProfile(row.str('name'), 'name').initials,
                size: 52,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row.str('name'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      row.str('phone').isEmpty
                          ? 'Nomor WhatsApp belum diisi'
                          : row.str('phone'),
                      style: const TextStyle(color: subdued),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (current != null) ...[
          RentalSummary(current, leaseBills, deposits),
          if (current.num('closed') == 0) ...[
            if (open.isNotEmpty)
              FilledButton.icon(
                onPressed: () => go(context, BillPage(open.first.id)),
                icon: const Icon(Icons.payments_outlined),
                label: const Text('Catat pembayaran'),
              ),
            messageButton(
              context,
              s,
              current,
              MessageKind.lease,
              label: 'Pengingat via WhatsApp',
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final change in RentalChange.values)
                  OutlinedButton(
                    onPressed: () => changeForm(context, s, current, change),
                    child: Text(changeLabel(change)),
                  ),
                OutlinedButton(
                  onPressed: () => go(context, RentalPage(current.id)),
                  child: const Text('Detail penyewaan'),
                ),
              ],
            ),
          ],
        ] else if (row.num('archived') == 0)
          FilledButton.icon(
            onPressed: () => rentalForm(context, s, tenant: id),
            icon: const Icon(Icons.event_note_outlined),
            label: const Text('Buat penyewaan'),
          ),
        const Section('Tagihan & pembayaran'),
        if (bills.isEmpty) const Text('Belum ada tagihan.'),
        if (open.isNotEmpty)
          Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Total tagihan belum lunas',
                  style: TextStyle(color: subdued),
                ),
                Money(
                  open.fold(0, (sum, r) => sum + r.num('balance')),
                  size: 22,
                  color: warning,
                ),
              ],
            ),
          ),
        for (final bill in bills) billTile(context, bill),
        const Section('Identitas dan kontak'),
        if (identity.isNotEmpty)
          Tile(Icons.badge_outlined, 'Nomor identitas', subtitle: identity),
        if (row.str('emergency').isNotEmpty)
          Tile(
            Icons.contact_phone_outlined,
            'Kontak darurat',
            subtitle: row.str('emergency'),
          ),
        if (row.str('notes').isNotEmpty) Surface(child: Text(row.str('notes'))),
        actionRow(
          'Edit penghuni',
          () => tenantForm(context, s, row),
          row,
          context,
          s,
          'tenants',
        ),
        Attachments(id),
        const Section('Riwayat penyewaan'),
        if (rentals.isEmpty) const Text('Belum ada riwayat penyewaan.'),
        for (final rental in rentals) rentalTile(context, rental),
        const Section('Riwayat pembayaran'),
        if (payments.isEmpty) const Text('Belum ada pembayaran.'),
        for (final payment in payments) paymentTile(context, payment),
      ]);
    },
  );
}

Widget actionRow(
  String label,
  VoidCallback editItem,
  Record row,
  BuildContext context,
  Session s,
  String table,
) {
  final archived = row.num('archived') == 1;
  return Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      OutlinedButton(onPressed: editItem, child: Text(label)),
      OutlinedButton(
        onPressed: () async {
          final action = archived ? 'Pulihkan' : 'Arsipkan';
          final accepted = await confirm(
            context,
            '$action ${row.str('name')}?',
            archived
                ? 'Data akan tampil kembali di daftar aktif.'
                : 'Data akan dipindahkan ke arsip. Riwayat tetap tersimpan.',
            action,
          );
          if (accepted && context.mounted) {
            await perform(
              context,
              s,
              () => s.store.archive(table, row.id, !archived),
              archived ? 'Data dipulihkan.' : 'Data diarsipkan.',
            );
          }
        },
        child: Text(archived ? 'Pulihkan' : 'Arsipkan'),
      ),
    ],
  );
}

class Attachments extends StatelessWidget {
  const Attachments(this.owner, {super.key});
  final String owner;
  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return FutureBuilder(
      future: session.store.attachments(owner),
      builder: (context, snapshot) {
        if (snapshot.hasError) return const Text('Lampiran gagal dibuka.');
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Section('Lampiran'),
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Tile(
                  Icons.attach_file,
                  row.str('name'),
                  onTap: () async {
                    try {
                      final file = await session.store.readAttachment(row.id);
                      if (!context.mounted) return;
                      final isImage = RegExp(
                        r'\.(png|jpe?g|webp|gif)$',
                        caseSensitive: false,
                      ).hasMatch(file.name);
                      if (isImage) {
                        await showDialog<void>(
                          context: context,
                          builder: (dialog) => AlertDialog(
                            title: Text(file.name),
                            content: Image.memory(
                              file.bytes,
                              errorBuilder: (_, __, ___) =>
                                  const Text('Foto tidak dapat dibuka.'),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dialog),
                                child: const Text('Tutup'),
                              ),
                            ],
                          ),
                        );
                      } else {
                        final allowed = await confirm(
                          context,
                          'Ekspor lampiran?',
                          'Pilih tujuan penyimpanan dokumen.',
                          'Simpan file',
                        );
                        if (allowed) await saveFile(file.name, file.bytes);
                      }
                    } catch (error) {
                      if (context.mounted) toast(context, describeError(error));
                    }
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
