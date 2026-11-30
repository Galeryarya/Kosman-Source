import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as zone_data;
import 'package:timezone/timezone.dart' as tz;
import '../data/models.dart';
import '../data/store.dart';

class Reminder {
  const Reminder(
    this.title,
    this.detail,
    this.bucket,
    this.target, {
    this.record,
  });
  final String title, detail, bucket, target;
  final Record? record;
  String get tenantId => record?.str('tenant_id') ?? '';
}

Future<List<Reminder>> reminders(Store store, [DateTime? date]) async {
  final current = day(date ?? DateTime.now());
  final bills = (await store.bills()).where(
    (r) => r.num('balance') > 0 && daysRemaining(r.str('due'), current) <= 7,
  );
  final rentals = (await store.rentals()).where(
    (r) =>
        r.num('closed') == 0 &&
        r.num('property_archived') == 0 &&
        r.num('room_archived') == 0 &&
        r.str('start').compareTo(current) <= 0 &&
        daysRemaining(r.str('end'), current) <= 7,
  );
  final repairs = (await store.maintenance()).where(
    (r) => r.str('status') != 'Selesai' && r.str('priority') == 'Tinggi',
  );
  final visits = (await store.prospects()).where((r) {
    if (r.str('status') != 'open' || !validDay(r.str('visit'))) return false;
    final offset = daysRemaining(r.str('visit'), current);
    return offset >= 0 && offset <= 3;
  });
  return [
    for (final r in visits)
      Reminder(
        'Jadwal survei',
        "${r.str('name')} · ${dateLabel(r.str('visit'))}",
        'Survei',
        r.id,
        record: r,
      ),
    for (final r in bills)
      Reminder(
        daysRemaining(r.str('due'), current) < 0
            ? 'Tagihan menunggak'
            : daysRemaining(r.str('due'), current) == 0
            ? 'Tagihan jatuh tempo hari ini'
            : 'Tagihan akan jatuh tempo',
        "${r.str('tenant')} · ${r.str('room')} · ${rupiah(r.num('balance'))} · ${dateLabel(r.str('due'))}",
        'Tagihan',
        r.id,
        record: r,
      ),
    for (final r in rentals)
      Reminder(
        daysRemaining(r.str('end'), current) < 0
            ? 'Masa sewa sudah berakhir'
            : 'Masa sewa akan berakhir',
        "${r.str('tenant')} · ${r.str('room')} · ${remainingLabel(r.str('end'), current)}",
        'Penyewaan',
        r.id,
        record: r,
      ),
    for (final r in repairs)
      Reminder(
        r.str('title'),
        "${r.str('property')} · ${r.str('room')}",
        'Pemeliharaan',
        r.id,
        record: r,
      ),
  ];
}

class ScheduledReminder {
  const ScheduledReminder(this.day, this.targets);
  final String day;
  final Set<String> targets;
  String get payload {
    if (targets.length != 1 || targets.single == 'reminders') {
      return 'reminders';
    }
    return targets.single.startsWith('prospect:')
        ? targets.single
        : 'tenant:${targets.single}';
  }
}

/// One Android notification per calendar date, so multiple properties do not
/// multiply alerts. Counts are in-app; lock-screen content is generic.
Future<List<ScheduledReminder>> reminderSchedule(
  Store store, {
  required String current,
  required Set<int> leadDays,
}) async {
  final events = <String, Set<String>>{};
  void add(String when, String target) {
    if (when.compareTo(current) < 0) return;
    (events[when] ??= <String>{}).add(target);
  }

  void deadline(String end, String target, Set<int> leads, [String? start]) {
    final value = DateTime.parse(end);
    for (final offset in leads) {
      final when = day(DateTime(value.year, value.month, value.day - offset));
      if (start == null || when.compareTo(start) >= 0) add(when, target);
    }
    add(nextDay(end), target);
    if (end.compareTo(current) < 0) add(current, target);
  }

  for (final lease in await store.rentals()) {
    if (lease.num('closed') == 0 &&
        lease.num('property_archived') == 0 &&
        lease.num('room_archived') == 0) {
      deadline(
        lease.str('end'),
        lease.str('tenant_id'),
        leadDays,
        lease.str('start'),
      );
    }
  }
  for (final bill in await store.bills()) {
    if (bill.num('balance') > 0) {
      deadline(bill.str('due'), bill.str('tenant_id'), leadDays);
    }
  }
  for (final lead in await store.prospects()) {
    final visit = lead.str('visit');
    if (lead.str('status') != 'open' ||
        !validDay(visit) ||
        visit.compareTo(current) < 0) {
      continue;
    }
    add(addDays(visit, -1), 'prospect:${lead.id}');
    add(visit, 'prospect:${lead.id}');
  }
  if ((await store.maintenance()).any(
    (r) => r.str('status') != 'Selesai' && r.str('priority') == 'Tinggi',
  )) {
    add(current, 'reminders');
  }
  final ordered = events.keys.toList()..sort();
  return [
    for (final date in ordered.take(400))
      ScheduledReminder(date, events[date]!),
  ];
}

Future<Set<int>> reminderLeadDays(Store store) async {
  final raw = await store.setting('reminder_lead_days', '7,3,1,0');
  return raw
      .split(',')
      .map(int.tryParse)
      .whereType<int>()
      .where((x) => [7, 3, 1, 0].contains(x))
      .toSet();
}

class DeviceReminders {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final target = ValueNotifier<String?>(null);
  var _ready = false;
  Future<void> initialize() async {
    zone_data.initializeTimeZones();
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
      ),
      onDidReceiveNotificationResponse: (response) =>
          target.value = response.payload ?? 'reminders',
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      target.value = launch?.notificationResponse?.payload ?? 'reminders';
    }
    _ready = true;
  }

  Future<bool> permission() async =>
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission() ??
      false;
  Future<void> refresh(Store store) async {
    if (!_ready) return;
    // The previous version used 7301–7307.
    for (final notification in await _plugin.pendingNotificationRequests()) {
      if (notification.id >= 7300 && notification.id < 7800) {
        await _plugin.cancel(notification.id);
      }
    }
    if (await store.setting('reminders') != 'yes') return;
    final location = tz.getLocation(
      await store.setting('zone', 'Asia/Jakarta'),
    );
    final now = tz.TZDateTime.now(location);
    final cutoff = tz.TZDateTime(location, now.year, now.month, now.day, 8);
    final first = now.isBefore(cutoff) ? day(now) : nextDay(day(now));
    final schedule = await reminderSchedule(
      store,
      current: first,
      leadDays: await reminderLeadDays(store),
    );
    for (var i = 0; i < schedule.length; i++) {
      final item = schedule[i];
      final d = DateTime.parse(item.day);
      final at = tz.TZDateTime(location, d.year, d.month, d.day, 8);
      await _plugin.zonedSchedule(
        7310 + i,
        'Pengingat Kosman',
        'Ada agenda atau tenggat yang perlu diperiksa. Buka Kosman untuk melihat detail.',
        at,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'kosman_reminders',
            'Pengingat Kosman',
            channelDescription: 'Jatuh tempo, akhir sewa, dan pemeliharaan',
            importance: Importance.defaultImportance,
            visibility: NotificationVisibility.private,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: item.payload == 'tenant:reminders'
            ? 'reminders'
            : item.payload,
      );
    }
  }
}
