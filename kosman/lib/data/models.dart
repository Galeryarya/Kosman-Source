import 'dart:typed_data';
import 'package:intl/intl.dart';

typedef Record = Map<String, Object?>;

enum RentalChange { extend, move, checkout }

class KosmanError implements Exception {
  const KosmanError(this.message);
  final String message;
  @override
  String toString() => message;
}

class AttachmentInput {
  const AttachmentInput(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

String day(DateTime value) => DateFormat('yyyy-MM-dd').format(value);
String today() => day(DateTime.now());
String monthNow() => today().substring(0, 7);
String stamp() => DateTime.now().toUtc().toIso8601String();
String rupiah(int amount) =>
    'Rp ${NumberFormat.decimalPattern('id_ID').format(amount)}';
String dateLabel(String iso) {
  final value = DateTime.tryParse(iso);
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  return value == null
      ? iso
      : '${value.day} ${months[value.month - 1]} ${value.year}';
}

bool validDay(String value) {
  final parsed = DateTime.tryParse(value);
  return parsed != null && value == day(parsed);
}

extension RecordValues on Record {
  String str(String key) => this[key]?.toString() ?? '';
  int num(String key) => (this[key] as int?) ?? 0;
  String get id => str('id');
}

class CashSummary {
  const CashSummary({
    required this.received,
    required this.otherIncome,
    required this.spent,
    required this.deposits,
    required this.refunds,
    required this.recognized,
  });
  final int received;
  final int otherIncome;
  final int spent;
  final int deposits;
  final int refunds;
  final int recognized;
  int get income => received + otherIncome;
  int get netCash => income + deposits - spent - refunds;
  int get profit => recognized + otherIncome - spent;
}

/// Dates represent local calendar days, independent of daylight-saving offsets.
int daysRemaining(String end, [String? from]) {
  final a = DateTime.parse(from ?? today());
  final b = DateTime.parse(end);
  return DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

String endAfterMonths(String start, int months) {
  if (!validDay(start) || months <= 0) {
    throw const KosmanError('Durasi sewa tidak valid.');
  }
  final date = DateTime.parse(start);
  final last = DateTime(date.year, date.month + months + 1, 0);
  return day(
    date.day > last.day
        ? last
        : DateTime(date.year, date.month + months, date.day - 1),
  );
}

String nextDay(String date) {
  final d = DateTime.parse(date);
  return day(DateTime(d.year, d.month, d.day + 1));
}

String remainingLabel(String end, [String? from]) {
  final count = daysRemaining(end, from);
  if (count == 0) return 'Berakhir hari ini';
  if (count < 0) return 'Lewat ${-count} hari';
  return '$count hari lagi';
}

enum PayChoice { unpaid, partial, full }

const paymentMethods = {
  'Tunai': 'Tunai',
  'Transfer': 'Transfer',
  'Lainnya': 'Lainnya',
};

enum LeaseUnit {
  monthly('Bulanan', 'bulan'),
  daily('Harian', 'hari'),
  weekly('Mingguan', 'minggu'),
  custom('Custom', 'periode');

  const LeaseUnit(this.label, this.suffix);
  final String label;
  final String suffix;
}

LeaseUnit leaseUnit(String value) =>
    LeaseUnit.values.where((unit) => unit.name == value).firstOrNull ??
    LeaseUnit.monthly;

String addDays(String date, int days) {
  final d = DateTime.parse(date);
  return day(DateTime(d.year, d.month, d.day + days));
}

String leaseEnd(String start, LeaseUnit unit, int count) {
  if (!validDay(start) || count < 1 || count > 3660) {
    throw const KosmanError('Isi durasi antara 1 dan 3660 satuan.');
  }
  return switch (unit) {
    LeaseUnit.monthly => endAfterMonths(start, count),
    LeaseUnit.weekly => addDays(start, count * 7 - 1),
    LeaseUnit.daily || LeaseUnit.custom => addDays(start, count - 1),
  };
}

int roomRate(Record room, LeaseUnit unit) => switch (unit) {
  LeaseUnit.monthly =>
    room['monthly_rate'] == null ? room.num('rent') : room.num('monthly_rate'),
  LeaseUnit.daily => room.num('daily_rate'),
  LeaseUnit.weekly => room.num('weekly_rate'),
  LeaseUnit.custom => 0,
};

String roomRatesLabel(Record room) {
  final labels = [
    for (final unit in [LeaseUnit.monthly, LeaseUnit.daily, LeaseUnit.weekly])
      if (roomRate(room, unit) > 0)
        '${rupiah(roomRate(room, unit))}/${unit.suffix}',
  ];
  return labels.join(' · ');
}

int leasePrice(LeaseUnit unit, int rate, String from, String to) {
  final count = daysRemaining(to, from) + 1;
  if (count <= 0) {
    throw const KosmanError('Tanggal akhir mendahului tanggal mulai.');
  }
  if (unit == LeaseUnit.weekly && count % 7 != 0) {
    throw const KosmanError(
      'Periode mingguan harus kelipatan 7 hari. Pilih Custom untuk durasi lain.',
    );
  }
  return rate *
      switch (unit) {
        LeaseUnit.daily => count,
        LeaseUnit.weekly => count ~/ 7,
        LeaseUnit.monthly || LeaseUnit.custom => 1,
      };
}

(String, String) billPeriodBounds(String period) {
  final parts = period.split('/');
  if (parts.length == 2 &&
      validDay(parts[0]) &&
      validDay(parts[1]) &&
      parts[0].compareTo(parts[1]) <= 0) {
    return (parts[0], parts[1]);
  }
  if (parts.length == 1 && validDay('$period-01')) {
    final start = DateTime.parse('$period-01');
    return ('$period-01', day(DateTime(start.year, start.month + 1, 0)));
  }
  throw const KosmanError('Periode tagihan tidak valid.');
}

String billPeriodLabel(String period) {
  if (!period.contains('/')) return period;
  final (start, end) = billPeriodBounds(period);
  return '${dateLabel(start)} – ${dateLabel(end)}';
}
