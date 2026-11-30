import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../services/whatsapp.dart';
import 'message.dart';
import 'rentals.dart';
import '../services/files.dart';
import '../services/reports.dart';
import 'assistant_bubble.dart';
import 'components.dart';
import 'dashboard.dart' show selectProperty;
import 'properties.dart';
import 'session.dart';

class FinancePage extends StatefulWidget {
  const FinancePage({super.key});
  @override
  State<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends State<FinancePage> {
  String period = monthNow();
  List<String> get months {
    final selected = DateTime.parse('$period-01');
    return [
      for (var i = 3; i >= 0; i--)
        day(DateTime(selected.year, selected.month - i, 1)).substring(0, 7),
    ];
  }

  Future<void> choosePeriod() async {
    final chosen = await showDatePicker(
      context: context,
      initialDate: DateTime.parse('$period-01'),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      helpText: 'Pilih tanggal dalam bulan laporan',
    );
    if (mounted && chosen != null) {
      setState(() => period = day(chosen).substring(0, 7));
    }
  }

  @override
  Widget build(BuildContext context) => DataScreen(
    read: (s) async => (
      await s.store.summary(property: s.property, month: period),
      await s.store.summary(property: s.property),
      await s.store.bills(property: s.property),
      await s.store.properties(includeArchived: true),
      await recentTransactions(s),
      await Future.wait(
        months.map(
          (month) => s.store.summary(property: s.property, month: month),
        ),
      ),
    ),
    render: (context, s, data) {
      final (monthly, total, bills, properties, transactions, chart) = data;
      final balance = bills.fold<int>(0, (sum, r) => sum + r.num('balance'));
      final selected = properties.where((r) => r.id == s.property).firstOrNull;
      final month = dateLabel('$period-01').substring(2);
      return PageList([
        Tile(
          Icons.apartment_outlined,
          selected?.str('name') ?? 'Semua properti',
          subtitle: 'Cakupan laporan keuangan',
          trailing: const Icon(Icons.unfold_more_rounded, color: forest),
          onTap: () => selectProperty(context, s),
        ),
        OutlinedButton.icon(
          onPressed: choosePeriod,
          icon: const Icon(Icons.calendar_month_outlined, size: 19),
          label: Text('Periode $month'),
        ),
        BalanceCard(
          label: 'Saldo kas keseluruhan',
          amount: total.netCash,
          caption: 'Kas aktual dari seluruh transaksi tercatat.',
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _FinancialMetric(
                'Pemasukan periode',
                monthly.income,
                Icons.south_west_rounded,
                forest,
                softGreen,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _FinancialMetric(
                'Pengeluaran periode',
                monthly.spent,
                Icons.north_east_rounded,
                warning,
                lightWarning,
              ),
            ),
          ],
        ),
        Surface(
          onTap: () => go(context, const BillsPage(initial: 'Belum lunas')),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Piutang / tagihan belum lunas',
                      style: TextStyle(
                        color: subdued,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: forest),
                ],
              ),
              const SizedBox(height: 5),
              Money(balance, size: 22, color: warning),
              Text(
                '${bills.where((r) => r.num('balance') > 0).length} tagihan terbuka',
                style: const TextStyle(color: subdued, fontSize: 12),
              ),
            ],
          ),
        ),
        Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Titipan deposit penghuni',
                style: TextStyle(
                  color: subdued,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 5),
              Money(total.deposits - total.refunds, size: 22),
              const Text(
                'Dana yang dapat dikembalikan',
                style: TextStyle(color: subdued, fontSize: 12),
              ),
            ],
          ),
        ),
        const Section('Kelola keuangan'),
        Surface(
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: FeatureButton(
                  Icons.receipt_long_outlined,
                  'Tagihan',
                  onTap: () => go(context, const BillsPage()),
                ),
              ),
              Expanded(
                child: FeatureButton(
                  Icons.payments_outlined,
                  'Pembayaran',
                  onTap: () => go(context, const PaymentsPage()),
                ),
              ),
              Expanded(
                child: FeatureButton(
                  Icons.swap_vert_rounded,
                  'Transaksi kas',
                  onTap: () => go(context, const CashPage()),
                ),
              ),
              Expanded(
                child: FeatureButton(
                  Icons.bar_chart_rounded,
                  'Laporan',
                  onTap: () =>
                      go(context, const ReportsPage(initial: 'finance')),
                ),
              ),
            ],
          ),
        ),
        CashTrend(months: months, summaries: chart),
        Section(
          'Transaksi terakhir',
          action: 'Laporan',
          onAction: () => go(context, const ReportsPage(initial: 'finance')),
        ),
        RecentTransactions(transactions),
      ]);
    },
  );
}

class CashTrend extends StatelessWidget {
  const CashTrend({super.key, required this.months, required this.summaries});
  final List<String> months;
  final List<CashSummary> summaries;

  @override
  Widget build(BuildContext context) {
    final high = summaries.fold<int>(0, (max, value) {
      final local = value.income.abs() > value.spent
          ? value.income.abs()
          : value.spent;
      return local > max ? local : max;
    });
    final hasNegative = summaries.any((v) => v.income < 0);
    final maxBar = hasNegative ? 48.0 : 88.0;
    Widget bar(int amount, Color color) => Tooltip(
      message: rupiah(amount),
      child: Container(
        width: 15,
        height: high == 0 || amount == 0
            ? 2
            : (amount.abs() / high * maxBar).clamp(2, maxBar),
        decoration: BoxDecoration(
          color: amount == 0 ? line : color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Arus pemasukan & pengeluaran',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 7),
          const Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              _ChartLegend(forest, 'Pemasukan bersih'),
              _ChartLegend(warning, 'Pengeluaran'),
            ],
          ),
          const SizedBox(height: 16),
          if (high == 0)
            const Text(
              'Belum ada transaksi dalam empat bulan ini.',
              style: TextStyle(color: subdued, fontSize: 12),
            ),
          Row(
            children: [
              for (var i = 0; i < months.length; i++)
                Expanded(
                  child: Column(
                    children: [
                      SizedBox(
                        height: maxBar,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (summaries[i].income < 0)
                              const SizedBox(width: 15)
                            else
                              bar(summaries[i].income, forest),
                            const SizedBox(width: 4),
                            bar(summaries[i].spent, warning),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      if (hasNegative)
                        SizedBox(
                          height: maxBar,
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: summaries[i].income < 0
                                ? Transform.translate(
                                    offset: const Offset(-9.5, 0),
                                    child: bar(summaries[i].income, forest),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ),
                      const SizedBox(height: 7),
                      Text(
                        dateLabel('${months[i]}-01').split(' ')[1],
                        style: const TextStyle(color: subdued, fontSize: 12),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChartLegend extends StatelessWidget {
  const _ChartLegend(this.color, this.label);
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(color: subdued, fontSize: 11)),
    ],
  );
}

class _FinancialMetric extends StatelessWidget {
  const _FinancialMetric(
    this.title,
    this.amount,
    this.icon,
    this.color,
    this.background,
  );
  final String title;
  final int amount;
  final IconData icon;
  final Color color, background;
  @override
  Widget build(BuildContext context) => Surface(
    padding: const EdgeInsets.all(13),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 19),
        ),
        const SizedBox(height: 9),
        Text(title, style: const TextStyle(color: subdued, fontSize: 12)),
        const SizedBox(height: 4),
        Money(amount, size: 17, color: color),
      ],
    ),
  );
}

Widget metricLine(String label, int amount) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: const TextStyle(color: subdued, fontSize: 13),
        ),
      ),
      const SizedBox(width: 8),
      Money(amount, size: 14),
    ],
  ),
);

String billStatus(Record row) => row.num('balance') == 0
    ? 'Lunas'
    : row.str('due').compareTo(today()) < 0
    ? 'Menunggak'
    : row.num('balance') < row.num('amount')
    ? 'Sebagian'
    : 'Belum lunas';

Widget billTile(BuildContext context, Record record) {
  final status = billStatus(record);
  return Tile(
    Icons.receipt_long_outlined,
    record.str('tenant'),
    subtitle:
        "${record.str('property')} · ${record.str('room')}\nPeriode ${billPeriodLabel(record.str('period'))} · Tempo ${dateLabel(record.str('due'))}",
    trailing: Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Status(
          status,
          color: status == 'Menunggak'
              ? danger
              : status == 'Lunas'
              ? forest
              : warning,
        ),
        const SizedBox(height: 4),
        Money(record.num('balance'), size: 12),
      ],
    ),
    onTap: () => go(context, BillPage(record.id)),
  );
}

class BillsPage extends StatefulWidget {
  const BillsPage({super.key, this.initial = 'Semua'});
  final String initial;
  @override
  State<BillsPage> createState() => _BillsPageState();
}

class _BillsPageState extends State<BillsPage> {
  late final filter = ValueNotifier(widget.initial);
  @override
  void dispose() {
    filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Tagihan',
    read: (s) => s.store.bills(property: s.property),
    render: (context, s, rows) => ValueListenableBuilder(
      valueListenable: filter,
      builder: (context, value, _) {
        final visible = rows.where(
          (r) => switch (value) {
            'Lunas' => r.num('balance') == 0,
            'Belum lunas' => r.num('balance') > 0,
            'Menunggak' => billStatus(r) == 'Menunggak',
            'Sebagian' =>
              r.num('balance') > 0 && r.num('balance') < r.num('amount'),
            'Hari ini' => r.num('balance') > 0 && r.str('due') == today(),
            _ => true,
          },
        );
        return PageList([
          FilledButton.icon(
            onPressed: () => billForm(context, s),
            icon: const Icon(Icons.add),
            label: const Text('Buat tagihan'),
          ),
          OutlinedButton.icon(
            onPressed: () => go(context, const BatchBillsPage()),
            icon: const Icon(Icons.playlist_add),
            label: const Text('Buat tagihan bulanan massal'),
          ),
          Wrap(
            spacing: 6,
            children: [
              for (final item in [
                'Semua',
                'Belum lunas',
                'Sebagian',
                'Hari ini',
                'Menunggak',
                'Lunas',
              ])
                ChoiceChip(
                  label: Text(item),
                  selected: value == item,
                  onSelected: (_) => filter.value = item,
                ),
            ],
          ),
          if (visible.isEmpty)
            const Empty(
              Icons.receipt_long_outlined,
              'Belum ada tagihan',
              'Tagihan yang sesuai dengan pilihan akan tampil di sini.',
            ),
          for (final row in visible) billTile(context, row),
        ]);
      },
    ),
  );
}

Future<void> billForm(BuildContext context, Session s, {String? rental}) async {
  final rows = (await s.store.rentals())
      .where(
        (r) => rental != null
            ? r.id == rental
            : s.property == null || r.str('property_id') == s.property,
      )
      .toList();
  if (!context.mounted) return;
  if (rows.isEmpty) {
    toast(context, 'Buat penyewaan terlebih dahulu.');
    return;
  }
  final selected = rental ?? (rows.length == 1 ? rows.first.id : '');
  Record? lookup(String? id) => rows.where((r) => r.id == id).firstOrNull;
  final lease = lookup(selected);
  final billRows = {
    for (final row in rows) row.id: await s.store.linkedBills(row.id),
  };
  if (!context.mounted) return;
  LeaseUnit unitOf(Record? row) => leaseUnit(row?.str('cadence') ?? '');
  bool monthly(Map<String, String> v) =>
      unitOf(lookup(v['rental'])) == LeaseUnit.monthly;
  String monthFor(Record? row) {
    if (row == null) return monthNow();
    final first = row.str('start').substring(0, 7);
    final last = row.str('end').substring(0, 7);
    final now = monthNow();
    if (now.compareTo(first) < 0) return first;
    return now.compareTo(last) > 0 ? last : now;
  }

  (String, String) suggestDates(Record? row) {
    if (row == null) return (today(), today());
    final contractEnd = row.str('end');
    var start = row.str('start');
    final covered =
        (billRows[row.id] ?? <Record>[])
            .map((bill) => billPeriodBounds(bill.str('period')))
            .toList()
          ..sort((a, b) => a.$1.compareTo(b.$1));
    for (final bounds in covered) {
      if (bounds.$1.compareTo(start) > 0) break;
      if (bounds.$2.compareTo(start) >= 0) start = nextDay(bounds.$2);
    }
    if (start.compareTo(contractEnd) > 0) start = contractEnd;
    var end = unitOf(row) == LeaseUnit.custom
        ? contractEnd
        : leaseEnd(start, unitOf(row), 1);
    if (end.compareTo(contractEnd) > 0) end = contractEnd;
    return (start, end);
  }

  final (from, to) = suggestDates(lease);
  int automaticAmount(Record row, String from, String to) =>
      leasePrice(unitOf(row), row.num('rate'), from, to);
  String suggestedAmount(Record? row, String from, String to) {
    if (row == null) return '';
    try {
      return nominalText(automaticAmount(row, from, to));
    } on KosmanError {
      return '';
    }
  }

  await edit(
    context,
    s,
    'Buat tagihan',
    [
      Field(
        'rental',
        'Penyewaan',
        kind: FieldKind.choice,
        initial: selected,
        options: {
          for (final r in rows)
            r.id:
                "${r.str('tenant')} · ${r.str('room')} · ${dateLabel(r.str('start'))}",
        },
      ),
      Field(
        'period',
        'Bulan tagihan',
        kind: FieldKind.month,
        initial: monthFor(lease),
        visible: monthly,
      ),
      Field(
        'from',
        'Awal periode tagihan',
        kind: FieldKind.date,
        initial: from,
        visible: (v) => !monthly(v),
      ),
      Field(
        'to',
        'Akhir periode tagihan',
        kind: FieldKind.date,
        initial: to,
        visible: (v) => !monthly(v),
      ),
      Field(
        'due',
        'Tanggal jatuh tempo',
        kind: FieldKind.date,
        initial: today(),
      ),
      Field(
        'amount',
        'Nominal tagihan',
        initial: suggestedAmount(lease, from, to),
        kind: FieldKind.money,
        required: false,
        help: 'Kosongkan untuk menghitung dari tarif sewa.',
      ),
      const Field('notes', 'Keterangan', required: false),
    ],
    (v) async {
      final row = lookup(v['rental'])!;
      final unit = unitOf(row);
      final start = v['from'];
      final end = v['to'];
      final amount = v['amount'].isEmpty
          ? automaticAmount(row, start, end)
          : v.amount('amount');
      await s.store.createBill(
        rental: row.id,
        period: unit == LeaseUnit.monthly ? v['period'] : '$start/$end',
        due: v['due'],
        amount: amount,
        description: v['notes'],
      );
    },
    onFieldChanged: (key, c) {
      final row = lookup(c['rental']!.text);
      if (row == null) return;
      if (key == 'rental') {
        final (from, to) = suggestDates(row);
        c['from']!.text = from;
        c['to']!.text = to;
        c['period']!.text = monthFor(row);
      }
      if (key == 'period' || key == 'rental' || key == 'from') {
        final monthStart = '${c['period']!.text}-01';
        c['due']!.text = unitOf(row) != LeaseUnit.monthly
            ? c['from']!.text
            : monthStart.compareTo(row.str('start')) < 0
            ? row.str('start')
            : monthStart;
      }
      if (['from', 'to', 'rental'].contains(key)) {
        c['amount']!.text = suggestedAmount(
          row,
          c['from']!.text,
          c['to']!.text,
        );
      }
    },
  );
}

class BillPage extends StatelessWidget {
  const BillPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Detail tagihan',
    read: (s) async => (
      (await s.store.bills()).firstWhere((r) => r.id == id),
      await s.store.payments(bill: id),
    ),
    render: (context, s, data) {
      final (row, payments) = data;
      final balance = row.num('balance');
      return PageList([
        Tile(
          Icons.receipt_long_outlined,
          row.str('tenant'),
          subtitle: "${row.str('property')} · ${row.str('room')}",
          trailing: Status(billStatus(row)),
        ),
        Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Periode ${billPeriodLabel(row.str('period'))} · Jatuh tempo ${dateLabel(row.str('due'))}",
              ),
              if (row.str('description').isNotEmpty)
                Text(row.str('description')),
              const Divider(height: 22),
              metricLine('Total tagihan', row.num('amount')),
              metricLine('Sudah dibayar', row.num('amount') - balance),
              metricLine('Sisa tagihan', balance),
            ],
          ),
        ),
        if (balance > 0) ...[
          FilledButton.icon(
            onPressed: () => paymentForm(context, s, row, initial: 'full'),
            icon: const Icon(Icons.check_circle_outline),
            label: Text('Bayar lunas · ${rupiah(balance)}'),
          ),
          OutlinedButton(
            onPressed: () => paymentForm(context, s, row, initial: 'partial'),
            child: const Text('Bayar sebagian'),
          ),
          messageButton(
            context,
            s,
            row,
            MessageKind.bill,
            label: 'Kirim pengingat tagihan',
          ),
        ],
        Tile(
          Icons.person_outline,
          'Detail penghuni',
          onTap: () => go(context, TenantPage(row.str('tenant_id'))),
        ),
        Tile(
          Icons.event_note_outlined,
          'Detail penyewaan',
          onTap: () => go(context, RentalPage(row.str('rental_id'))),
        ),
        const Section('Riwayat pembayaran'),
        if (payments.isEmpty)
          const Empty(
            Icons.payments_outlined,
            'Belum ada pembayaran',
            'Pembayaran sebagian maupun penuh akan tampil di sini.',
          ),
        for (final payment in payments) paymentTile(context, payment),
      ]);
    },
  );
}

Future<void> paymentForm(
  BuildContext context,
  Session s,
  Record bill, {
  String initial = 'full',
}) async {
  final method = await s.store.setting('last_method', 'Tunai');
  if (!context.mounted) return;
  bool paid(Map<String, String> v) => v['choice'] != 'unpaid';
  await edit(
    context,
    s,
    'Catat pembayaran',
    [
      Field(
        'choice',
        'Status pembayaran',
        kind: FieldKind.quickChoice,
        initial: initial,
        options: payChoices,
        help:
            'Sisa tagihan ${rupiah(bill.num('balance'))}. Lunas memakai seluruh sisa tagihan.',
      ),
      Field(
        'amount',
        'Nominal diterima',
        kind: FieldKind.money,
        visible: (v) => v['choice'] == 'partial',
      ),
      Field(
        'date',
        'Tanggal pembayaran',
        kind: FieldKind.date,
        initial: today(),
        visible: paid,
      ),
      Field(
        'method',
        'Metode pembayaran',
        kind: FieldKind.choice,
        initial: paymentMethods.containsKey(method) ? method : 'Tunai',
        options: paymentMethods,
        visible: paid,
      ),
      Field('notes', 'Catatan pembayaran', required: false, visible: paid),
      Field(
        'file',
        'Lampirkan bukti pembayaran',
        kind: FieldKind.file,
        required: false,
        visible: paid,
      ),
    ],
    (v) => s.store.recordPayment(
      bill: bill.id,
      choice: payChoice(v['choice']),
      amount: v.amount('amount'),
      date: v['date'],
      method: v['method'],
      notes: v['notes'],
      file: v.file,
    ),
    button: 'Konfirmasi pembayaran',
  );
}

Widget paymentTile(BuildContext context, Record row) => Tile(
  Icons.payments_outlined,
  row.num('amount') < 0 ? 'Refund · ${row.str('tenant')}' : row.str('tenant'),
  subtitle: "${dateLabel(row.str('date'))} · ${row.str('method')}",
  trailing: Money(row.num('amount'), size: 13),
  onTap: () => go(context, PaymentPage(row.id)),
);

class PaymentsPage extends StatelessWidget {
  const PaymentsPage({super.key});
  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Riwayat pembayaran',
    read: (s) => s.store.payments(property: s.property),
    render: (context, s, rows) => PageList([
      if (rows.isEmpty)
        const Empty(
          Icons.payments_outlined,
          'Belum ada pembayaran',
          'Pembayaran dicatat dari detail tagihan.',
        ),
      for (final row in rows) paymentTile(context, row),
    ]),
  );
}

class PaymentPage extends StatelessWidget {
  const PaymentPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Detail pembayaran',
    read: (s) async => (await s.store.payments()).firstWhere((r) => r.id == id),
    render: (context, s, row) => PageList([
      Tile(
        Icons.payments_outlined,
        row.str('tenant'),
        subtitle: "${row.str('property')} · ${row.str('room')}",
        trailing: Money(row.num('amount'), size: 14),
      ),
      Tile(
        Icons.calendar_today_outlined,
        dateLabel(row.str('date')),
        subtitle: row.str('method'),
      ),
      if (row.str('notes').isNotEmpty) Surface(child: Text(row.str('notes'))),
      if (row.num('reversed') == 1)
        const Status('Pembayaran sudah dikembalikan'),
      if (row.num('amount') > 0 && row.num('reversed') == 0)
        messageButton(
          context,
          s,
          row,
          MessageKind.payment,
          label: 'Konfirmasi via WhatsApp',
        ),
      Tile(
        Icons.receipt_long_outlined,
        'Buka tagihan',
        onTap: () => go(context, BillPage(row.str('bill_id'))),
      ),
      Attachments(id),
      OutlinedButton.icon(
        onPressed: () => exportReport(
          context,
          Report(
            row.num('amount') < 0 ? 'Bukti refund' : 'Kuitansi pembayaran',
            'Kosman | ${dateLabel(row.str('date'))}',
            ['Keterangan', 'Nilai'],
            [
              ['Referensi', row.id],
              ['Penghuni', row.str('tenant')],
              ['Properti', row.str('property')],
              ['Kamar', row.str('room')],
              ['Periode tagihan', billPeriodLabel(row.str('period'))],
              ['Metode', row.str('method')],
              ['Nominal', row.num('amount')],
              if (row.num('reversed') == 1) ['Status', 'Dikembalikan'],
            ],
          ),
          true,
        ),
        icon: const Icon(Icons.download_outlined),
        label: const Text('Simpan bukti PDF'),
      ),
      if (row.num('amount') > 0 && row.num('reversed') == 0)
        OutlinedButton(
          onPressed: () => edit(
            context,
            s,
            'Catat refund',
            [
              Field(
                'date',
                'Tanggal refund',
                kind: FieldKind.date,
                initial: today(),
              ),
              const Field('notes', 'Alasan refund', multiline: true),
            ],
            (v) => s.store.refundPayment(id, v['date'], v['notes']),
          ),
          child: const Text('Kembalikan pembayaran'),
        ),
    ]),
  );
}

const cashLabels = {
  'income': 'Pemasukan lain',
  'expense': 'Pengeluaran',
  'deposit': 'Deposit masuk',
  'refund': 'Pengembalian deposit',
};

class CashPage extends StatelessWidget {
  const CashPage({super.key});
  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Transaksi kas',
    read: (s) => s.store.cashEntries(property: s.property),
    render: (context, s, rows) => PageList([
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final kind in cashLabels.keys)
            OutlinedButton(
              onPressed: () => cashForm(context, s, kind),
              child: Text(cashLabels[kind]!),
            ),
        ],
      ),
      if (rows.isEmpty)
        const Empty(
          Icons.swap_vert_rounded,
          'Belum ada transaksi',
          'Catat transaksi kas sesuai jenisnya.',
        ),
      for (final row in rows)
        Tile(
          Icons.swap_vert_rounded,
          row.str('description'),
          subtitle:
              "${cashLabels[row.str('kind')]} · ${row.str('property')} · ${dateLabel(row.str('date'))}",
          trailing: Money(row.num('amount'), size: 13),
          onTap: () => go(context, TransactionPage(row)),
        ),
    ]),
  );
}

class TransactionPage extends StatelessWidget {
  const TransactionPage(this.row, {super.key});
  final Record row;
  @override
  Widget build(BuildContext context) => AssistantScaffold(
    appBar: AppBar(title: const Text('Detail transaksi')),
    body: PageList([
      Tile(
        Icons.swap_vert_rounded,
        row.str('description'),
        subtitle: cashLabels[row.str('kind')],
        trailing: Money(row.num('amount'), size: 14),
      ),
      Tile(
        Icons.apartment_outlined,
        row.str('property'),
        subtitle: dateLabel(row.str('date')),
      ),
      Surface(child: SelectableText('Referensi ${row.id}')),
    ]),
  );
}

Future<void> cashForm(BuildContext context, Session s, String kind) async {
  final properties = await s.store.properties(includeArchived: true);
  final isDeposit = ['deposit', 'refund'].contains(kind);
  final rentals = isDeposit ? await s.store.rentals() : <Record>[];
  if (!context.mounted) return;
  if (properties.isEmpty || (isDeposit && rentals.isEmpty)) {
    toast(
      context,
      isDeposit
          ? 'Buat penyewaan terlebih dahulu.'
          : 'Tambahkan properti terlebih dahulu.',
    );
    return;
  }
  await edit(
    context,
    s,
    cashLabels[kind]!,
    [
      if (isDeposit)
        Field(
          'rental',
          'Penyewaan',
          kind: FieldKind.choice,
          options: {
            for (final r in rentals)
              r.id:
                  "${r.str('tenant')} · ${r.str('property')} · ${r.str('room')}",
          },
        )
      else
        Field(
          'property',
          'Properti',
          kind: FieldKind.choice,
          initial:
              s.property ?? (properties.length == 1 ? properties.first.id : ''),
          options: {for (final r in properties) r.id: r.str('name')},
        ),
      if (kind == 'expense')
        const Field(
          'category',
          'Kategori',
          kind: FieldKind.choice,
          initial: 'Operasional',
          options: {
            'Operasional': 'Operasional',
            'Listrik': 'Listrik',
            'Air': 'Air',
            'Internet': 'Internet',
            'Kebersihan': 'Kebersihan',
            'Perawatan': 'Perawatan',
            'Utilitas': 'Utilitas',
            'Pemeliharaan': 'Pemeliharaan',
            'Lainnya': 'Lainnya',
          },
        ),
      const Field('description', 'Keterangan', required: true),
      Field(
        'date',
        'Tanggal transaksi',
        kind: FieldKind.date,
        initial: today(),
      ),
      const Field('amount', 'Nominal', kind: FieldKind.money),
    ],
    (v) => s.store.addCash(
      property: isDeposit
          ? rentals.firstWhere((r) => r.id == v['rental']).str('property_id')
          : v['property'],
      rental: isDeposit ? v['rental'] : null,
      kind: kind,
      date: v['date'],
      amount: v.amount('amount'),
      description: [
        if (kind == 'expense') v['category'],
        v['description'],
      ].join(' · '),
    ),
    onFieldChanged: kind == 'expense'
        ? (key, c) {
            if (key == 'category') c['description']!.text = c['category']!.text;
          }
        : null,
  );
}

Future<void> exportReport(BuildContext context, Report report, bool pdf) async {
  try {
    final bytes = pdf ? await report.asPdf() : report.asExcel();
    final saved = await saveFile(
      'Kosman-${day(DateTime.now())}.${pdf ? 'pdf' : 'xlsx'}',
      bytes,
    );
    if (saved && context.mounted) toast(context, 'File berhasil disimpan.');
  } catch (error) {
    if (context.mounted) toast(context, describeError(error));
  }
}

const reportTypes = {
  'finance': 'Arus kas dan laba rugi',
  'properties': 'Properti dan kamar',
  'tenants': 'Penghuni',
  'rentals': 'Penyewaan',
  'payments': 'Pembayaran',
  'bills': 'Piutang',
};

class ReportsPage extends StatelessWidget {
  const ReportsPage({super.key, this.initial});
  final String? initial;
  @override
  Widget build(BuildContext context) => initial != null
      ? ReportPage(initial!)
      : AssistantScaffold(
          appBar: AppBar(title: const Text('Laporan')),
          body: PageList([
            for (final entry in reportTypes.entries)
              Tile(
                Icons.bar_chart_rounded,
                entry.value,
                onTap: () => go(context, ReportPage(entry.key)),
              ),
          ]),
        );
}

class ReportPage extends StatefulWidget {
  const ReportPage(this.type, {super.key});
  final String type;
  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  String? month;

  Future<Report> buildReport(Session s) async {
    final type = widget.type;
    final store = s.store;
    final reportMonth = month ?? monthNow();
    final title = reportTypes[type]!;
    final properties = await store.properties(includeArchived: true);
    final owner = properties
        .where((r) => r.id == s.property)
        .firstOrNull
        ?.str('name');
    final label =
        '${owner ?? 'Semua properti'} | ${type == 'finance' ? reportMonth : dateLabel(today())}';
    switch (type) {
      case 'finance':
        final data = await store.summary(
          property: s.property,
          month: reportMonth,
        );
        return Report(
          title,
          label,
          ['Keterangan', 'Nominal'],
          [
            ['Pembayaran sewa bersih', data.received],
            ['Pemasukan lain', data.otherIncome],
            ['Pengeluaran', data.spent],
            ['Deposit masuk', data.deposits],
            ['Deposit dikembalikan', data.refunds],
            ['Arus kas bersih', data.netCash],
            ['Pendapatan sewa diakui', data.recognized],
            ['Laba/rugi operasional', data.profit],
          ],
        );
      case 'properties':
        final rows = await store.rooms(
          property: s.property,
          includeArchived: true,
        );
        return Report(
          title,
          label,
          ['Properti', 'Alamat', 'Kamar', 'Status', 'Harga sewa'],
          [
            for (final p in properties.where(
              (r) => s.property == null || r.id == s.property,
            ))
              if (!rows.any((r) => r.str('property_id') == p.id))
                [p.str('name'), p.str('address'), '', 'Belum ada kamar', ''],
            for (final r in rows)
              [
                r.str('property'),
                properties
                    .firstWhere((p) => p.id == r.str('property_id'))
                    .str('address'),
                r.str('name'),
                r.num('archived') + r.num('property_archived') > 0
                    ? 'Arsip'
                    : r.str('occupant').isEmpty
                    ? 'Tersedia'
                    : 'Terisi',
                r.num('rent'),
              ],
          ],
        );
      case 'tenants':
        final rows = await store.tenants(includeArchived: true);
        return Report(
          title,
          'Semua penghuni | ${dateLabel(today())}',
          ['Nama', 'Telepon', 'Properti', 'Kamar'],
          [
            for (final r in rows)
              [r.str('name'), r.str('phone'), r.str('property'), r.str('room')],
          ],
        );
      case 'rentals':
        final rows = (await store.rentals()).where(
          (r) => s.property == null || s.property == r.str('property_id'),
        );
        return Report(
          title,
          label,
          ['Penghuni', 'Kamar', 'Mulai', 'Akhir', 'Tarif'],
          [
            for (final r in rows)
              [
                r.str('tenant'),
                r.str('room'),
                r.str('start'),
                r.str('end'),
                r.num('rate'),
              ],
          ],
        );
      case 'payments':
        final rows = await store.payments(property: s.property);
        return Report(
          title,
          label,
          ['Penghuni', 'Tanggal', 'Metode', 'Nominal'],
          [
            for (final r in rows)
              [
                r.str('tenant'),
                r.str('date'),
                r.str('method'),
                r.num('amount'),
              ],
          ],
        );
      default:
        final rows = (await store.bills(
          property: s.property,
        )).where((r) => r.num('balance') > 0);
        return Report(
          title,
          label,
          ['Penghuni', 'Jatuh tempo', 'Status', 'Sisa tagihan'],
          [
            for (final r in rows)
              [r.str('tenant'), r.str('due'), billStatus(r), r.num('balance')],
          ],
        );
    }
  }

  Future<void> chooseMonth() async {
    final chosen = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      initialDate: DateTime.parse('${month ?? monthNow()}-01'),
      helpText: 'Pilih tanggal dalam bulan laporan',
    );
    if (mounted && chosen != null) {
      setState(() => month = day(chosen).substring(0, 7));
    }
  }

  @override
  Widget build(BuildContext context) => DataScreen(
    title: reportTypes[widget.type],
    read: buildReport,
    render: (context, s, report) => PageList([
      if (widget.type == 'finance')
        OutlinedButton.icon(
          onPressed: chooseMonth,
          icon: const Icon(Icons.calendar_today_outlined),
          label: Text(month ?? monthNow()),
        ),
      Text(report.subtitle, style: const TextStyle(color: subdued)),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            onPressed: () => exportReport(context, report, true),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Ekspor PDF'),
          ),
          OutlinedButton.icon(
            onPressed: () => exportReport(context, report, false),
            icon: const Icon(Icons.table_view_outlined),
            label: const Text('Ekspor Excel'),
          ),
        ],
      ),
      if (report.rows.isEmpty)
        const Empty(
          Icons.bar_chart_rounded,
          'Belum ada data',
          'Laporan akan terisi setelah data dicatat.',
        ),
      if (report.rows.isNotEmpty)
        Surface(
          padding: const EdgeInsets.all(8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 20,
              columns: [
                for (final h in report.headers)
                  DataColumn(
                    label: Text(
                      h,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
              rows: [
                for (final row in report.rows.take(30))
                  DataRow(
                    cells: row
                        .map((v) => DataCell(Text(report.display(v))))
                        .toList(),
                  ),
              ],
            ),
          ),
        ),
      if (report.rows.length > 30)
        Text('Pratinjau 30 dari ${report.rows.length} baris.'),
      if (widget.type == 'finance')
        const Text(
          'Pendapatan sewa mengikuti bulan tagihan. Pemasukan lain dan pengeluaran mengikuti tanggal transaksi. Deposit hanya masuk arus kas.',
          style: TextStyle(fontSize: 12, color: subdued),
        ),
    ]),
  );
}

class RecentTransaction {
  const RecentTransaction(this.row, {required this.payment});
  final Record row;
  final bool payment;
  String get date => row.str('date');
  String get created => row.str('created');
  int get amount => payment
      ? row.num('amount')
      : ['expense', 'refund'].contains(row.str('kind'))
      ? -row.num('amount')
      : row.num('amount');
  String get title => payment
      ? '${amount < 0 ? 'Refund' : 'Sewa'} · ${row.str('tenant')}'
      : row.str('description');
}

Future<List<RecentTransaction>> recentTransactions(Session s) async {
  final payments = await s.store.payments(property: s.property, limit: 3);
  final cash = await s.store.cashEntries(property: s.property, limit: 3);
  final entries =
      [
        for (final row in payments) RecentTransaction(row, payment: true),
        for (final row in cash) RecentTransaction(row, payment: false),
      ]..sort((a, b) {
        final date = b.date.compareTo(a.date);
        return date != 0 ? date : b.created.compareTo(a.created);
      });
  return entries.take(3).toList();
}

class RecentTransactions extends StatelessWidget {
  const RecentTransactions(this.entries, {super.key});
  final List<RecentTransaction> entries;
  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return const Tile(
        Icons.swap_vert_rounded,
        'Belum ada transaksi',
        subtitle: 'Pembayaran dan pengeluaran tampil di sini.',
      );
    }
    return Surface(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _RecentTransactionRow(entries[i]),
          ],
        ],
      ),
    );
  }
}

class _RecentTransactionRow extends StatelessWidget {
  const _RecentTransactionRow(this.entry);
  final RecentTransaction entry;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => go(
      context,
      entry.payment ? PaymentPage(entry.row.id) : TransactionPage(entry.row),
    ),
    borderRadius: BorderRadius.circular(8),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: entry.amount < 0 ? lightWarning : softGreen,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              entry.amount < 0 ? Icons.north_east : Icons.south_west,
              size: 20,
              color: entry.amount < 0 ? warning : forest,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  style: const TextStyle(
                    color: charcoal,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${dateLabel(entry.date)} · ${entry.payment ? entry.row.str('method') : cashLabels[entry.row.str('kind')] ?? ''}',
                  style: const TextStyle(color: subdued, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 125),
            child: Text(
              '${entry.amount < 0 ? '-' : '+'}${rupiah(entry.amount.abs())}',
              textAlign: TextAlign.right,
              style: TextStyle(
                color: entry.amount < 0 ? warning : forest,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class BatchBillsPage extends StatefulWidget {
  const BatchBillsPage({super.key});
  @override
  State<BatchBillsPage> createState() => _BatchBillsPageState();
}

class _BatchBillsPageState extends State<BatchBillsPage> {
  String period = monthNow();
  String due = today();
  late Session session;
  Future<List<Record>>? future;
  Set<String>? selected;
  bool busy = false;
  String? error;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (future == null) {
      session = SessionScope.of(context);
      future = session.store.batchCandidates(
        period,
        property: session.property,
      );
    }
  }

  Future<void> choose(bool month) async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(month ? '$period-01' : due),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (!mounted || date == null) return;
    setState(() {
      if (month) {
        period = day(date).substring(0, 7);
        due = '$period-01';
        selected = null;
        future = session.store.batchCandidates(
          period,
          property: session.property,
        );
      } else {
        due = day(date);
      }
    });
  }

  Future<void> save() async {
    if (busy || selected == null || selected!.isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final count = await session.store.createBillBatch(
        period,
        due,
        selected!.toList(),
      );
      session.changed();
      if (mounted) {
        Navigator.pop(context);
        toast(context, '$count tagihan berhasil dibuat.');
      }
    } catch (e) {
      if (mounted) setState(() => error = describeError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AssistantScaffold(
      assistantEnabled: !busy,
      appBar: AppBar(title: const Text('Tagihan massal')),
      body: FutureBuilder<List<Record>>(
        future: future,
        builder: (context, snapshot) {
          final list = snapshot.data ?? [];
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text(describeError(snapshot.error!)));
          }
          selected ??= list.map((r) => r.id).toSet();
          final count = selected!.length;
          final total = list
              .where((r) => selected!.contains(r.id))
              .fold(0, (sum, r) => sum + r.num('rate'));
          return PageList([
            const Text(
              'Tagihan yang sudah ada untuk bulan ini otomatis dilewati. Periksa penghuni dan tarif sebelum menyimpan.',
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : () => choose(true),
              icon: const Icon(Icons.calendar_month),
              label: Text('Periode $period'),
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : () => choose(false),
              icon: const Icon(Icons.event),
              label: Text('Jatuh tempo ${dateLabel(due)}'),
            ),
            Surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$count tagihan dipilih',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Money(total, size: 24),
                  if (list.isNotEmpty)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => setState(
                              () => selected = count == list.length
                                  ? <String>{}
                                  : list.map((r) => r.id).toSet(),
                            ),
                      child: Text(
                        count == list.length ? 'Batalkan semua' : 'Pilih semua',
                      ),
                    ),
                ],
              ),
            ),
            if (list.isEmpty)
              const Empty(
                Icons.receipt_long_outlined,
                'Tidak ada tagihan baru',
                'Penyewaan yang sesuai sudah memiliki tagihan atau berada di luar periode.',
              ),
            for (final row in list)
              Surface(
                padding: EdgeInsets.zero,
                child: CheckboxListTile(
                  value: selected!.contains(row.id),
                  onChanged: busy
                      ? null
                      : (yes) => setState(
                          () => yes == true
                              ? selected!.add(row.id)
                              : selected!.remove(row.id),
                        ),
                  title: Text(row.str('tenant')),
                  subtitle: Text(
                    "${row.str('property')} · ${row.str('room')} · ${rupiah(row.num('rate'))}",
                  ),
                ),
              ),
            if (error != null)
              Text(error!, style: const TextStyle(color: danger)),
            FilledButton(
              onPressed: busy || count == 0 ? null : save,
              child: Text('Buat $count tagihan'),
            ),
          ]);
        },
      ),
    ),
  );
}
