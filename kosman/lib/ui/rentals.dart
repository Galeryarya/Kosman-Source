import 'package:flutter/material.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../services/whatsapp.dart';
import 'components.dart';
import 'finance.dart';
import 'message.dart';
import 'properties.dart';
import 'session.dart';

const durationChoices = {
  '1': '1 bulan',
  '3': '3 bulan',
  '6': '6 bulan',
  '12': '1 tahun',
  'custom': 'Custom',
};
const payChoices = {
  'unpaid': 'Belum bayar',
  'full': 'Lunas',
  'partial': 'Sebagian',
};
PayChoice payChoice(String value) => PayChoice.values.byName(value);

class RentalsPage extends StatefulWidget {
  const RentalsPage({super.key, this.initial = 'Aktif', this.property});
  final String initial;
  final String? property;
  @override
  State<RentalsPage> createState() => _RentalsPageState();
}

class _RentalsPageState extends State<RentalsPage> {
  late final filter = ValueNotifier(widget.initial);
  final search = ValueNotifier('');
  @override
  void dispose() {
    filter.dispose();
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DataScreen<List<Record>>(
    title: 'Penyewaan',
    read: (s) => s.store.rentals(),
    render: (context, s, rows) => PageList([
      FilledButton.icon(
        onPressed: () => rentalForm(context, s),
        icon: const Icon(Icons.add),
        label: const Text('Buat penyewaan'),
      ),
      TextField(
        decoration: const InputDecoration(
          hintText: 'Cari penghuni atau kamar',
          prefixIcon: Icon(Icons.search),
        ),
        onChanged: (v) => search.value = v.toLowerCase(),
      ),
      ValueListenableBuilder(
        valueListenable: filter,
        builder: (context, value, _) => Wrap(
          spacing: 6,
          children: [
            for (final item in [
              'Aktif',
              'Akan berakhir',
              'Berakhir',
              'Terjadwal',
              'Semua',
            ])
              ChoiceChip(
                label: Text(item),
                selected: item == value,
                showCheckmark: false,
                onSelected: (_) => filter.value = item,
              ),
          ],
        ),
      ),
      ListenableBuilder(
        listenable: Listenable.merge([filter, search]),
        builder: (context, _) {
          final visible = rows.where((r) {
            if (widget.property != null &&
                r.str('property_id') != widget.property) {
              return false;
            }
            if (!'${r.str('tenant')} ${r.str('property')} ${r.str('room')}'
                .toLowerCase()
                .contains(search.value)) {
              return false;
            }
            final open =
                r.num('closed') == 0 &&
                r.num('property_archived') == 0 &&
                r.num('room_archived') == 0;
            final started = r.str('start').compareTo(today()) <= 0;
            final left = daysRemaining(r.str('end'));
            return switch (filter.value) {
              'Aktif' => open && started,
              'Akan berakhir' => open && started && left >= 0 && left <= 7,
              'Berakhir' => open && left < 0,
              'Terjadwal' => open && !started,
              _ => true,
            };
          }).toList();
          if (visible.isEmpty) {
            return const Empty(
              Icons.event_note_outlined,
              'Belum ada penyewaan',
              'Kontrak yang sesuai filter akan muncul di sini.',
            );
          }
          return Column(
            children: [
              for (final row in visible)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: rentalTile(context, row),
                ),
            ],
          );
        },
      ),
    ]),
  );
}

String rentalStatus(Record row) {
  if (row.num('closed') == 1) return 'Ditutup';
  if (row.str('start').compareTo(today()) > 0) return 'Terjadwal';
  return remainingLabel(row.str('end'));
}

Color rentColor(Record row) {
  if (row.num('closed') == 1 || row.str('start').compareTo(today()) > 0) {
    return subdued;
  }
  final left = daysRemaining(row.str('end'));
  return left <= 0
      ? danger
      : left <= 7
      ? warning
      : forest;
}

Widget rentalTile(BuildContext context, Record row) => Tile(
  Icons.event_note_outlined,
  row.str('tenant'),
  subtitle:
      "${row.str('property')} · ${row.str('room')}\nAkhir sewa ${dateLabel(row.str('end'))}",
  trailing: Status(rentalStatus(row), color: rentColor(row)),
  onTap: () => go(context, RentalPage(row.id)),
);

Future<void> rentalForm(
  BuildContext context,
  Session s, {
  String? tenant,
  String? room,
  Record? prospect,
}) async {
  final tenants = await s.store.availableTenants();
  final rooms = await s.store.availableRooms();
  final method = await s.store.setting('last_method', 'Tunai');
  if (!context.mounted) return;
  if (rooms.isEmpty || (room != null && !rooms.any((r) => r.id == room))) {
    toast(
      context,
      'Tidak ada kamar yang tersedia. Tambahkan kamar atau selesaikan sewa sebelumnya.',
    );
    return;
  }
  if (tenant != null && !tenants.any((t) => t.id == tenant)) {
    toast(context, 'Penghuni masih mempunyai penyewaan terbuka.');
    return;
  }
  final preferred = prospect?.str('room_id') ?? '';
  final selected =
      room ??
      (rooms.any((r) => r.id == preferred)
          ? preferred
          : (rooms.length == 1 ? rooms.first.id : ''));
  final selectedRoom = rooms.where((r) => r.id == selected).firstOrNull;
  final defaultUnit = selectedRoom == null
      ? LeaseUnit.monthly
      : LeaseUnit.values.firstWhere(
          (unit) => roomRate(selectedRoom, unit) > 0,
          orElse: () => LeaseUnit.custom,
        );
  final rate = selectedRoom == null ? 0 : roomRate(selectedRoom, defaultUnit);
  final desired = prospect?.str('desired') ?? '';
  final start = validDay(desired) ? desired : today();
  bool monthly(Map<String, String> v) => v['unit'] == 'monthly';
  bool shortStay(Map<String, String> v) =>
      ['daily', 'weekly'].contains(v['unit']);
  bool newTenant(Map<String, String> v) => v['tenant'] == 'new';
  bool hasPayment(Map<String, String> v) => v['payment'] != 'unpaid';
  bool hasDate(Map<String, String> v) =>
      hasPayment(v) ||
      (int.tryParse((v['deposit'] ?? '').replaceAll('.', '')) ?? 0) > 0;
  await edit(
    context,
    s,
    'Daftarkan penyewaan',
    [
      Field(
        'tenant',
        'Penghuni',
        kind: FieldKind.choice,
        initial: tenant ?? 'new',
        options: {
          'new': 'Daftarkan penghuni baru',
          for (final r in tenants) r.id: r.str('name'),
        },
      ),
      Field(
        'name',
        'Nama lengkap',
        initial: prospect?.str('name') ?? '',
        visible: newTenant,
      ),
      Field(
        'phone',
        'Nomor WhatsApp',
        phone: true,
        initial: prospect?.str('phone') ?? '',
        required: false,
        visible: newTenant,
      ),
      Field('identity', 'Nomor identitas', required: false, visible: newTenant),
      Field('emergency', 'Kontak darurat', required: false, visible: newTenant),
      Field(
        'notes',
        'Catatan penghuni',
        initial: prospect?.str('notes') ?? '',
        required: false,
        multiline: true,
        visible: newTenant,
      ),
      Field(
        'file',
        'Lampirkan identitas',
        kind: FieldKind.file,
        required: false,
        visible: newTenant,
      ),
      Field(
        'room',
        'Kamar tersedia',
        kind: FieldKind.choice,
        initial: selected,
        options: {
          for (final r in rooms)
            r.id:
                "${r.str('property')} · ${r.str('name')} (${roomRatesLabel(r)})",
        },
      ),
      Field('start', 'Tanggal masuk', kind: FieldKind.date, initial: start),
      Field(
        'unit',
        'Jenis sewa',
        kind: FieldKind.quickChoice,
        initial: defaultUnit.name,
        options: {for (final item in LeaseUnit.values) item.name: item.label},
      ),
      Field(
        'duration',
        'Durasi sewa',
        kind: FieldKind.quickChoice,
        initial: '1',
        options: durationChoices,
        visible: monthly,
      ),
      Field(
        'count',
        'Jumlah hari atau minggu',
        kind: FieldKind.integer,
        initial: '1',
        required: false,
        visible: shortStay,
        help: 'Isi jumlah sesuai jenis sewa, atau pilih tanggal akhir.',
      ),
      Field(
        'end',
        'Hari terakhir sewa',
        kind: FieldKind.date,
        initial: leaseEnd(start, defaultUnit, 1),
      ),
      Field(
        'rate',
        'Tarif sewa',
        kind: FieldKind.money,
        initial: rate > 0 ? rate.toString() : '',
        help:
            'Per hari, minggu, atau bulan sesuai jenis sewa. Untuk Custom, isi total harga.',
      ),
      Field(
        'first_end',
        'Akhir tagihan pertama',
        kind: FieldKind.date,
        required: false,
        visible: shortStay,
        help:
            'Kosongkan untuk menagih seluruh masa sewa. Pilih tanggal lebih awal jika pembayaran per tahap.',
      ),
      Field(
        'first',
        'Nominal tagihan pertama',
        kind: FieldKind.money,
        initial: rate > 0 ? rate.toString() : '',
        help:
            'Harian dan mingguan mengikuti durasi. Tagihan bulanan memakai tarif satu bulan.',
      ),
      Field(
        'due',
        'Jatuh tempo tagihan pertama',
        kind: FieldKind.date,
        initial: start,
      ),
      const Field(
        'deposit',
        'Deposit diterima',
        kind: FieldKind.money,
        required: false,
        initial: '0',
        help: 'Titipan, terpisah dari pendapatan sewa.',
      ),
      const Field(
        'payment',
        'Pembayaran awal',
        kind: FieldKind.quickChoice,
        initial: 'unpaid',
        options: payChoices,
      ),
      Field(
        'partial',
        'Nominal diterima',
        kind: FieldKind.money,
        visible: (v) => v['payment'] == 'partial',
      ),
      Field(
        'paidDate',
        'Tanggal penerimaan',
        kind: FieldKind.date,
        initial: today(),
        visible: hasDate,
      ),
      Field(
        'method',
        'Metode pembayaran',
        kind: FieldKind.choice,
        initial: paymentMethods.containsKey(method) ? method : 'Tunai',
        options: paymentMethods,
        visible: hasPayment,
      ),
    ],
    (v) async {
      final unit = leaseUnit(v['unit']);
      final end = v['end'];
      final firstEnd = shortStay(v.values) && v['first_end'].isNotEmpty
          ? v['first_end']
          : end;
      if (unit == LeaseUnit.weekly) {
        leasePrice(unit, v.amount('rate'), v['start'], end);
        leasePrice(unit, v.amount('rate'), v['start'], firstEnd);
      }
      await s.store.registerLease(
        tenant: v['tenant'] == 'new' ? null : v['tenant'],
        name: v['name'],
        phone: v['phone'],
        identity: v['identity'],
        emergency: v['emergency'],
        notes: v['notes'],
        file: v['tenant'] == 'new' ? v.file : null,
        room: v['room'],
        start: v['start'],
        end: v['end'],
        unit: unit,
        firstPeriod: unit == LeaseUnit.monthly
            ? null
            : '${v['start']}/$firstEnd',
        prospect: prospect?.id,
        rate: v.amount('rate'),
        firstAmount: v.amount('first'),
        due: v['due'],
        deposit: v.amount('deposit'),
        payment: payChoice(v['payment']),
        partialAmount: v.amount('partial'),
        paymentDate: v['paidDate'],
        method: v['method'],
      );
    },
    onFieldChanged: (key, c) {
      final unit = leaseUnit(c['unit']!.text);
      if (key == 'room' || key == 'unit') {
        final room = rooms.where((x) => x.id == c['room']!.text).firstOrNull;
        final amount = room == null ? 0 : roomRate(room, unit);
        c['rate']!.text = amount > 0 ? nominalText(amount) : '';
      }
      if (key == 'start') c['due']!.text = c['start']!.text;
      if (key == 'start' || key == 'unit') c['first_end']!.clear();
      if (['start', 'unit', 'duration', 'count'].contains(key)) {
        final count = switch (unit) {
          LeaseUnit.monthly => int.tryParse(c['duration']!.text),
          LeaseUnit.daily || LeaseUnit.weekly => int.tryParse(c['count']!.text),
          LeaseUnit.custom => null,
        };
        if (count != null && count > 0 && count <= 3660) {
          c['end']!.text = leaseEnd(c['start']!.text, unit, count);
        }
      }
      if (key == 'end') {
        c['duration']!.text = 'custom';
        c['count']!.clear();
      }
      if (key != 'first' &&
          [
            'room',
            'unit',
            'rate',
            'start',
            'duration',
            'count',
            'end',
            'first_end',
          ].contains(key)) {
        final amount = int.tryParse(c['rate']!.text.replaceAll('.', '')) ?? 0;
        try {
          final total = leasePrice(
            unit,
            amount,
            c['start']!.text,
            (unit == LeaseUnit.daily || unit == LeaseUnit.weekly) &&
                    c['first_end']!.text.isNotEmpty
                ? c['first_end']!.text
                : c['end']!.text,
          );
          c['first']!.text = total > 0 ? nominalText(total) : '';
        } on KosmanError {
          c['first']!.clear();
        }
      }
    },
    button: 'Simpan penyewaan',
  );
}

class RentalSummary extends StatelessWidget {
  const RentalSummary(this.row, this.bills, this.deposits, {super.key});
  final Record row;
  final List<Record> bills;
  final List<Record> deposits;
  @override
  Widget build(BuildContext context) {
    final debt = bills.fold(0, (sum, r) => sum + r.num('balance'));
    final deposit = deposits.fold(0, (sum, r) => sum + r.num('balance'));
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${row.str('property')} · ${row.str('room')}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Status(rentalStatus(row), color: rentColor(row)),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Masuk ${dateLabel(row.str('start'))}',
            style: const TextStyle(color: subdued, fontSize: 12),
          ),
          Text(
            'Akhir sewa ${dateLabel(row.str('end'))}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const Divider(height: 22),
          metricLine(
            'Tarif per ${leaseUnit(row.str('cadence')).suffix}',
            row.num('rate'),
          ),
          if (row.num('closed') == 0 && row.str('checkout_plan').isNotEmpty)
            Text('Checkout terjadwal ${dateLabel(row.str('checkout_plan'))}'),
          metricLine('Sisa tagihan', debt),
          metricLine('Titipan deposit', deposit),
        ],
      ),
    );
  }
}

class RentalPage extends StatelessWidget {
  const RentalPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Detail penyewaan',
    read: (s) async => (
      (await s.store.rentals()).firstWhere((r) => r.id == id),
      await s.store.rentalHistory(id),
      await s.store.linkedBills(id),
      await s.store.depositBalances(id),
    ),
    render: (context, s, data) {
      final (row, history, bills, deposits) = data;
      return PageList([
        Tile(
          Icons.person_outline,
          row.str('tenant'),
          subtitle: row.str('phone'),
          onTap: () => go(context, TenantPage(row.str('tenant_id'))),
        ),
        RentalSummary(row, bills, deposits),
        if (row.num('closed') == 0) ...[
          FilledButton.icon(
            onPressed: () => messageForm(context, s, row, MessageKind.lease),
            icon: const Icon(Icons.chat_bubble_outline),
            label: const Text('Pengingat masa sewa'),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final change in RentalChange.values)
                OutlinedButton(
                  onPressed: () => changeForm(context, s, row, change),
                  child: Text(changeLabel(change)),
                ),
              OutlinedButton(
                onPressed: () => edit(
                  context,
                  s,
                  'Jadwalkan checkout',
                  [
                    Field(
                      'plan',
                      'Tanggal checkout terencana',
                      kind: FieldKind.date,
                      initial: row.str('checkout_plan'),
                      required: false,
                      help: 'Kosongkan untuk menghapus jadwal checkout.',
                    ),
                  ],
                  (v) => s.store.planCheckout(row.id, v['plan']),
                ),
                child: const Text('Jadwalkan checkout'),
              ),
              if (history.any((e) => e.str('action') == 'Sewa diperpanjang'))
                messageButton(
                  context,
                  s,
                  row,
                  MessageKind.renewal,
                  label: 'Konfirmasi perpanjangan',
                ),
            ],
          ),
        ],
        Tile(
          Icons.meeting_room_outlined,
          'Buka detail kamar',
          subtitle: row.str('room'),
          onTap: () => go(context, RoomPage(row.str('room_id'))),
        ),
        Section(
          'Tagihan sewa',
          action: row.num('closed') == 0 ? 'Buat tagihan' : null,
          onAction: () => billForm(context, s, rental: id),
        ),
        if (bills.isEmpty) const Text('Belum ada tagihan.'),
        for (final bill in bills) billTile(context, bill),
        const Section('Riwayat perubahan'),
        if (history.isEmpty) const Text('Belum ada perubahan.'),
        for (final event in history)
          Tile(
            Icons.history,
            event.str('action'),
            subtitle: [
              dateLabel(event.str('date')),
              event.str('detail'),
            ].where((s) => s.isNotEmpty).join(' · '),
          ),
      ]);
    },
  );
}

String changeLabel(RentalChange change) => switch (change) {
  RentalChange.extend => 'Perpanjang sewa',
  RentalChange.move => 'Pindah kamar',
  RentalChange.checkout => 'Checkout',
};

Future<void> changeForm(
  BuildContext context,
  Session s,
  Record row,
  RentalChange change,
) async {
  final rooms = change == RentalChange.move
      ? await s.store.availableRooms()
      : <Record>[];
  final bills = change == RentalChange.checkout
      ? await s.store.linkedBills(row.id)
      : <Record>[];
  final deposits = change == RentalChange.checkout
      ? await s.store.depositBalances(row.id)
      : <Record>[];
  if (!context.mounted) return;
  final debt = bills.fold(0, (sum, r) => sum + r.num('balance'));
  final deposit = deposits.fold(0, (sum, r) => sum + r.num('balance'));
  if (change == RentalChange.move && rooms.isEmpty) {
    toast(context, 'Tidak ada kamar tujuan yang tersedia.');
    return;
  }
  final extend = change == RentalChange.extend;
  final unit = leaseUnit(row.str('cadence'));
  final additionalStart = nextDay(row.str('end'));
  final checkout = change == RentalChange.checkout;
  if (checkout &&
      !await confirm(
        context,
        'Tinjau checkout',
        'Sisa tagihan: ${rupiah(debt)}\nDeposit: ${rupiah(deposit)}\nKamar akan tersedia setelah checkout. Tagihan yang belum lunas tetap tercatat sebagai piutang.',
        'Lanjutkan',
      )) {
    return;
  }
  if (!context.mounted) return;
  await edit(
    context,
    s,
    changeLabel(change),
    [
      if (extend && unit == LeaseUnit.monthly)
        const Field(
          'duration',
          'Durasi tambahan',
          kind: FieldKind.quickChoice,
          initial: '1',
          options: durationChoices,
        ),
      Field(
        'date',
        extend
            ? 'Tanggal akhir baru'
            : checkout
            ? 'Tanggal checkout'
            : 'Tanggal pindah',
        kind: FieldKind.date,
        initial: extend ? leaseEnd(additionalStart, unit, 1) : today(),
        help: extend
            ? 'Tarif sebelumnya ${rupiah(row.num('rate'))}/${unit.suffix}.'
            : null,
      ),
      if (change == RentalChange.move)
        Field(
          'room',
          'Kamar tujuan',
          kind: FieldKind.choice,
          options: {
            for (final r in rooms)
              r.id: "${r.str('property')} · ${r.str('name')}",
          },
        ),
      if (checkout && debt > 0)
        Field(
          'debt',
          'Sisa tagihan ${rupiah(debt)}',
          kind: FieldKind.quickChoice,
          initial: 'no',
          options: const {
            'no': 'Batalkan jika belum lunas',
            'yes': 'Biarkan piutang tercatat',
          },
        ),
      if (checkout && deposit > 0)
        Field(
          'deposit',
          'Deposit ${rupiah(deposit)}',
          kind: FieldKind.quickChoice,
          initial: 'keep',
          options: const {
            'keep': 'Simpan titipan',
            'return': 'Kembalikan seluruhnya',
          },
          help:
              'Pilih pengembalian jika uang benar-benar telah diberikan kembali.',
        ),
      const Field('note', 'Catatan', required: false, multiline: true),
    ],
    (v) => checkout
        ? s.store.checkout(
            rental: row.id,
            date: v['date'],
            allowDebt: debt == 0 || v['debt'] == 'yes',
            returnDeposit: v['deposit'] == 'return',
            note: v['note'],
          )
        : s.store.changeRental(
            row.id,
            change,
            v['date'],
            room: v['room'],
            note: v['note'],
          ),
    onFieldChanged: extend && unit == LeaseUnit.monthly
        ? (key, c) {
            if (key == 'duration') {
              final months = int.tryParse(c['duration']!.text);
              if (months != null) {
                c['date']!.text = endAfterMonths(
                  nextDay(row.str('end')),
                  months,
                );
              }
            }
            if (key == 'date') c['duration']!.text = 'custom';
          }
        : null,
    button: checkout ? 'Konfirmasi checkout' : 'Simpan perubahan',
  );
}

class AvailableRoomsPage extends StatelessWidget {
  const AvailableRoomsPage({super.key, this.property});
  final String? property;
  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Kamar tersedia',
    read: (s) => s.store.availableRooms(property: property),
    render: (context, s, rows) => PageList([
      if (rows.isEmpty)
        const Empty(
          Icons.meeting_room_outlined,
          'Tidak ada kamar tersedia',
          'Periksa properti atau penyewaan yang masih terbuka.',
        ),
      for (final row in rows)
        Tile(
          Icons.meeting_room_outlined,
          row.str('name'),
          subtitle: "${row.str('property')} · ${roomRatesLabel(row)}",
          trailing: const Status('Tersedia'),
          onTap: () => go(context, RoomPage(row.id)),
        ),
    ]),
  );
}
