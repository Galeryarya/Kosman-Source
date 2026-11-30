import 'agenda.dart';
import 'assistant.dart';
import 'package:flutter/material.dart';

import '../data/models.dart';
import '../services/whatsapp.dart';
import 'message.dart';
import '../services/files.dart';
import '../services/reminders.dart';
import 'assistant_bubble.dart';
import 'components.dart';
import 'finance.dart';
import 'properties.dart';
import 'profile.dart';
import 'rentals.dart';
import 'session.dart';

class MaintenancePage extends StatelessWidget {
  const MaintenancePage({super.key, this.pendingOnly = false, this.property});
  final bool pendingOnly;
  final String? property;
  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Pemeliharaan',
    read: (s) async => (await s.store.maintenance())
        .where(
          (r) =>
              (!pendingOnly || r.str('status') != 'Selesai') &&
              (property == null || r.str('property_id') == property),
        )
        .toList(),
    render: (context, s, rows) => PageList([
      FilledButton.icon(
        onPressed: () => maintenanceForm(context, s),
        icon: const Icon(Icons.add),
        label: const Text('Tambah laporan kerusakan'),
      ),
      if (rows.isEmpty)
        const Empty(
          Icons.handyman_outlined,
          'Belum ada laporan',
          'Catat kerusakan dan pantau perbaikannya.',
        ),
      for (final row in rows)
        Tile(
          Icons.handyman_outlined,
          row.str('title'),
          subtitle:
              "${row.str('property')} · ${row.str('room')} · Prioritas ${row.str('priority').toLowerCase()}",
          trailing: Status(row.str('status')),
          onTap: () => go(context, MaintenanceDetail(row.id)),
        ),
    ]),
  );
}

Future<void> maintenanceForm(
  BuildContext context,
  Session s, [
  Record? row,
  String? room,
]) async {
  final rooms = await s.store.rooms(includeArchived: row != null);
  if (!context.mounted) return;
  if (rooms.isEmpty) {
    toast(context, 'Tambahkan kamar terlebih dahulu.');
    return;
  }
  await edit(
    context,
    s,
    row == null ? 'Tambah laporan kerusakan' : 'Perbarui perbaikan',
    [
      Field(
        'room',
        'Kamar',
        kind: FieldKind.choice,
        initial: row?.str('room_id') ?? room ?? '',
        options: {
          for (final r in rooms)
            r.id: "${r.str('property')} · ${r.str('name')}",
        },
      ),
      Field('title', 'Judul laporan', initial: row?.str('title') ?? ''),
      Field(
        'priority',
        'Prioritas',
        kind: FieldKind.choice,
        initial: row?.str('priority') ?? 'Sedang',
        options: const {
          'Rendah': 'Rendah',
          'Sedang': 'Sedang',
          'Tinggi': 'Tinggi',
        },
      ),
      Field(
        'status',
        'Status pekerjaan',
        kind: FieldKind.choice,
        initial: row?.str('status') ?? 'Dilaporkan',
        options: const {
          'Dilaporkan': 'Dilaporkan',
          'Dikerjakan': 'Dikerjakan',
          'Selesai': 'Selesai',
        },
      ),
      Field(
        'scheduled',
        'Jadwal perawatan',
        kind: FieldKind.date,
        required: false,
        initial: row?.str('scheduled') ?? '',
        help: 'Tanggal ini muncul di Kalender operasional.',
      ),
      Field(
        'estimate',
        'Estimasi biaya',
        kind: FieldKind.money,
        initial: row?.str('estimate') ?? '',
        required: false,
      ),
      Field(
        'actual',
        'Biaya aktual',
        kind: FieldKind.money,
        initial: row?.str('actual') ?? '',
        required: false,
      ),
      Field(
        'paid',
        'Status biaya',
        kind: FieldKind.choice,
        initial: row?.num('paid') == 1 ? '1' : '0',
        options: const {'0': 'Belum dibayar', '1': 'Dibayar'},
        help:
            'Jika biaya sudah dibayar, catat pengeluarannya juga di Transaksi kas.',
      ),
      Field(
        'note',
        'Catatan',
        initial: row?.str('notes') ?? '',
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
    (v) => s.store.saveMaintenance(
      id: row?.id,
      room: v['room'],
      title: v['title'],
      priority: v['priority'],
      status: v['status'],
      estimate: v.amount('estimate'),
      scheduled: v['scheduled'],
      actual: v.amount('actual'),
      paid: v['paid'] == '1',
      notes: v['note'],
      file: v.file,
    ),
  );
}

class MaintenanceDetail extends StatelessWidget {
  const MaintenanceDetail(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Detail pemeliharaan',
    read: (s) async => (
      (await s.store.maintenance()).firstWhere((r) => r.id == id),
      await s.store.maintenanceHistory(id),
    ),
    render: (context, s, data) {
      final (row, events) = data;
      return PageList([
        Tile(
          Icons.handyman_outlined,
          row.str('title'),
          subtitle: "${row.str('property')} · ${row.str('room')}",
          trailing: Status(row.str('status')),
        ),
        Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Prioritas ${row.str('priority').toLowerCase()} · ${row.num('paid') == 1 ? 'Biaya dibayar' : 'Biaya belum dibayar'}",
              ),
              if (row.str('scheduled').isNotEmpty)
                Text('Jadwal perawatan ${dateLabel(row.str('scheduled'))}'),
              metricLine('Estimasi biaya', row.num('estimate')),
              metricLine('Biaya aktual', row.num('actual')),
              if (row.str('notes').isNotEmpty) Text(row.str('notes')),
            ],
          ),
        ),
        FilledButton(
          onPressed: () => maintenanceForm(context, s, row),
          child: const Text('Perbarui perbaikan'),
        ),
        Attachments(id),
        const Section('Riwayat perbaikan'),
        for (final event in events)
          Tile(
            Icons.history,
            event.str('status'),
            subtitle: [
              dateLabel(event.str('created').substring(0, 10)),
              event.str('notes'),
            ].where((s) => s.isNotEmpty).join(' · '),
          ),
      ]);
    },
  );
}

class RemindersPage extends StatefulWidget {
  const RemindersPage({super.key, this.initial = 'Semua'});
  final String initial;
  @override
  State<RemindersPage> createState() => _RemindersPageState();
}

class _RemindersPageState extends State<RemindersPage> {
  late final filter = ValueNotifier(widget.initial);
  @override
  void dispose() {
    filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Pusat pengingat',
    read: (s) => reminders(s.store),
    render: (context, s, items) => ValueListenableBuilder(
      valueListenable: filter,
      builder: (context, value, _) {
        final visible = items
            .where((r) => value == 'Semua' || r.bucket == value)
            .toList();
        return PageList([
          Wrap(
            spacing: 6,
            children: [
              for (final item in [
                'Semua',
                'Tagihan',
                'Penyewaan',
                'Survei',
                'Pemeliharaan',
              ])
                ChoiceChip(
                  label: Text(item),
                  selected: value == item,
                  showCheckmark: false,
                  onSelected: (_) => filter.value = item,
                ),
            ],
          ),
          if (visible.isEmpty)
            const Empty(
              Icons.notifications_none_rounded,
              'Tidak ada pengingat',
              'Tagihan, masa sewa, dan pemeliharaan akan muncul di sini.',
            ),
          for (final item in visible)
            Surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    item.detail,
                    style: const TextStyle(color: subdued, fontSize: 13),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      TextButton(
                        onPressed: () => go(context, switch (item.bucket) {
                          'Tagihan' => BillPage(item.target),
                          'Penyewaan' => RentalPage(item.target),
                          'Survei' => ProspectPage(item.target),
                          _ => MaintenanceDetail(item.target),
                        }),
                        child: const Text('Lihat detail'),
                      ),
                      if (item.record != null &&
                          [
                            'Tagihan',
                            'Penyewaan',
                            'Survei',
                          ].contains(item.bucket))
                        messageButton(
                          context,
                          s,
                          item.record!,
                          switch (item.bucket) {
                            'Tagihan' => MessageKind.bill,
                            'Survei' => MessageKind.visit,
                            _ => MessageKind.lease,
                          },
                          label: 'WhatsApp',
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ]);
      },
    ),
  );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Pengaturan',
    read: (s) async => (
      await OwnerProfile.read(s),
      await s.store.setting('reminders'),
      await s.store.setting('zone', 'Asia/Jakarta'),
      await reminderLeadDays(s.store),
    ),
    render: (context, s, data) {
      final (owner, reminders, zone, leadDays) = data;
      return PageList([
        const Section('Profil dan keamanan'),
        Surface(
          onTap: () => profileForm(context, s, owner),
          child: Row(
            children: [
              ProfileAvatar(owner.initials, size: 54),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      owner.display,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Profil pemilik · tersimpan lokal',
                      style: TextStyle(color: subdued, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.edit_outlined, color: forest),
            ],
          ),
        ),
        Tile(
          Icons.pin_outlined,
          'Ubah PIN',
          onTap: () => edit(
            context,
            s,
            'Ubah PIN',
            const [
              Field('old', 'PIN lama', kind: FieldKind.secret),
              Field('new', 'PIN baru', kind: FieldKind.secret),
              Field('again', 'Ulangi PIN baru', kind: FieldKind.secret),
            ],
            (v) async {
              if (v['new'] != v['again']) {
                throw const KosmanError('Konfirmasi PIN tidak sama.');
              }
              await s.pin.create(v['new'], oldPin: v['old']);
            },
          ),
        ),
        Tile(
          Icons.lock_outline,
          'Kunci Kosman',
          onTap: () {
            Navigator.of(context).popUntil((route) => route.isFirst);
            s.lock();
          },
        ),
        const Section('Preferensi'),
        Tile(
          Icons.auto_awesome_outlined,
          'Asisten Kosman dan Groq',
          onTap: () => go(context, const GroqSettingsPage()),
        ),

        Surface(
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Notifikasi Android'),
            subtitle: Text(s.reminderError ?? 'Jadwal pengingat pukul 08.00'),
            value: reminders == 'yes',
            onChanged: (enabled) => perform(
              context,
              s,
              () async {
                if (enabled && !await s.device.permission()) {
                  throw const KosmanError(
                    'Izinkan notifikasi Kosman di pengaturan Android.',
                  );
                }
                await s.store.setSetting('reminders', enabled ? 'yes' : 'no');
              },
              enabled ? 'Notifikasi diaktifkan.' : 'Notifikasi dinonaktifkan.',
            ),
          ),
        ),
        Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Peringatan akhir masa sewa',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text(
                'Pilih jadwal notifikasi. Pengingat juga tampil di Pusat pengingat.',
                style: TextStyle(color: subdued, fontSize: 12),
              ),
              Wrap(
                spacing: 6,
                children: [
                  for (final n in [7, 3, 1, 0])
                    FilterChip(
                      label: Text(n == 0 ? 'Hari terakhir' : 'H-$n'),
                      selected: leadDays.contains(n),
                      onSelected: (enable) => perform(context, s, () async {
                        final days = {...leadDays};
                        if (enable) {
                          days.add(n);
                        } else {
                          days.remove(n);
                        }
                        await s.store.setSetting(
                          'reminder_lead_days',
                          days.join(','),
                        );
                      }, 'Jadwal pengingat diperbarui.'),
                    ),
                ],
              ),
            ],
          ),
        ),
        Tile(
          Icons.schedule,
          'Zona waktu pengingat',
          subtitle: zone,
          onTap: () => edit(
            context,
            s,
            'Zona waktu pengingat',
            [
              Field(
                'zone',
                'Zona waktu',
                kind: FieldKind.choice,
                initial: zone,
                options: const {
                  'Asia/Jakarta': 'WIB',
                  'Asia/Makassar': 'WITA',
                  'Asia/Jayapura': 'WIT',
                },
              ),
            ],
            (v) => s.store.setSetting('zone', v['zone']),
          ),
        ),
        const Tile(
          Icons.language_rounded,
          'Bahasa dan mata uang',
          subtitle: 'Indonesia · Rupiah (IDR)',
        ),
        Tile(
          Icons.save_outlined,
          'Cadangan dan pemulihan',
          onTap: () => go(context, const BackupPage()),
        ),
        Tile(
          Icons.info_outline,
          'Tentang Kosman',
          subtitle: 'Versi uji 0.6.0',
          onTap: () => go(context, const AboutPage()),
        ),
      ]);
    },
  );
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});
  @override
  Widget build(BuildContext context) => AssistantScaffold(
    appBar: AppBar(title: const Text('Tentang Kosman')),
    body: const PageList([
      Tile(
        Icons.home_work_outlined,
        'Kosman',
        subtitle: 'Versi uji 0.6.0 · Android',
      ),
      Tile(
        Icons.phone_android_outlined,
        'Penyimpanan lokal',
        subtitle:
            'Satu pemilik dapat mengatur beberapa properti pada perangkat ini.',
      ),
      Tile(
        Icons.verified_outlined,
        'Lisensi',
        subtitle:
            'Model produk sekali beli. Aktivasi komersial belum tersedia pada versi uji.',
      ),
    ]),
  );
}

class BackupPage extends StatelessWidget {
  const BackupPage({super.key});
  @override
  Widget build(BuildContext context) => DataScreen(
    title: 'Cadangan dan pemulihan',
    read: (s) async => (
      await s.store.setting('last_backup'),
      await s.store.setting('last_restore'),
    ),
    render: (context, s, data) {
      final (backup, restore) = data;
      return PageList([
        const Empty(
          Icons.save_outlined,
          'Cadangan manual',
          'File berisi data dan lampiran yang dienkripsi dengan kata sandi cadangan.',
        ),
        Tile(
          Icons.file_upload_outlined,
          'Ekspor cadangan',
          subtitle: backup.isEmpty ? null : 'Terakhir ${dateLabel(backup)}',
          onTap: () async {
            final done = await openForm(
              context,
              'Ekspor cadangan',
              const [
                Field(
                  'password',
                  'Kata sandi cadangan',
                  kind: FieldKind.secret,
                  help:
                      'Minimal 8 karakter. Simpan kata sandi untuk memulihkan data.',
                ),
                Field('confirm', 'Ulangi kata sandi', kind: FieldKind.secret),
              ],
              (v) async {
                if (v['password'] != v['confirm']) {
                  throw const KosmanError('Konfirmasi kata sandi tidak sama.');
                }
                final bytes = await BackupService(
                  s.store,
                ).export(v['password']);
                if (await saveFile('Kosman-${today()}.kosman', bytes)) {
                  await s.store.setSetting('last_backup', today());
                } else {
                  throw const KosmanError(
                    'Penyimpanan dibatalkan. Pilih lokasi untuk menyimpan cadangan.',
                  );
                }
              },
              button: 'Simpan cadangan',
            );
            if (done) {
              s.changed();
              if (context.mounted) toast(context, 'Cadangan disimpan.');
            }
          },
        ),
        Tile(
          Icons.file_download_outlined,
          'Pulihkan cadangan',
          subtitle: restore.isEmpty ? null : 'Terakhir ${dateLabel(restore)}',
          onTap: () => restoreBackup(context, s),
        ),
      ]);
    },
  );
}

Future<void> restoreBackup(BuildContext context, Session s) async {
  try {
    final selected = await pickFile(limit: BackupService.maxFileSize);
    if (selected == null || !context.mounted) return;
    final ready = await openForm(
      context,
      'Pulihkan cadangan',
      [
        Field(
          'password',
          'Kata sandi cadangan',
          kind: FieldKind.secret,
          help: selected.name,
        ),
      ],
      (v) async {
        final data = await BackupService(
          s.store,
        ).decode(selected.bytes, v['password']);
        if (!context.mounted) {
          throw const KosmanError('Buka kembali halaman cadangan.');
        }
        final confirmed = await confirm(
          context,
          'Ganti data pada perangkat?',
          'Data dan lampiran saat ini akan diganti dengan isi cadangan. PIN perangkat tetap berlaku.',
          'Pulihkan data',
        );
        if (!confirmed) throw const KosmanError('Pemulihan dibatalkan.');
        await s.store.replaceSnapshot(data);
        s.property = null;
      },
      button: 'Periksa cadangan',
    );
    if (ready) {
      s.changed();
      if (context.mounted) toast(context, 'Cadangan dipulihkan.');
    }
  } catch (error) {
    if (context.mounted) toast(context, describeError(error));
  }
}
