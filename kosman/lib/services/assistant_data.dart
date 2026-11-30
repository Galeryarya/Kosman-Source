import '../data/models.dart';
import '../data/store.dart';

enum Topic {
  today,
  agenda,
  unpaid,
  overdue,
  due,
  paid,
  lease,
  expired,
  leaseDraft,
  survey,
  rooms,
  occupancy,
  tenants,
  prospects,
  maintenance,
  cash,
  deposit,
  reports,
  draft,
  payment,
  general,
}

String chatWords(String input) => input
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim()
    .replaceAll(RegExp(r'\s+'), ' ');

bool hasPhrase(String words, String phrase) {
  final key = chatWords(phrase);
  return key.isNotEmpty && ' $words '.contains(' $key ');
}

bool _matches(String input, String pattern) => RegExp(pattern).hasMatch(input);

bool usesContext(String text) => _matches(
  text,
  r'\b(dia|yang tadi)\b|^(pendekin|persingkat|pendekkan|buat lebih|yang lebih)\b',
);

Topic chooseTopic(String text, {bool focused = false}) {
  final t = chatWords(text);
  if (_matches(t, r'\b(catat|input|rekam)\b.*\b(bayar|pembayaran|lunas)\b')) {
    return Topic.payment;
  }
  if (_matches(t, r'\b(saran|rekomendasi|tips|ide)\b') &&
      !_matches(
        t,
        r'hari ini.*(perlu|urus)|urus hari ini|prioritas|perlu tindakan',
      )) {
    return Topic.general;
  }
  if (_matches(t, r'\b(wa|whatsapp|draf|ingetin|ingatkan)\b') ||
      (focused &&
          _matches(
            t,
            r'\b(pendekin|persingkat|lebih singkat|lebih ramah|lebih sopan|lebih formal)\b',
          ))) {
    return _matches(t, r'\b(sewa|kontrak)\b') ? Topic.leaseDraft : Topic.draft;
  }
  if (_matches(
    t,
    r'(belum|blm|blom) jatuh tempo (juga|jg)|semua (yang |yg )?(masih )?(ada )?sisa',
  )) {
    return Topic.unpaid;
  }
  if (_matches(t, r'\b(tagihan lunas|tagihan yang sudah lunas)\b')) {
    return Topic.paid;
  }
  if (_matches(
    t,
    r'\b(sewa|kontrak)\b.*\b(lewat masa berlaku|kedaluwarsa)\b',
  )) {
    return Topic.expired;
  }
  if (_matches(t, r'\b(agenda|jadwal)\b.*\b(masuk|checkout)\b')) {
    return Topic.agenda;
  }
  if (_matches(
    t,
    r'\b(agenda|jadwal)\b.*\b(besok|lusa|hari ini|hari ke depan)\b',
  )) {
    return Topic.agenda;
  }
  if (_matches(t, r'\b(okupansi|keterisian)\b')) return Topic.occupancy;
  if (_matches(t, r'\bcalon penghuni\b') &&
      !_matches(t, r'\b(survei|survey)\b')) {
    return Topic.prospects;
  }
  if (_matches(t, r'\bpenghuni aktif\b')) return Topic.tenants;
  if (_matches(t, r'\b(perawatan|pemeliharaan|perbaikan)\b')) {
    return Topic.maintenance;
  }
  if (_matches(t, r'\bdeposit\b')) return Topic.deposit;
  if (_matches(t, r'\b(kas|pemasukan|pengeluaran) bulan ini\b')) {
    return Topic.cash;
  }
  if (_matches(t, r'\blaporan keuangan\b')) return Topic.reports;
  if (_matches(
    t,
    r'\b(nunggak|nunggk|menunggak|tunggakan|telat|terlambat)\b|udah lewat|sudah lewat',
  )) {
    return Topic.overdue;
  }
  if (_matches(
    t,
    r'kamar.*(kosong|tersedia|lowong)|(kosong|tersedia|lowong).*kamar',
  )) {
    return Topic.rooms;
  }
  if (_matches(
    t,
    r'(sewa|kontrak).*(habis|akhir|berakhir)|(akhir|habis).*sewa',
  )) {
    return Topic.lease;
  }
  if (_matches(t, r'\b(survei|survey)\b')) return Topic.survey;
  if (_matches(t, r'jatuh tempo') &&
      !_matches(t, r'(belum|blm|blom) jatuh tempo')) {
    return Topic.due;
  }
  if (_matches(
    t,
    r'(belum|blm|blom) (bayar|lunas)|tagihan|kurang bayar|sisa bayar|uang kos',
  )) {
    return Topic.unpaid;
  }
  if (_matches(
    t,
    r'agenda|jadwal|perlu tindakan|urus dulu|apa.*hari ini|hari ini.*(ada apa|perlu|urus)',
  )) {
    return Topic.today;
  }
  if (focused && usesContext(t)) return Topic.unpaid;
  return Topic.general;
}

String? requestedDay(String raw, String now) {
  final iso = RegExp(r'\b\d{4}-\d{2}-\d{2}\b').firstMatch(raw)?.group(0);
  if (iso != null && validDay(iso)) return iso;
  final words = chatWords(raw);
  if (hasPhrase(words, 'hari ini')) return now;
  if (hasPhrase(words, 'besok')) return addDays(now, 1);
  if (hasPhrase(words, 'lusa')) return addDays(now, 2);
  return null;
}

String followingMonth(String now) {
  final date = DateTime.parse(now);
  return day(DateTime(date.year, date.month + 1)).substring(0, 7);
}

List<Record> filterBills(
  List<Record> bills,
  Topic topic,
  String raw,
  String now, {
  int? dueWithin,
}) {
  final words = chatWords(raw);
  final date = requestedDay(raw, now);
  return bills.where((row) {
    if (topic == Topic.paid) {
      return row.num('balance') == 0 &&
          row.str('period').startsWith(now.substring(0, 7));
    }
    if (row.num('balance') <= 0) return false;
    final due = row.str('due');
    if (dueWithin != null) {
      return due.compareTo(now) >= 0 &&
          due.compareTo(addDays(now, dueWithin)) <= 0;
    }
    if (topic == Topic.overdue && due.compareTo(now) >= 0) return false;
    if (topic == Topic.due &&
        (date == null ? due.compareTo(now) < 0 : date != due)) {
      return false;
    }
    if (hasPhrase(words, 'bulan ini') &&
        !row.str('period').startsWith(now.substring(0, 7))) {
      return false;
    }
    if (hasPhrase(words, 'bulan depan') &&
        !row.str('period').startsWith(followingMonth(now))) {
      return false;
    }
    return true;
  }).toList();
}

Future<List<Record>> upcomingAgenda(
  Store store,
  String start,
  int days, {
  String? property,
  String? kind,
}) async {
  final end = addDays(start, days);
  final rows = <Record>[];
  for (
    var month = start.substring(0, 7);
    month.compareTo(end.substring(0, 7)) <= 0;
    month = followingMonth('$month-01')
  ) {
    rows.addAll(
      (await store.calendarEntries(month, property: property)).where((row) {
        final date = row.str('date');
        return date.compareTo(start) >= 0 &&
            date.compareTo(end) <= 0 &&
            (kind == null || row.str('kind') == kind) &&
            (kind != 'Checkout' || row.str('detail') == 'Terjadwal');
      }),
    );
  }
  return rows;
}

class TodayActions {
  const TodayActions(this.overdue, this.leases, this.visits);
  final List<Record> overdue, leases, visits;
}

Future<TodayActions> todayActions(
  Store store, {
  String? property,
  String? now,
}) async {
  final current = now ?? today();
  final overdue = filterBills(
    await store.bills(property: property),
    Topic.overdue,
    '',
    current,
  );
  final leases = (await store.rentals()).where((row) {
    if (row.num('closed') != 0 ||
        row.num('property_archived') != 0 ||
        row.num('room_archived') != 0 ||
        row.str('start').compareTo(current) > 0 ||
        (property != null && row.str('property_id') != property)) {
      return false;
    }
    final days = daysRemaining(row.str('end'), current);
    return days >= 0 && days <= 3;
  }).toList();
  final visits = (await store.prospects(property: property))
      .where(
        (row) => row.str('status') == 'open' && row.str('visit') == current,
      )
      .toList();
  return TodayActions(overdue, leases, visits);
}

// A best-effort local guard for common identifiers in free-form questions.
bool resemblesPrivateInput(String text, Iterable<String> knownNames) {
  if (RegExp(
    r'(?:\d[ .+-]?){7,}|[\w.+-]+@[\w.-]+\.[a-z]{2,}|\bgsk_',
    caseSensitive: false,
  ).hasMatch(text)) {
    return true;
  }
  final words = chatWords(text);
  return knownNames.any((name) {
    final first =
        chatWords(name)
            .split(' ')
            .where((word) => !const {'kos', 'kost', 'kamar'}.contains(word))
            .firstOrNull ??
        '';
    return hasPhrase(words, name) ||
        (first.length >= 3 && hasPhrase(words, first));
  });
}
