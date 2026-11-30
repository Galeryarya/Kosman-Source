import 'agenda.dart';
import 'assistant_bubble.dart';
import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import 'components.dart';
import 'finance.dart';
import 'operations.dart';
import 'properties.dart';
import 'profile.dart';
import 'rentals.dart';
import 'session.dart';

class DashboardShell extends StatefulWidget {
  const DashboardShell({super.key});
  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  var index = 0;
  static const labels = [
    'Beranda',
    'Properti',
    'Penghuni',
    'Keuangan',
    'Lainnya',
  ];
  static const icons = [
    Icons.home_outlined,
    Icons.apartment_outlined,
    Icons.groups_outlined,
    Icons.account_balance_wallet_outlined,
    Icons.grid_view_rounded,
  ];

  Session? _session;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = SessionScope.of(context);
    if (_session != session) {
      _session?.device.target.removeListener(openNotification);
      _session = session;
      session.device.target.addListener(openNotification);
      openNotification();
    }
  }

  @override
  void dispose() {
    _session?.device.target.removeListener(openNotification);
    super.dispose();
  }

  void openNotification() {
    final session = _session;
    if (session == null || session.device.target.value == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !session.unlocked) return;
      final value = session.device.target.value;
      if (value == null) return;
      session.device.target.value = null;
      if (value.startsWith('tenant:')) {
        final id = value.substring(7);
        final present = (await session.store.tenants(
          includeArchived: true,
        )).any((r) => r.id == id);
        if (!mounted || !session.unlocked) return;
        if (present) {
          await go(context, TenantPage(id));
          return;
        }
      }
      if (value.startsWith('prospect:')) {
        final id = value.substring(9);
        final present = (await session.store.prospects()).any(
          (r) => r.id == id && r.str('status') == 'open',
        );
        if (!mounted || !session.unlocked) return;
        if (present) {
          await go(context, ProspectPage(id));
          return;
        }
      }
      if (mounted && session.unlocked) await go(context, const RemindersPage());
    });
  }

  @override
  Widget build(BuildContext context) {
    return AssistantScaffold(
      appBar: AppBar(
        title: index == 0
            ? const Row(
                children: [
                  SizedBox(
                    width: 30,
                    height: 30,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: forest,
                        borderRadius: BorderRadius.all(Radius.circular(8)),
                      ),
                      child: Icon(
                        Icons.home_work_outlined,
                        color: Colors.white,
                        size: 19,
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  Text('Kosman'),
                ],
              )
            : Text(labels[index]),
        actions: [
          if (index == 3)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FilledButton.icon(
                onPressed: () =>
                    go(context, const BillsPage(initial: 'Belum lunas')),
                icon: const Icon(Icons.add, size: 19),
                label: const Text('Catat bayar'),
              ),
            ),
          if (index == 0)
            IconButton(
              tooltip: 'Pengingat',
              onPressed: () => go(context, const RemindersPage()),
              icon: const Icon(Icons.notifications_none_rounded),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: switch (index) {
        0 => HomePage(
          onProperties: () => setState(() => index = 1),
          onTenants: () => setState(() => index = 2),
          onFinance: () => setState(() => index = 3),
        ),
        1 => const PropertiesPage(),
        2 => const TenantsPage(),
        3 => const FinancePage(),
        _ => const MorePage(),
      },
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: line)),
        ),
        child: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (value) {
            ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
            setState(() => index = value);
          },
          destinations: [
            for (var i = 0; i < labels.length; i++)
              NavigationDestination(
                icon: Icon(icons[i], size: 23),
                label: labels[i],
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> selectProperty(BuildContext context, Session session) async {
  try {
    final list = await session.store.properties(includeArchived: true);
    if (!context.mounted) return;
    final result = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => PageList([
        const Section('Pilih properti'),
        Tile(
          Icons.layers_outlined,
          'Semua properti',
          onTap: () => Navigator.pop(context, ''),
        ),
        for (final row in list)
          Tile(
            Icons.apartment_outlined,
            row.str('name'),
            subtitle: row.num('archived') == 1
                ? 'Properti arsip'
                : row.str('address'),
            onTap: () => Navigator.pop(context, row.id),
          ),
      ]),
    );
    if (result != null) session.selectProperty(result.isEmpty ? null : result);
  } catch (error) {
    if (context.mounted) toast(context, describeError(error));
  }
}

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.onProperties,
    required this.onTenants,
    required this.onFinance,
  });
  final VoidCallback onProperties;
  final VoidCallback onTenants;
  final VoidCallback onFinance;

  String greeting(DateTime time) => time.hour < 11
      ? 'Selamat pagi'
      : time.hour < 15
      ? 'Selamat siang'
      : time.hour < 19
      ? 'Selamat sore'
      : 'Selamat malam';

  @override
  Widget build(BuildContext context) => DataScreen(
    read: (s) async => (
      await OwnerProfile.read(s),
      await s.store.properties(includeArchived: true),
      await s.store.rooms(property: s.property),
      await s.store.summary(property: s.property, month: monthNow()),
      await s.store.bills(property: s.property),
      await recentTransactions(s),
      await s.store.rentals(),
      await s.store.availableRooms(property: s.property),
      await s.store.maintenance(),
    ),
    render: (context, s, data) {
      final (
        owner,
        properties,
        rooms,
        cash,
        bills,
        transactions,
        rentals,
        available,
        maintenance,
      ) = data;
      final leases = rentals
          .where(
            (r) =>
                r.num('closed') == 0 &&
                r.num('property_archived') == 0 &&
                r.num('room_archived') == 0 &&
                r.str('start').compareTo(today()) <= 0 &&
                (s.property == null || r.str('property_id') == s.property),
          )
          .toList();
      final nearing = leases
          .where(
            (r) =>
                daysRemaining(r.str('end')) >= 0 &&
                daysRemaining(r.str('end')) <= 7,
          )
          .length;
      final expired = leases
          .where((r) => daysRemaining(r.str('end')) < 0)
          .length;
      final pending = maintenance
          .where(
            (r) =>
                r.str('status') != 'Selesai' &&
                (s.property == null || r.str('property_id') == s.property),
          )
          .length;
      final active = properties.where((r) => r.num('archived') == 0);
      final current = properties.where((r) => r.id == s.property).firstOrNull;
      final occupied = rooms.where((r) => r.str('occupant').isNotEmpty).length;
      final due = bills.where((r) => r.num('balance') > 0).toList();
      final soon = due
          .where(
            (r) =>
                r
                    .str('due')
                    .compareTo(
                      day(DateTime.now().add(const Duration(days: 7))),
                    ) <=
                0,
          )
          .toList();
      final dueTotal = due.fold(0, (sum, r) => sum + r.num('balance'));
      final propertyLabel = current?.str('name') ?? 'Semua properti';
      final month = dateLabel('${monthNow()}-01').substring(2);

      return PageList([
        Row(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(30),
              onTap: () => profileForm(context, s, owner),
              child: ProfileAvatar(owner.initials, size: 46),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    greeting(DateTime.now()),
                    style: const TextStyle(color: subdued, fontSize: 13),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    owner.name.isEmpty ? 'Ringkasan kos' : owner.display,
                    style: Theme.of(
                      context,
                    ).textTheme.headlineSmall?.copyWith(fontSize: 20),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (owner.name.isEmpty)
                    GestureDetector(
                      onTap: () => profileForm(context, s, owner),
                      child: const Text(
                        'Atur nama pemilik',
                        style: TextStyle(
                          color: forest,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Status('Data lokal'),
          ],
        ),
        const SizedBox(height: 2),
        Surface(
          onTap: () => selectProperty(context, s),
          child: Row(
            children: [
              Container(
                width: 45,
                height: 45,
                decoration: BoxDecoration(
                  color: softGreen,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(Icons.apartment_rounded, color: forest),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      current == null ? 'Cakupan properti' : 'Properti aktif',
                      style: const TextStyle(color: subdued, fontSize: 12),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      propertyLabel,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      current == null
                          ? '${active.length} properti aktif · ${rooms.length} kamar'
                          : [
                              current.str('address'),
                              '${rooms.length} kamar',
                            ].where((v) => v.isNotEmpty).join(' · '),
                      style: const TextStyle(color: subdued, fontSize: 12),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.unfold_more_rounded, color: forest),
            ],
          ),
        ),
        if (properties.isEmpty)
          FilledButton.icon(
            onPressed: () => propertyForm(context, s),
            icon: const Icon(Icons.add),
            label: const Text('Tambah properti'),
          ),
        BalanceCard(
          label: 'Pemasukan bulan ini · $month',
          amount: cash.income,
          caption: 'Pengeluaran: ${rupiah(cash.spent)}',
        ),
        Surface(
          padding: const EdgeInsets.all(14),
          onTap: () => go(context, const BillsPage(initial: 'Belum lunas')),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: due.isEmpty ? softGreen : lightWarning,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.receipt_long_outlined,
                  color: due.isEmpty ? forest : warning,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tagihan belum lunas',
                      style: TextStyle(color: subdued, fontSize: 13),
                    ),
                    const SizedBox(height: 3),
                    Money(
                      dueTotal,
                      size: 19,
                      color: due.isEmpty ? forest : warning,
                    ),
                    Text(
                      '${due.length} tagihan terbuka',
                      style: const TextStyle(color: subdued, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: forest),
            ],
          ),
        ),
        OccupancyCard(
          total: rooms.length,
          occupied: occupied,
          reserved: rooms
              .where(
                (r) => r.str('active_id').isEmpty && r.num('reserved') == 1,
              )
              .length,
          onTap: onProperties,
        ),
        const Section('Aksi cepat'),
        Surface(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: FeatureButton(
                  Icons.apartment_outlined,
                  'Kelola kos',
                  onTap: onProperties,
                ),
              ),
              Expanded(
                child: FeatureButton(
                  Icons.person_add_alt_1,
                  'Penghuni + sewa',
                  onTap: () => rentalForm(context, s),
                ),
              ),
              Expanded(
                child: FeatureButton(
                  Icons.event_note_outlined,
                  'Penyewaan',
                  onTap: () => go(context, const RentalsPage()),
                ),
              ),
              Expanded(
                child: FeatureButton(
                  Icons.payments_outlined,
                  'Catat bayar',
                  onTap: () =>
                      go(context, const BillsPage(initial: 'Belum lunas')),
                ),
              ),
            ],
          ),
        ),
        Tile(
          Icons.calendar_month_outlined,
          'Kalender operasional',
          subtitle: 'Jadwal per properti',
          onTap: () => go(context, const AgendaPage()),
        ),
        Section(
          'Perlu tindakan',
          action: 'Pengingat',
          onAction: () => go(context, const RemindersPage()),
        ),
        Surface(
          padding: const EdgeInsets.all(8),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: OperationalMetric(
                      'Menunggak',
                      due
                          .where((r) => r.str('due').compareTo(today()) < 0)
                          .length,
                      Icons.warning_amber_rounded,
                      danger,
                      () => go(context, const BillsPage(initial: 'Menunggak')),
                    ),
                  ),
                  Expanded(
                    child: OperationalMetric(
                      'Jatuh tempo hari ini',
                      due.where((r) => r.str('due') == today()).length,
                      Icons.receipt_long_outlined,
                      warning,
                      () => go(context, const BillsPage(initial: 'Hari ini')),
                    ),
                  ),
                ],
              ),
              const Divider(height: 1),
              Row(
                children: [
                  Expanded(
                    child: OperationalMetric(
                      'Sewa ≤ 7 hari',
                      nearing,
                      Icons.event_outlined,
                      warning,
                      () => go(
                        context,
                        RentalsPage(
                          initial: 'Akan berakhir',
                          property: s.property,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: OperationalMetric(
                      'Sewa berakhir',
                      expired,
                      Icons.event_busy_outlined,
                      danger,
                      () => go(
                        context,
                        RentalsPage(initial: 'Berakhir', property: s.property),
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 1),
              Row(
                children: [
                  Expanded(
                    child: OperationalMetric(
                      'Kamar tersedia',
                      available.length,
                      Icons.meeting_room_outlined,
                      forest,
                      () =>
                          go(context, AvailableRoomsPage(property: s.property)),
                    ),
                  ),
                  Expanded(
                    child: OperationalMetric(
                      'Perbaikan tertunda',
                      pending,
                      Icons.handyman_outlined,
                      subdued,
                      () => go(
                        context,
                        MaintenancePage(
                          pendingOnly: true,
                          property: s.property,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 1),
              OperationalMetric(
                'Penghuni aktif',
                leases.map((r) => r.str('tenant_id')).toSet().length,
                Icons.groups_outlined,
                forest,
                () => go(
                  context,
                  RentalsPage(initial: 'Aktif', property: s.property),
                ),
              ),
            ],
          ),
        ),
        Section(
          'Pengingat jatuh tempo',
          action: 'Lihat semua',
          onAction: () => go(context, const RemindersPage()),
        ),
        if (soon.isEmpty)
          const Tile(
            Icons.task_alt_rounded,
            'Tidak ada pengingat tagihan',
            subtitle: 'Tagihan mendatang dan tunggakan tampil di sini.',
          ),
        for (final row in soon.take(3)) billTile(context, row),
        Section(
          'Transaksi terakhir',
          action: 'Lihat semua',
          onAction: onFinance,
        ),
        RecentTransactions(transactions),
      ]);
    },
  );
}

class MorePage extends StatelessWidget {
  const MorePage({super.key});
  @override
  Widget build(BuildContext context) => PageList([
    const Section('Operasional'),
    Tile(
      Icons.calendar_month_outlined,
      'Kalender operasional',
      subtitle: 'Masuk, checkout, tagihan, dan perawatan',
      onTap: () => go(context, const AgendaPage()),
    ),
    Tile(
      Icons.person_search_outlined,
      'Calon penghuni',
      subtitle: 'Minat kamar dan jadwal survei',
      onTap: () => go(context, const ProspectsPage()),
    ),
    Tile(
      Icons.event_note_outlined,
      'Penyewaan',
      subtitle: 'Perpanjang, pindah kamar, atau checkout',
      onTap: () => go(context, const RentalsPage()),
    ),
    Tile(
      Icons.handyman_outlined,
      'Pemeliharaan',
      subtitle: 'Kelola laporan dan perbaikan kamar',
      onTap: () => go(context, const MaintenancePage()),
    ),
    Tile(
      Icons.notifications_none_rounded,
      'Pengingat',
      subtitle: 'Jatuh tempo, akhir sewa, dan perbaikan',
      onTap: () => go(context, const RemindersPage()),
    ),
    Tile(
      Icons.bar_chart_rounded,
      'Laporan',
      subtitle: 'Pratinjau, PDF, dan Excel',
      onTap: () => go(context, const ReportsPage()),
    ),
    const Section('Aplikasi'),
    Tile(
      Icons.settings_outlined,
      'Pengaturan',
      onTap: () => go(context, const SettingsPage()),
    ),
    Tile(
      Icons.save_outlined,
      'Cadangan dan pemulihan',
      onTap: () => go(context, const BackupPage()),
    ),
  ]);
}

class OperationalMetric extends StatelessWidget {
  const OperationalMetric(
    this.label,
    this.count,
    this.icon,
    this.color,
    this.onTap, {
    super.key,
  });
  final String label;
  final int count;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.all(9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 21),
              const SizedBox(width: 7),
              Text(
                '$count',
                style: TextStyle(
                  color: color,
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              const Icon(Icons.chevron_right_rounded, color: subdued, size: 18),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: charcoal,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );
}
