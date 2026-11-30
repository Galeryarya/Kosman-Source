import 'package:flutter/material.dart';

import '../services/assistant_data.dart';
import 'components.dart';

class QuickQuestion {
  const QuickQuestion(this.label, this.topic, {this.days, this.kind});

  final String label;
  final Topic topic;
  final int? days;
  final String? kind;
}

const _groups = [
  (
    'Agenda dan pengingat',
    Icons.calendar_month_outlined,
    [
      QuickQuestion('Apa yang perlu diurus hari ini?', Topic.today),
      QuickQuestion('Agenda hari ini', Topic.agenda, days: 0),
      QuickQuestion('Agenda 7 hari ke depan', Topic.agenda, days: 7),
      QuickQuestion(
        'Jadwal masuk 7 hari ke depan',
        Topic.agenda,
        days: 7,
        kind: 'Masuk',
      ),
      QuickQuestion(
        'Jadwal checkout 7 hari ke depan',
        Topic.agenda,
        days: 7,
        kind: 'Checkout',
      ),
    ],
  ),
  (
    'Tagihan dan pembayaran',
    Icons.receipt_long_outlined,
    [
      QuickQuestion('Tagihan belum lunas', Topic.unpaid),
      QuickQuestion('Tagihan menunggak', Topic.overdue),
      QuickQuestion('Tagihan jatuh tempo hari ini', Topic.due, days: 0),
      QuickQuestion('Tagihan jatuh tempo 7 hari ke depan', Topic.due, days: 7),
      QuickQuestion('Tagihan lunas bulan ini', Topic.paid),
      QuickQuestion('Catat pembayaran', Topic.payment),
      QuickQuestion('Siapkan WA pengingat tagihan', Topic.draft),
    ],
  ),
  (
    'Masa sewa',
    Icons.key_outlined,
    [
      QuickQuestion('Sewa berakhir dalam 3 hari', Topic.lease, days: 3),
      QuickQuestion('Sewa berakhir dalam 7 hari', Topic.lease, days: 7),
      QuickQuestion('Sewa berakhir dalam 30 hari', Topic.lease, days: 30),
      QuickQuestion('Sewa lewat masa berlaku', Topic.expired),
      QuickQuestion(
        'Siapkan WA pengingat masa sewa',
        Topic.leaseDraft,
        days: 7,
      ),
    ],
  ),
  (
    'Kamar dan penghuni',
    Icons.apartment_outlined,
    [
      QuickQuestion('Kamar kosong hari ini', Topic.rooms),
      QuickQuestion(
        'Perkiraan kamar kosong minggu depan',
        Topic.rooms,
        days: 7,
      ),
      QuickQuestion('Ringkasan okupansi hari ini', Topic.occupancy),
      QuickQuestion('Penghuni aktif', Topic.tenants),
    ],
  ),
  (
    'Calon penghuni dan perawatan',
    Icons.build_outlined,
    [
      QuickQuestion('Calon penghuni yang masih aktif', Topic.prospects),
      QuickQuestion('Jadwal survei berikutnya', Topic.survey),
      QuickQuestion(
        'Pekerjaan perawatan yang belum selesai',
        Topic.maintenance,
      ),
    ],
  ),
  (
    'Keuangan dan laporan',
    Icons.account_balance_wallet_outlined,
    [
      QuickQuestion('Ringkasan kas bulan ini', Topic.cash),
      QuickQuestion('Deposit yang masih dititipkan', Topic.deposit),
      QuickQuestion('Buka laporan keuangan', Topic.reports),
    ],
  ),
];

Future<QuickQuestion?> showQuickQuestions(BuildContext context) =>
    showModalBottomSheet<QuickQuestion>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (context) => FractionallySizedBox(
        heightFactor: .84,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Section('Pertanyaan Cepat'),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                children: [
                  for (final (label, icon, questions) in _groups)
                    ExpansionTile(
                      leading: Icon(icon, color: forest),
                      title: Text(label),
                      initiallyExpanded: label == _groups.first.$1,
                      children: [
                        for (final question in questions)
                          ListTile(
                            contentPadding: const EdgeInsets.only(
                              left: 24,
                              right: 16,
                            ),
                            title: Text(question.label),
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              color: forest,
                            ),
                            onTap: () => Navigator.pop(context, question),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
