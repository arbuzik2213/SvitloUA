import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'models.dart';
import 'places.dart';
import 'i18n.dart';

/// Одне заплановане нагадування.
class Reminder {
  final int id;
  final int at; // Unix, коли показати
  final String title;
  final String body;
  const Reminder(this.id, this.at, this.title, this.body);
}

/// Що і коли нагадати в найближчі 2 доби: за кожну хвилину з [leads]
/// до відключення (0 — у момент відключення) і, якщо [whenBack], коли
/// світло мають увімкнути. iOS тримає не більше 64 нагадувань — беремо найближчі.
List<Reminder> planReminders(
  List<(Place, RegionSchedule)> items, {
  required int now,
  required Set<int> leads,
  required bool whenBack,
  int limit = 60,
}) {
  final out = <Reminder>[];
  for (final (place, s) in items) {
    final q = place.address?.queue;
    if (q == null || !s.queueNames.containsKey(q)) continue;
    final queue = tr('черга {0}', [queueShort(q)]);
    for (final iv in s.intervalsFor(q)) {
      if (iv.power != Power.off || iv.start > now + 2 * 86400) continue;
      final until =
          tr('без світла до {0} ({1})', [kyivTime(iv.end), formatDuration(iv.end - iv.start)]);
      for (final lead in leads) {
        final at = iv.start - lead * 60;
        if (at <= now) continue;
        out.add(lead == 0
            ? Reminder(0, at, tr('{0}: вимикають світло', [place.name]),
                tr('Зараз за графіком · {0} · {1}', [queue, until]))
            : Reminder(
                0,
                at,
                tr('{0}: через {1} вимкнуть світло', [place.name, _leadText(lead)]),
                tr('О {0} · {1} · {2}', [kyivTime(iv.start), queue, until])));
      }
      if (whenBack && iv.end > now && iv.end < now + 2 * 86400) {
        out.add(Reminder(0, iv.end, tr('{0}: світло мають увімкнути', [place.name]),
            tr('{0} · за графіком о {1}', [queue, kyivTime(iv.end)])));
      }
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return [
    for (var i = 0; i < out.length && i < limit; i++)
      Reminder(1000 + i, out[i].at, out[i].title, out[i].body),
  ];
}

String _leadText(int minutes) => minutes == 60 ? tr('1 годину') : tr('{0} хв', [minutes]);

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
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    final ok = await android?.requestNotificationsPermission() ??
        await ios?.requestPermissions(alert: true, sound: true, badge: false);
    return ok ?? false;
  }

  static final _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'outages',
      tr('Відключення світла'),
      channelDescription: tr('Нагадування перед відключенням за графіком'),
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
  );

  /// Скасовує старі й планує нові нагадування для всіх графіків.
  Future<void> reschedule(List<(Place, RegionSchedule)> items) async {
    if (!supported) return;
    try {
      await _reschedule(items);
    } catch (e) {
      // Нагадування — не головне: збій плагіна не має ламати екран.
      debugPrint('reminders: $e');
    }
  }

  Future<void> _reschedule(List<(Place, RegionSchedule)> items) async {
    final s = Settings.instance;
    await _init();
    await _plugin.cancelAll();
    if (!s.remind) return;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    for (final r in planReminders(items,
        now: now, leads: s.leads, whenBack: s.remindBack)) {
      try {
        await _plugin.zonedSchedule(
          id: r.id,
          scheduledDate:
              tz.TZDateTime.fromMillisecondsSinceEpoch(tz.UTC, r.at * 1000),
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
