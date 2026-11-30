import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../services/assistant_data.dart';
import '../services/groq.dart';
import '../services/whatsapp.dart';
import 'agenda.dart';
import 'assistant_bubble.dart';
import 'assistant_questions.dart';
import 'components.dart';
import 'finance.dart';
import 'message.dart';
import 'operations.dart';
import 'properties.dart';
import 'rentals.dart';
import 'session.dart';

class AssistantPage extends StatefulWidget {
  const AssistantPage({super.key});

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _keyStore = const GroqKeyStore();
  final _groq = const GroqClient();
  final _localMessages = <_Answer>[];
  final _onlineMessages = <_Answer>[];
  List<_Answer> get _messages => _online ? _onlineMessages : _localMessages;
  final _generalHistory = <GroqTurn>[];
  bool _online = false;
  bool _onlineAccepted = false;
  String _offlineDraft = '';
  String _onlineDraft = '';
  bool _busy = false;
  String? _focusedBill;

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _show(_Answer answer) {
    if (!mounted) return;
    setState(() => _messages.add(answer));
    _scrollToLatest();
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _send(String input, {QuickQuestion? shortcut}) async {
    final question = input.trim();
    if (_busy || question.isEmpty) return;
    final session = SessionScope.of(context);
    setState(() => _busy = true);
    try {
      if (_online && shortcut == null) {
        await _sendOnline(session, question);
        return;
      }
      if (shortcut == null) _text.clear();
      _show(_Answer(question, user: true));
      final topic =
          shortcut?.topic ??
          chooseTopic(question, focused: _focusedBill != null);
      _show(await _localAnswer(session, question, topic, shortcut: shortcut));
    } catch (error) {
      _show(_Answer(describeError(error)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendOnline(Session session, String question) async {
    final key = await _keyStore.read();
    if (!mounted) return;
    if (key == null) {
      _show(const _Answer('Tambahkan API key lewat menu Pengaturan privasi.'));
      return;
    }
    final known = [
      ...await session.store.tenants(includeArchived: true),
      ...await session.store.prospects(),
      ...await session.store.properties(includeArchived: true),
    ].map((row) => row.str('name'));
    if (!mounted) return;
    if (resemblesPrivateInput(question, known)) {
      _show(
        const _Answer(
          'Pesan tertahan karena mungkin berisi identitas. '
          'Samarkan nama atau nomor di kolom ketik, atau gunakan Data Kos.',
        ),
      );
      return;
    }
    _text.clear();
    _show(_Answer(question, user: true));
    final user = (user: true, text: question);
    final answer = await _groq.chat(key, [..._generalHistory, user]);
    if (!mounted) return;
    _generalHistory.addAll([user, (user: false, text: answer)]);
    if (_generalHistory.length > 8) {
      _generalHistory.removeRange(0, _generalHistory.length - 8);
    }
    _show(_Answer(answer, groq: true));
  }

  Future<void> _switchMode(bool online) async {
    if (_busy || online == _online) return;
    if (online && !_onlineAccepted) {
      final accepted = await confirm(
        context,
        'Buka Chat Bebas?',
        'Groq memproses pesan di Chat Bebas dan sebagian riwayat mode ini. '
            'Simpan pertanyaan tentang penghuni atau transaksi di Data Kos.',
        'Buka Chat Bebas',
      );
      if (!accepted || !mounted) return;
      _onlineAccepted = true;
    }
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() {
      if (_online) {
        _onlineDraft = _text.text;
      } else {
        _offlineDraft = _text.text;
      }
      _online = online;
      _text.text = online ? _onlineDraft : _offlineDraft;
    });
    _scrollToLatest();
  }

  Future<void> _clearConversation() async {
    final confirmed = await confirm(
      context,
      'Hapus percakapan ini?',
      'Pesan dan draf di mode ini akan dihapus dari layar.',
      'Hapus percakapan',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _messages.clear();
      _text.clear();
      if (_online) {
        _generalHistory.clear();
      } else {
        _focusedBill = null;
      }
    });
  }

  Future<void> _quickQuestions() async {
    FocusScope.of(context).unfocus();
    final shortcut = await showQuickQuestions(context);
    if (!mounted || shortcut == null || _online) return;
    if (shortcut.topic == Topic.reports) {
      await go(context, const ReportsPage());
      return;
    }
    await _send(shortcut.label, shortcut: shortcut);
  }

  Future<_Answer> _localAnswer(
    Session session,
    String question,
    Topic topic, {
    QuickQuestion? shortcut,
  }) async {
    final store = session.store;
    final words = chatWords(question);
    final now = today();
    final date = shortcut == null ? requestedDay(question, now) : null;
    final days =
        shortcut?.days ??
        int.tryParse(
          RegExp(r'\b(3|7|30) hari\b').firstMatch(words)?.group(1) ?? '',
        );
    final matches = shortcut == null
        ? (await store.properties())
              .where(
                (row) =>
                    hasPhrase(words, row.str('name')) ||
                    hasPhrase(
                      words,
                      row
                          .str('name')
                          .replaceFirst(
                            RegExp(r'^kos\s+', caseSensitive: false),
                            '',
                          ),
                    ),
              )
              .toList()
        : <Record>[];
    if (matches.length > 1) {
      return const _Answer(
        'Sebutkan satu properti dulu supaya hasilnya jelas.',
      );
    }
    final property = matches.firstOrNull?.id ?? session.property;
    switch (topic) {
      case Topic.today:
        if (date != null && date != now) {
          final rows = (await store.calendarEntries(
            date.substring(0, 7),
            property: property,
          )).where((row) => row.str('date') == date).toList();
          return _Answer(
            '${rows.length} agenda pada ${dateLabel(date)}.',
            rows: [for (final row in rows) _Result(row, 'agenda')],
          );
        }
        final actions = await todayActions(store, property: property, now: now);
        final priority = actions.visits.isNotEmpty
            ? 'Cek survei hari ini dulu.'
            : actions.overdue.isNotEmpty
            ? 'Mulai dari tagihan yang sudah melewati jatuh tempo.'
            : actions.leases.isNotEmpty
            ? 'Tindak lanjuti sewa yang akan habis.'
            : 'Belum ada tindakan mendesak.';
        return _Answer(
          '$priority\n${actions.overdue.length} tagihan menunggak · '
          '${actions.leases.length} sewa hampir habis · ${actions.visits.length} survei hari ini.',
          rows: [
            for (final r in actions.overdue) _Result(r, 'bill'),
            for (final r in actions.leases) _Result(r, 'lease'),
            for (final r in actions.visits) _Result(r, 'visit'),
          ],
        );
      case Topic.agenda:
        final rows = await upcomingAgenda(
          store,
          date ?? now,
          days ?? 0,
          property: property,
          kind:
              shortcut?.kind ??
              (hasPhrase(words, 'checkout')
                  ? 'Checkout'
                  : hasPhrase(words, 'masuk')
                  ? 'Masuk'
                  : null),
        );
        return _Answer(
          rows.isEmpty
              ? 'Belum ada jadwal yang cocok dalam periode ini.'
              : 'Ada ${rows.length} jadwal dalam periode ini.',
          rows: [for (final row in rows) _Result(row, 'agenda')],
        );
      case Topic.lease || Topic.expired || Topic.leaseDraft:
        final window = days ?? 7;
        final rows = (await store.rentals()).where((r) {
          if (r.num('closed') != 0 ||
              r.num('property_archived') != 0 ||
              r.num('room_archived') != 0 ||
              r.str('start').compareTo(now) > 0 ||
              (property != null && r.str('property_id') != property)) {
            return false;
          }
          final remaining = daysRemaining(r.str('end'), now);
          if (topic == Topic.expired) return remaining < 0;
          if (date != null) return r.str('end') == date;
          return remaining <= window &&
              (remaining >= 0 ||
                  (shortcut == null && days == null && topic == Topic.lease));
        }).toList()..sort((a, b) => a.str('end').compareTo(b.str('end')));
        final label = switch (topic) {
          Topic.expired =>
            '${rows.length} sewa lewat masa berlaku dan belum ditutup.',
          Topic.leaseDraft =>
            rows.isEmpty
                ? 'Tidak ada sewa yang akan berakhir dalam periode ini.'
                : 'Pilih sewa untuk menyiapkan draf pengingat WhatsApp.',
          _ when date != null =>
            '${rows.length} sewa berakhir pada ${dateLabel(date)}.',
          _ when shortcut != null || days != null =>
            '${rows.length} sewa berakhir dalam $window hari.',
          _ => '${rows.length} sewa aktif mendekati akhir atau sudah lewat.',
        };
        return _Answer(
          label,
          rows: [
            for (final row in rows)
              _Result(row, 'lease', leaseReminder: topic == Topic.leaseDraft),
          ],
        );
      case Topic.survey:
        final rows = (await store.prospects(property: property)).where(
          (r) =>
              r.str('status') == 'open' &&
              validDay(r.str('visit')) &&
              (date == null
                  ? r.str('visit').compareTo(now) >= 0
                  : r.str('visit') == date),
        );
        return _Answer(
          '${rows.length} jadwal survei${date == null ? '' : ' pada ${dateLabel(date)}'}.',
          rows: [for (final row in rows) _Result(row, 'visit')],
        );
      case Topic.rooms:
        final on =
            date ??
            (shortcut?.days != null
                ? addDays(now, shortcut!.days!)
                : hasPhrase(words, 'bulan depan')
                ? '${followingMonth(now)}-01'
                : now);
        final rooms = await store.rooms(property: property, date: on);
        final available = rooms
            .where((r) => r.str('active_id').isEmpty && r.num('reserved') == 0)
            .toList();
        final projected = on.compareTo(now) <= 0
            ? <Record>[]
            : rooms
                  .where(
                    (r) =>
                        r.num('reserved') == 0 &&
                        validDay(r.str('lease_end')) &&
                        r.str('lease_end').compareTo(on) < 0,
                  )
                  .toList();
        return _Answer(
          '${dateLabel(on)} · ${available.length} kamar tersedia'
          '${projected.isEmpty ? '' : ' · ${projected.length} menunggu konfirmasi checkout'}.',
          rows: [
            for (final row in available) _Result(row, 'room'),
            for (final row in projected) _Result(row, 'projected'),
          ],
        );
      case Topic.occupancy:
        final rooms = await store.rooms(property: property, date: now);
        final occupied = rooms
            .where((r) => r.str('active_id').isNotEmpty)
            .length;
        final reserved = rooms
            .where((r) => r.str('active_id').isEmpty && r.num('reserved') != 0)
            .length;
        final percent = rooms.isEmpty
            ? 0
            : (occupied * 100 / rooms.length).round();
        return _Answer(
          '$percent% terisi · $occupied dari ${rooms.length} kamar.\n'
          '$reserved dipesan · ${rooms.length - occupied - reserved} tersedia.',
        );
      case Topic.tenants:
        final rows = (await store.tenants()).where(
          (r) =>
              r.str('active_id').isNotEmpty &&
              (property == null || r.str('property_id') == property),
        );
        return _Answer(
          '${rows.length} penghuni aktif.',
          rows: [for (final row in rows) _Result(row, 'tenant')],
        );
      case Topic.prospects:
        final rows = (await store.prospects(
          property: property,
        )).where((r) => r.str('status') == 'open');
        return _Answer(
          '${rows.length} calon penghuni aktif.',
          rows: [for (final row in rows) _Result(row, 'prospect')],
        );
      case Topic.maintenance:
        final rows = (await store.maintenance()).where(
          (r) =>
              r.str('status') != 'Selesai' &&
              (property == null || r.str('property_id') == property),
        );
        return _Answer(
          '${rows.length} pekerjaan perawatan belum selesai.',
          rows: [for (final row in rows) _Result(row, 'maintenance')],
        );
      case Topic.cash:
        final summary = await store.summary(
          property: property,
          month: now.substring(0, 7),
        );
        return _Answer(
          'Pemasukan ${rupiah(summary.income)}\n'
          'Pengeluaran ${rupiah(summary.spent)}\n'
          'Arus kas bersih ${rupiah(summary.netCash)}',
          page: const ReportsPage(),
        );
      case Topic.deposit:
        final summary = await store.summary(property: property);
        return _Answer(
          'Deposit masih dititipkan · ${rupiah(summary.deposits - summary.refunds)}.',
          page: const ReportsPage(),
        );
      case Topic.reports:
        return const _Answer(
          'Pilih jenis laporan dari halaman Laporan.',
          page: ReportsPage(),
        );
      case Topic.unpaid ||
          Topic.overdue ||
          Topic.due ||
          Topic.paid ||
          Topic.draft ||
          Topic.payment:
        final all = await store.bills(property: property);
        var rows = filterBills(
          all,
          topic,
          shortcut == null ? question : '',
          now,
          dueWithin: topic == Topic.due && date == null ? days : null,
        );
        final exact = shortcut != null
            ? <Record>[]
            : all
                  .where(
                    (r) =>
                        chatWords(r.str('tenant')).contains(' ') &&
                        hasPhrase(words, r.str('tenant')),
                  )
                  .toList();
        final people = shortcut != null
            ? <Record>[]
            : exact.isNotEmpty
            ? exact
            : all
                  .where(
                    (r) => hasPhrase(
                      words,
                      chatWords(r.str('tenant')).split(' ').first,
                    ),
                  )
                  .toList();
        if (people.isNotEmpty) {
          final ids = people.map((r) => r.str('tenant_id')).toSet();
          rows = rows.where((r) => ids.contains(r.str('tenant_id'))).toList();
        } else if (_focusedBill != null && usesContext(words)) {
          rows = rows.where((r) => r.id == _focusedBill).toList();
        }
        final room = RegExp(
          r'\bkamar\s+(\d+[a-z]?)\b',
        ).firstMatch(words)?.group(1);
        if (room != null) {
          rows = rows
              .where((r) => hasPhrase(chatWords(r.str('room')), room))
              .toList();
        }
        if (rows.isEmpty) {
          return _Answer(
            topic == Topic.paid
                ? 'Tidak ada tagihan lunas untuk periode bulan ini.'
                : 'Tidak ada tagihan bersisa yang cocok.',
          );
        }
        _focusedBill = rows.length == 1 ? rows.single.id : null;
        final total = rows.fold<int>(0, (sum, row) => sum + row.num('balance'));
        final tone = words.contains('pendek') || words.contains('singkat')
            ? DraftTone.short
            : words.contains('formal')
            ? DraftTone.formal
            : DraftTone.warm;
        final title = switch (topic) {
          Topic.draft => 'Pilih tagihan untuk menyiapkan draf WA.',
          Topic.payment =>
            'Pilih tagihan, lalu periksa nominal sebelum menyimpan.',
          Topic.overdue =>
            'Ada ${rows.length} tagihan menunggak · total sisa ${rupiah(total)}.',
          Topic.due =>
            'Ada ${rows.length} tagihan jatuh tempo · total sisa ${rupiah(total)}.',
          Topic.paid =>
            'Ada ${rows.length} tagihan periode bulan ini yang sudah lunas.',
          _ =>
            'Ada ${rows.length} tagihan belum lunas · total sisa ${rupiah(total)}.',
        };
        return _Answer(
          title,
          rows: [
            for (final row in rows)
              _Result(row, 'bill', tone: tone, payment: topic == Topic.payment),
          ],
        );
      case Topic.general:
        return const _Answer(
          'Pertanyaan ini belum tersedia di Data Kos. Coba Pertanyaan Cepat '
          'untuk melihat data yang bisa dicek dari HP.',
        );
    }
  }

  Future<void> _draft(Session s, _Result result) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final Record? row;
      final MessageKind kind;
      if (result.leaseReminder) {
        row = (await s.store.rentals())
            .where((row) => row.id == result.row.id && row.num('closed') == 0)
            .firstOrNull;
        kind = MessageKind.lease;
      } else {
        row = (await s.store.bills())
            .where((row) => row.id == result.row.id && row.num('balance') > 0)
            .firstOrNull;
        kind = MessageKind.bill;
      }
      if (!mounted) return;
      if (row == null) {
        _show(const _Answer('Tagihan atau sewa ini sudah ditutup.'));
        return;
      }
      if (kind == MessageKind.bill) _focusedBill = row.id;
      final draft = switch (result.tone) {
        DraftTone.warm => null,
        DraftTone.short =>
          "Halo Kak ${row.str('tenant')}, sisa tagihan ${rupiah(row.num('balance'))}. Mohon konfirmasi pembayaran. Terima kasih.",
        DraftTone.formal =>
          "Yth. ${row.str('tenant')}, kami mengingatkan sisa tagihan ${rupiah(row.num('balance'))} dengan jatuh tempo ${dateLabel(row.str('due'))}. Mohon konfirmasi pembayaran. Terima kasih.",
      };
      await messageForm(context, s, row, kind, draft: draft);
    } catch (error) {
      _show(_Answer(describeError(error)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Asisten Kosman'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Menu Asisten',
            enabled: !_busy,
            onSelected: (value) {
              if (value == 'privacy') {
                go(context, const GroqSettingsPage());
              } else {
                _clearConversation();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'privacy',
                child: Text('Pengaturan privasi'),
              ),
              PopupMenuItem(value: 'clear', child: Text('Hapus percakapan')),
            ],
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Data Kos · Offline'),
                          selected: !_online,
                          onSelected: _busy ? null : (_) => _switchMode(false),
                        ),
                        ChoiceChip(
                          label: const Text('Chat Bebas · Online'),
                          selected: _online,
                          onSelected: _busy ? null : (_) => _switchMode(true),
                        ),
                      ],
                    ),
                    Text(
                      _online
                          ? 'Pesan di mode ini dikirim ke Groq.'
                          : 'Pertanyaan dan data tetap di HP.',
                      style: const TextStyle(color: subdued, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(16),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: _messages.length,
                  itemBuilder: (_, i) => _bubble(s, _messages[i]),
                ),
              ),
              if (_busy) const LinearProgressIndicator(),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!_online)
                        TextButton.icon(
                          onPressed: _busy ? null : _quickQuestions,
                          icon: const Icon(Icons.bolt_outlined),
                          label: const Text('Pertanyaan Cepat'),
                        ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _text,
                              minLines: 1,
                              maxLines: 3,
                              maxLength: 800,
                              decoration: InputDecoration(
                                hintText: _online
                                    ? 'Tanya apa saja…'
                                    : 'Tanya tentang kos…',
                                counterText: '',
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Kirim pertanyaan',
                            icon: const Icon(Icons.send_rounded, color: forest),
                            onPressed: _busy ? null : () => _send(_text.text),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bubble(Session s, _Answer a) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Align(
      alignment: a.user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: a.user ? sage : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!a.user)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  a.groq ? 'Groq' : 'Kosman',
                  style: const TextStyle(color: subdued, fontSize: 11),
                ),
              ),
            Text(a.text),
            if (a.page != null)
              TextButton(
                onPressed: () => go(context, a.page!),
                child: const Text('Buka laporan'),
              ),
            for (final result in a.rows.take(10)) _result(s, result),
            if (a.rows.length > 10)
              TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  useSafeArea: true,
                  isScrollControlled: true,
                  builder: (_) => FractionallySizedBox(
                    heightFactor: .82,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: a.rows.length,
                      itemBuilder: (_, i) => _result(s, a.rows[i]),
                    ),
                  ),
                ),
                child: const Text('Lihat semua hasil'),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _result(Session s, _Result result) {
    final row = result.row;
    if (result.kind == 'agenda') return agendaTile(context, row);
    if (result.kind != 'bill') {
      final (label, page) = switch (result.kind) {
        'lease' => (
          "${row.str('tenant')} · ${row.str('room')} · "
              "${remainingLabel(row.str('end'))} · ${dateLabel(row.str('end'))}",
          RentalPage(row.id),
        ),
        'visit' => (
          "Survei · ${row.str('name')} · ${dateLabel(row.str('visit'))}",
          ProspectPage(row.id),
        ),
        'tenant' => (
          "${row.str('name')} · ${row.str('room')}",
          TenantPage(row.id),
        ),
        'prospect' => (row.str('name'), ProspectPage(row.id)),
        'maintenance' => (
          "${row.str('title')} · ${row.str('status')}",
          MaintenanceDetail(row.id),
        ),
        _ => (
          "${row.str('property')} · ${row.str('name')}${result.kind == 'projected' ? ' · Perkiraan' : ''}",
          RoomPage(row.id),
        ),
      };
      return Wrap(
        children: [
          TextButton(onPressed: () => go(context, page), child: Text(label)),
          if (result.leaseReminder)
            TextButton(
              onPressed: _busy ? null : () => _draft(s, result),
              child: const Text('Siapkan WA'),
            ),
        ],
      );
    }
    final paid = row.num('balance') <= 0;
    final overdue = daysRemaining(row.str('due')) < 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 14),
        Text(
          "${row.str('tenant')} · ${row.str('room')} · ${rupiah(row.num(paid ? 'amount' : 'balance'))}",
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        Text(
          "${billPeriodLabel(row.str('period'))} · ${paid
              ? 'Lunas'
              : overdue
              ? 'Telat ${-daysRemaining(row.str('due'))} hari'
              : 'Tempo ${dateLabel(row.str('due'))}'}",
          style: const TextStyle(color: subdued, fontSize: 12),
        ),
        Wrap(
          spacing: 4,
          children: [
            TextButton(
              onPressed: _busy
                  ? null
                  : () {
                      _focusedBill = row.id;
                      go(context, BillPage(row.id));
                    },
              child: const Text('Detail tagihan'),
            ),
            if (result.payment)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => paymentForm(context, s, row, initial: 'partial'),
                child: const Text('Catat bayar'),
              ),
            if (!paid)
              TextButton(
                onPressed: _busy ? null : () => _draft(s, result),
                child: const Text('Siapkan WA'),
              ),
          ],
        ),
      ],
    );
  }
}

class _Answer {
  const _Answer(
    this.text, {
    this.user = false,
    this.groq = false,
    this.rows = const [],
    this.page,
  });
  final String text;
  final bool user, groq;
  final List<_Result> rows;
  final Widget? page;
}

class _Result {
  const _Result(
    this.row,
    this.kind, {
    this.tone = DraftTone.warm,
    this.payment = false,
    this.leaseReminder = false,
  });
  final Record row;
  final String kind;
  final DraftTone tone;
  final bool payment;
  final bool leaseReminder;
}

class GroqSettingsPage extends StatefulWidget {
  const GroqSettingsPage({super.key});

  @override
  State<GroqSettingsPage> createState() => _GroqSettingsPageState();
}

class _GroqSettingsPageState extends State<GroqSettingsPage> {
  final _keys = const GroqKeyStore();
  late Future<String?> stored = _keys.read();

  void reload() {
    if (mounted) setState(() => stored = _keys.read());
  }

  @override
  Widget build(BuildContext context) => AssistantScaffold(
    appBar: AppBar(title: const Text('Pengaturan Groq')),
    body: FutureBuilder(
      future: stored,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const Center(
            child: Text('Penyimpanan key tidak dapat dibuka.'),
          );
        }
        final present = snapshot.data != null;
        return PageList([
          Tile(
            Icons.key_outlined,
            'GPT-OSS 20B',
            subtitle: present
                ? 'API key tersimpan di perangkat'
                : 'API key belum ditambahkan',
          ),
          const Text(
            'Buat API key di console.groq.com/keys. Chat Bebas membutuhkan internet.',
          ),
          const Text(
            'Data Kos dan riwayat offline diproses di HP. Groq hanya memproses '
            'pesan yang kamu kirim lewat Chat Bebas. Untuk mengatur penyimpanan '
            'isi chat di Groq, buka Data Controls di console.groq.com.',
          ),
          FilledButton(
            onPressed: () async {
              await openForm(
                context,
                'API key Groq',
                [const Field('key', 'API key baru', kind: FieldKind.secret)],
                (v) => _keys.save(v['key']),
                button: 'Simpan API key',
              );
              reload();
            },
            child: Text(present ? 'Ganti API key' : 'Tambahkan API key'),
          ),
          if (present)
            OutlinedButton(
              onPressed: () async {
                if (await confirm(
                  context,
                  'Hapus API key?',
                  'Untuk chat umum, masukkan key baru setelah menghapus.',
                  'Hapus key',
                )) {
                  try {
                    await _keys.remove();
                    reload();
                  } catch (error) {
                    if (mounted) toast(this.context, describeError(error));
                  }
                }
              },
              child: const Text('Hapus API key'),
            ),
        ]);
      },
    ),
  );
}
