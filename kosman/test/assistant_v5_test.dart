import 'package:flutter_test/flutter_test.dart';
import 'package:kosman/data/models.dart';
import 'package:kosman/services/assistant_data.dart';
import 'package:kosman/services/groq.dart';
import 'package:kosman/ui/agenda.dart';

void main() {
  test('chat membedakan pertanyaan operasional dan rekomendasi', () {
    expect(chooseTopic('siapa aja yg blom lunas bulan ini?'), Topic.unpaid);
    expect(chooseTopic('anak kos mana yg msh nunggak?'), Topic.overdue);
    expect(
      chooseTopic('yang nunggak sama yg belum jatuh tempo juga'),
      Topic.unpaid,
    );
    expect(chooseTopic('tgl jatuh tempo besok siapa aja?'), Topic.due);
    expect(chooseTopic('pendekin yang tadi', focused: true), Topic.draft);
    expect(chooseTopic('catat Rina bayar 350 ribu'), Topic.payment);
    expect(
      chooseTopic('rekomendasi agar kamar kosong cepat terisi'),
      Topic.general,
    );
    expect(chooseTopic('apa yang perlu diurus hari ini?'), Topic.today);
  });

  test('tagihan bersisa, menunggak dan tanggal jatuh tempo dihitung lokal', () {
    final bills = <Record>[
      {
        'id': 'late',
        'due': '2026-11-26',
        'period': '2026-11',
        'balance': 350000,
      },
      {
        'id': 'future',
        'due': '2026-11-28',
        'period': '2026-11',
        'balance': 100000,
      },
      {'id': 'paid', 'due': '2026-11-24', 'period': '2026-11', 'balance': 0},
    ];
    const now = '2026-11-27';
    expect(
      filterBills(bills, Topic.unpaid, 'bulan ini', now).map((r) => r.id),
      ['late', 'future'],
    );
    expect(filterBills(bills, Topic.overdue, '', now).single.id, 'late');
    expect(filterBills(bills, Topic.due, 'besok', now).single.id, 'future');
    expect(filterBills(bills, Topic.due, '', now, dueWithin: 0), isEmpty);
    expect(
      filterBills(bills, Topic.due, '', now, dueWithin: 7).single.id,
      'future',
    );
    expect(filterBills(bills, Topic.paid, '', now).single.id, 'paid');
  });

  test('saringan chat umum dan validasi draf', () {
    expect(
      resemblesPrivateInput('saran untuk Rina Putri', ['Rina Putri']),
      isTrue,
    );
    expect(resemblesPrivateInput('kontak 0812 3456 7890', []), isTrue);
    expect(
      resemblesPrivateInput('tips menjaga kamar tetap rapi', ['Rina Putri']),
      isFalse,
    );
    expect(
      resemblesPrivateInput('saran promosi kos', ['Kos Kenanga']),
      isFalse,
    );
    expect(
      resemblesPrivateInput('alamat Kenanga di mana?', ['Kos Kenanga']),
      isTrue,
    );
    const draft =
        'Halo Kak [NAMA], izin mengingatkan sisa sewa [SISA_TAGIHAN] ya.';
    expect(checkedDraft(draft, DraftTone.short), draft);
    expect(
      fillDraft(draft, {'tenant': 'Rina', 'balance': 350000}),
      contains('Rp 350.000'),
    );
    for (final bad in [
      '$draft [NAMA]',
      '$draft Transfer ke 1234.',
      '$draft https://contoh.id',
      'Halo [NAMA].',
    ]) {
      expect(
        () => checkedDraft(bad, DraftTone.short),
        throwsA(isA<KosmanError>()),
      );
    }
  });

  test('kalender menandai tunggakan dan pelunasan secara berbeda', () {
    final late = <String, Object?>{
      'kind': 'Tagihan',
      'date': '2000-01-01',
      'detail': 'Ada sisa tagihan',
    };
    expect(agendaBadge(late).$1, 'Telat');
    expect(agendaBadge({...late, 'detail': 'Lunas'}).$1, 'Lunas');
    expect(
      agendaPriority(late),
      lessThan(agendaPriority({'kind': 'Survei', 'date': '2000-01-01'})),
    );
  });
}
