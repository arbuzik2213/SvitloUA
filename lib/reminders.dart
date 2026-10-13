import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'models.dart';
import 'places.dart';

/// Одне заплановане нагадування.
class Reminder {
  final int id;
  final int at; // Unix, коли показати
  final String title;
  final String body;
  const Reminder(this.id, this.at, this.title, this.body);
}

/// Що і коли нагадати: за [leadMinutes] до кожного відключення в найближчі
/// 2 доби і (якщо [whenBack]) у момент, коли світло мають повернути.
/// iOS тримає не більше 64 нагадувань — беремо найближчі.
List<Reminder> planReminders(
  List<(Place, RegionSchedule)> items, {
  required int now,
  required int leadMinutes,
  required bool whenBack,
  int limit = 60,
}) {
  final out = <Reminder>[];
  for (final (place, s) in items) {
    final q = place.address?.queue;
    if (q == null || !s.queueNames.containsKey(q)) continue;
    for (final iv in s.intervalsFor(q)) {
      if (iv.power != Power.off) continue;
      final remindAt = iv.start - leadMinutes * 60;
      if (iv.start > now + 2 * 86400) continue;
      if (remindAt > now) {
        out.add(Reminder(
          0,
          remindAt,
          '${place.name}: о ${kyivTime(iv.start)} вимкнуть світло',
          'Черга ${queueShort(q)} · без світла ${formatDuration(iv.end - iv.start)}, '
              'до ${kyivTime(iv.end)}',
        ));
      }
      if (whenBack && iv.end > now && iv.end < now + 2 * 86400) {
        out.add(Reminder(
          0,
          iv.end,
          '${place.name}: світло мають увімкнути',
          'Черга ${queueShort(q)} · за графіком о ${kyivTime(iv.end)}',
        ));
      }
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return [
    for (var i = 0; i < out.length && i < limit; i++)
      Reminder(1000 + i, out[i].at, out[i].title, out[i].body),
  ];
}

/// Планує локальні нагадування на телефоні (без сервера).
class Reminders {
  Reminders._();
  static final instance = Reminders._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _init() async {
    if (_ready || !supported) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  /// Запитує дозвіл на сповіщення. true — дозволено.
  Future<bool> requestPermission() async {
    if (!supported) return false;
    await _init();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final ios = _plugin
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    final ok = await android?.requestNotificationsPermission() ??
        await ios?.requestPermissions(alert: true, sound: true, badge: false);
    return ok ?? false;
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'outages',
      'Відключення світла',
      channelDescription: 'Нагадування перед відключенням за графіком',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
  );

  /// Скасовує старі й планує нові нагадування для всіх графіків.
  Future<void> reschedule(List<(Place, RegionSchedule)> items) async {
    if (!supported) return;
    final s = Settings.instance;
    await _init();
    await _plugin.cancelAll();
    if (!s.remind) return;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    for (final r in planReminders(items,
        now: now, leadMinutes: s.leadMinutes, whenBack: s.remindBack)) {
      try {
        await _plugin.zonedSchedule(
          id: r.id,
          scheduledDate: tz.TZDateTime.fromMillisecondsSinceEpoch(tz.UTC, r.at * 1000),
          notificationDetails: _details,
          // Неточний будильник: не потребує окремого дозволу на Android 14+,
          // зсув — до кількох хвилин.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: r.title,
          body: r.body,
        );
      } catch (e) {
        debugPrint('reminder ${r.id}: $e');
      }
    }
  }
}
