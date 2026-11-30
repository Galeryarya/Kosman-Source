import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../services/whatsapp.dart';
import '../services/assistant_data.dart';
import 'components.dart';
import 'finance.dart';
import 'message.dart';
import 'operations.dart';
import 'properties.dart';
import 'rentals.dart';
import 'session.dart';

class AgendaPage extends StatefulWidget {
  const AgendaPage({super.key, this.date});
  final String? date;
  @override
  State<AgendaPage> createState() => _AgendaPageState();
}

class _AgendaPageState extends State<AgendaPage> {
  late final initial = DateTime.tryParse(widget.date ?? '') ?? DateTime.now();
  late var month = DateTime(initial.year, initial.month);
  late String? selected = widget.date;
  var filter = 'Semua';
  int? summaryFilter;

  void changeMonth(int delta) => setState(() {
    month = DateTime(month.year, month.month + delta);
    selected = null;
  });

  @override
  Widget build(BuildContext context) {
    final key = day(month).substring(0, 7);
    return DataScreen(
      title: 'Kalender operasional',
      read: (s) async => (
        await s.store.calendarEntries(key, property: s.property),
        await todayActions(s.store, property: s.property),
        await s.store.bills(property: s.property),
      ),
      render: (context, s, data) {
        final (rows, actions, bills) = data;
        final byBill = {for (final bill in bills) bill.id: bill};
        final filtered = rows
            .where((r) => filter == 'Semua' || r.str('kind') == filter)
            .toList();
        final dates = <String, List<Record>>{};
        for (final row in filtered) {
          dates.putIfAbsent(row.str('date'), () => []).add(row);
        }
        for (final events in dates.values) {
          events.sort((a, b) => agendaPriority(a).compareTo(agendaPriority(b)));
        }
        final days = DateTime(month.year, month.month + 1, 0).day;
        final padding = month.weekday - 1;
        final visible = filtered
            .where((r) => selected == null || r.str('date') == selected)
            .toList();
        final urgent = switch (summaryFilter) {
          0 => [
            for (final r in actions.overdue)
              {
                ...r,
                'kind': 'Tagihan',
                'target': r.id,
                'title': r.str('tenant'),
                'date': r.str('due'),
                'detail': 'Menunggak',
              },
          ],
          1 => [
            for (final r in actions.leases)
              {
                ...r,
                'kind': 'Akhir sewa',
                'target': r.id,
                'title': r.str('tenant'),
                'date': r.str('end'),
                'detail': remainingLabel(r.str('end')),
              },
          ],
          2 => [
            for (final r in actions.visits)
              {
                ...r,
                'kind': 'Survei',
                'target': r.id,
                'title': r.str('name'),
                'date': r.str('visit'),
                'detail': 'Calon penghuni',
              },
          ],
          _ => <Record>[],
        };
        final labels = [
          '${actions.overdue.length} tagihan menunggak',
          '${actions.leases.length} sewa hampir habis',
          '${actions.visits.length} survei hari ini',
        ];
        return PageList([
          const Section('Perlu ditindaklanjuti'),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (var i = 0; i < labels.length; i++)
                FilterChip(
                  label: Text(labels[i]),
                  selected: summaryFilter == i,
                  onSelected: (selected) =>
                      setState(() => summaryFilter = selected ? i : null),
                ),
            ],
          ),
          if (summaryFilter != null) ...[
            if (urgent.isEmpty) const Text('Belum ada agenda di kategori ini.'),
            for (final row in urgent)
              agendaCard(context, s, row, byBill[row.str('target')]),
          ],

          Surface(
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Bulan sebelumnya',
                      onPressed: () => changeMonth(-1),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Text(
                        dateLabel('$key-01').substring(2),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Bulan berikutnya',
                      onPressed: () => changeMonth(1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                Row(
                  children: [
                    for (final label in [
                      'Sen',
                      'Sel',
                      'Rab',
                      'Kam',
                      'Jum',
                      'Sab',
                      'Min',
                    ])
                      Expanded(
                        child: Center(
                          child: Text(
                            label,
                            style: const TextStyle(
                              color: subdued,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                for (var offset = 0; offset < days + padding; offset += 7)
                  Row(
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: calendarDay(
                            context,
                            offset + i - padding + 1,
                            days,
                            dates,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final kind in [
                'Semua',
                'Masuk',
                'Akhir sewa',
                'Checkout',
                'Pindah',
                'Tagihan',
                'Perawatan',
                'Survei',
              ])
                ChoiceChip(
                  label: Text(kind),
                  selected: filter == kind,
                  onSelected: (_) => setState(() => filter = kind),
                ),
            ],
          ),
          Section(
            selected == null ? 'Agenda bulan ini' : dateLabel(selected!),
            action: selected == null ? null : 'Lihat sebulan',
            onAction: () => setState(() => selected = null),
          ),
          if (visible.isEmpty)
            const Empty(
              Icons.event_available_outlined,
              'Belum ada agenda',
              'Pilih tanggal, bulan, atau jenis agenda lain.',
            ),
          for (var i = 0; i < visible.length; i++) ...[
            if (selected == null &&
                (i == 0 ||
                    visible[i].str('date') != visible[i - 1].str('date')))
              Text(
                dateLabel(visible[i].str('date')),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            agendaCard(
              context,
              s,
              visible[i],
              byBill[visible[i].str('target')],
            ),
          ],
        ]);
      },
    );
  }

  Widget calendarDay(
    BuildContext context,
    int number,
    int last,
    Map<String, List<Record>> dates,
  ) {
    const height = 61.0;
    if (number < 1 || number > last) return const SizedBox(height: height + 2);
    final date = day(DateTime(month.year, month.month, number));
    final active = date == selected;
    final events = dates[date] ?? const <Record>[];
    final row = events.firstOrNull;
    final badge = row == null ? null : agendaBadge(row);
    return Semantics(
      label:
          '${dateLabel(date)}${row == null ? '' : ', ${row.str('title')}, ${badge!.$1}, ${events.length} agenda'}',
      selected: active,
      button: true,
      excludeSemantics: true,
      onTap: () => setState(() => selected = active ? null : date),
      child: Padding(
        padding: const EdgeInsets.all(1),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => selected = active ? null : date),
          child: Ink(
            height: height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: active
                  ? forest
                  : date == today()
                  ? sage
                  : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: 42,
                child: Column(
                  children: [
                    const SizedBox(height: 3),
                    Text(
                      '$number',
                      style: TextStyle(
                        fontSize: 13,
                        color: active ? Colors.white : charcoal,
                      ),
                    ),
                    if (row != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          color: badge!.$2,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Column(
                          children: [
                            Text(
                              row
                                  .str('title')
                                  .trim()
                                  .split(RegExp(r'\s+'))
                                  .first,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              badge.$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 8),
                            ),
                          ],
                        ),
                      ),
                    if (events.length > 1)
                      Text(
                        '+${events.length - 1}',
                        style: TextStyle(
                          fontSize: 9,
                          color: active ? Colors.white : subdued,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

int agendaPriority(Record row) {
  final kind = row.str('kind');
  final due = row.str('date');
  if (kind == 'Tagihan' &&
      row.str('detail') != 'Lunas' &&
      due.compareTo(today()) < 0) {
    return 0;
  }
  if (kind == 'Akhir sewa' && due.compareTo(addDays(today(), 3)) <= 0) return 1;
  if (kind == 'Tagihan' && row.str('detail') != 'Lunas') return 2;
  return kind == 'Survei' ? 3 : 4;
}

(String, Color) agendaBadge(Record row) => switch (row.str('kind')) {
  'Tagihan' when row.str('detail') == 'Lunas' => ('Lunas', softGreen),
  'Tagihan' when row.str('date').compareTo(today()) < 0 => (
    'Telat',
    const Color(0xffffdcd8),
  ),
  'Tagihan' => ('Tagihan', const Color(0xffffe7ae)),
  'Akhir sewa' => ('Sewa', const Color(0xffffe7ae)),
  'Survei' => ('Survei', const Color(0xffdce8ff)),
  'Masuk' => ('Masuk', softGreen),
  'Checkout' => ('Keluar', const Color(0xffeaddff)),
  'Perawatan' => ('Rawat', const Color(0xffeee9e0)),
  _ => ('Pindah', const Color(0xffeee9e0)),
};

Widget agendaCard(
  BuildContext context,
  Session session,
  Record row,
  Record? bill,
) {
  final tile = agendaTile(context, row);
  if (row.str('kind') != 'Tagihan' ||
      bill == null ||
      bill.num('balance') <= 0) {
    return tile;
  }
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      tile,
      Wrap(
        spacing: 4,
        children: [
          TextButton.icon(
            icon: const Icon(Icons.payments_outlined),
            label: const Text('Catat bayar'),
            onPressed: () => paymentForm(context, session, bill),
          ),
          TextButton.icon(
            icon: const Icon(Icons.chat_bubble_outline),
            label: const Text('Ingatkan via WA'),
            onPressed: () =>
                messageForm(context, session, bill, MessageKind.bill),
          ),
        ],
      ),
    ],
  );
}

Widget agendaTile(BuildContext context, Record row) {
  final kind = row.str('kind');
  final id = row.str('target');
  final (icon, page) = switch (kind) {
    'Tagihan' => (Icons.receipt_long_outlined, BillPage(id)),
    'Perawatan' => (Icons.handyman_outlined, MaintenanceDetail(id)),
    'Survei' => (Icons.person_search_outlined, ProspectPage(id)),
    _ => (Icons.event_outlined, RentalPage(id)),
  };
  return Tile(
    icon,
    '$kind · ${row.str('title')}',
    subtitle: [
      row.str('property'),
      row.str('room'),
      row.str('detail'),
    ].where((value) => value.isNotEmpty).join(' · '),
    onTap: () => go(context, page),
  );
}

class ProspectsPage extends StatefulWidget {
  const ProspectsPage({super.key, this.room});
  final String? room;
  @override
  State<ProspectsPage> createState() => _ProspectsPageState();
}

class _ProspectsPageState extends State<ProspectsPage> {
  var showAll = false;
  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Calon penghuni',
    read: (s) => s.store.prospects(room: widget.room),
    render: (context, s, rows) {
      final visible = rows
          .where((r) => showAll || r.str('status') == 'open')
          .toList();
      return PageList([
        FilledButton.icon(
          onPressed: () => prospectForm(context, s, null, widget.room),
          icon: const Icon(Icons.person_add_alt_1),
          label: const Text('Tambah calon penghuni'),
        ),
        Wrap(
          spacing: 6,
          children: [
            ChoiceChip(
              label: const Text('Aktif'),
              selected: !showAll,
              onSelected: (_) => setState(() => showAll = false),
            ),
            ChoiceChip(
              label: const Text('Semua'),
              selected: showAll,
              onSelected: (_) => setState(() => showAll = true),
            ),
          ],
        ),
        if (visible.isEmpty)
          const Empty(
            Icons.person_search_outlined,
            'Belum ada calon penghuni',
            'Catat minat kamar dan tanggal survei di sini.',
          ),
        for (final row in visible)
          Tile(
            Icons.person_outline,
            row.str('name'),
            subtitle: [
              if (row.str('room').isNotEmpty)
                "${row.str('property')} · ${row.str('room')}",
              if (row.str('visit').isNotEmpty)
                "Survei ${dateLabel(row.str('visit'))}",
              if (row.str('desired').isNotEmpty)
                "Target ${dateLabel(row.str('desired'))}",
            ].join(' · '),
            trailing: Status(prospectStatus(row.str('status'))),
            onTap: () => go(context, ProspectPage(row.id)),
          ),
      ]);
    },
  );
}

String prospectStatus(String status) => switch (status) {
  'converted' => 'Sudah menyewa',
  'lost' => 'Ditutup',
  _ => 'Aktif',
};

class ProspectPage extends StatelessWidget {
  const ProspectPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Detail calon penghuni',
    read: (s) async =>
        (await s.store.prospects()).firstWhere((r) => r.id == id),
    render: (context, s, row) => PageList([
      Tile(
        Icons.person_outline,
        row.str('name'),
        subtitle: row.str('phone'),
        trailing: Status(prospectStatus(row.str('status'))),
      ),
      if (row.str('room').isNotEmpty)
        Tile(
          Icons.meeting_room_outlined,
          row.str('room'),
          subtitle: row.str('property'),
          onTap: () => go(context, RoomPage(row.str('room_id'))),
        ),
      if (row.str('desired').isNotEmpty)
        Tile(
          Icons.calendar_today_outlined,
          'Target masuk',
          subtitle: dateLabel(row.str('desired')),
        ),
      if (row.str('visit').isNotEmpty)
        Tile(
          Icons.event_available_outlined,
          'Jadwal survei',
          subtitle: dateLabel(row.str('visit')),
          onTap: () => go(context, AgendaPage(date: row.str('visit'))),
        ),
      if (row.str('notes').isNotEmpty) Surface(child: Text(row.str('notes'))),
      if (row.str('status') == 'open') ...[
        FilledButton.icon(
          icon: const Icon(Icons.key_outlined),
          onPressed: () => rentalForm(context, s, prospect: row),
          label: const Text('Jadikan penyewa'),
        ),
        if (row.str('phone').isNotEmpty)
          messageButton(
            context,
            s,
            row,
            MessageKind.prospect,
            label: 'Hubungi via WA',
          ),
        if (row.str('visit').isNotEmpty)
          messageButton(
            context,
            s,
            row,
            MessageKind.visit,
            label: 'Ingatkan survei via WA',
          ),
      ],
      if (row.str('status') != 'converted')
        OutlinedButton(
          onPressed: () => prospectForm(context, s, row),
          child: const Text('Edit calon penghuni'),
        ),
      if (row.str('status') == 'converted')
        FilledButton(
          onPressed: () => go(context, RentalPage(row.str('rental_id'))),
          child: const Text('Buka penyewaan'),
        ),
    ]),
  );
}

Future<void> prospectForm(
  BuildContext context,
  Session s, [
  Record? row,
  String? room,
]) async {
  final rooms = await s.store.rooms();
  if (!context.mounted) return;
  await edit(
    context,
    s,
    row == null ? 'Tambah calon penghuni' : 'Edit calon penghuni',
    [
      Field('name', 'Nama', initial: row?.str('name') ?? ''),
      Field(
        'phone',
        'Nomor WhatsApp',
        phone: true,
        required: false,
        initial: row?.str('phone') ?? '',
      ),
      Field(
        'room',
        'Kamar diminati',
        kind: FieldKind.choice,
        required: false,
        initial: row?.str('room_id') ?? room ?? '',
        options: {
          '': 'Belum menentukan',
          for (final r in rooms)
            r.id: "${r.str('property')} · ${r.str('name')}",
        },
      ),
      Field(
        'desired',
        'Target tanggal masuk',
        kind: FieldKind.date,
        required: false,
        initial: row?.str('desired') ?? '',
      ),
      Field(
        'visit',
        'Jadwal survei',
        kind: FieldKind.date,
        required: false,
        initial: row?.str('visit') ?? '',
      ),
      Field(
        'notes',
        'Catatan',
        multiline: true,
        required: false,
        initial: row?.str('notes') ?? '',
      ),
      if (row != null)
        Field(
          'status',
          'Status',
          initial: row.str('status'),
          kind: FieldKind.quickChoice,
          options: const {'open': 'Aktif', 'lost': 'Ditutup'},
        ),
    ],
    (v) => s.store.saveProspect(
      id: row?.id,
      name: v['name'],
      phone: v['phone'],
      room: v['room'],
      desired: v['desired'],
      visit: v['visit'],
      notes: v['notes'],
      active: row == null || v['status'] == 'open',
    ),
  );
}
