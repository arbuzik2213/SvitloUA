import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'models.dart';
import 'sources/common.dart';
import 'places.dart';
import 'i18n.dart';

/// Одне заплановане нагадування.
class Reminder {
  final int id;
  final int at; // Unix, коли показати
  final String title;
  final String body;

  /// Місце й черга: «Дім · черга 3.1» (підзаголовок).
  final String subtitle;

  /// Розгорнутий текст: що ще сьогодні за графіком.
  final String details;

  /// Для групування сповіщень одного місця.
  final String group;

  /// Момент, до якого показувати зворотний відлік (початок відключення).
  final int? countdownTo;

  /// Коли сповіщення вже неактуальне і його можна прибрати.
  final int? expiresAt;

  /// Світло повертається (інший канал і значок).
  final bool back;

  const Reminder(
    this.id,
    this.at,
    this.title,
    this.body, {
    this.subtitle = '',
    this.details = '',
    this.group = '',
    this.countdownTo,
    this.expiresAt,
    this.back = false,
  });

  Reminder withId(int id) => Reminder(id, at, title, body,
      subtitle: subtitle,
      details: details,
      group: group,
      countdownTo: countdownTo,
      expiresAt: expiresAt,
      back: back);
}

String _range(PowerInterval iv) => '${kyivTime(iv.start)}–${kyivTime(iv.end)}';

/// «Далі сьогодні: 22:00–24:00» / «Більше сьогодні не вимикають».
String _later(List<PowerInterval> offs, int after) {
  final day = kyivToday(after);
  final rest = offs.where((o) => o.start >= after && o.start < day + 86400).toList();
  return rest.isEmpty
      ? tr('Більше сьогодні за графіком не вимикають.')
      : tr('Далі сьогодні: {0}', [rest.map(_range).join(', ')]);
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
    final sub = '${place.name} · ${tr('черга {0}', [queueShort(q)])}';
    final offs = s.intervalsFor(q).where((iv) => iv.power == Power.off).toList();
    // Кінець останнього опублікованого дня: відключення, що триває до нього,
    // не «закінчується» — просто графіка далі ще немає.
    final days = s.sortedDays.where((d) => s.days[d]![q] != null).toList();
    final scheduleEnd = days.isEmpty ? null : days.last + 86400;
    for (final iv in offs) {
      if (iv.start > now + 2 * 86400) continue;
      final long = tr('{0} без світла', [formatDuration(iv.end - iv.start)]);
      for (final lead in leads) {
        final at = iv.start - lead * 60;
        if (at <= now) continue;
        out.add(lead == 0
            ? Reminder(0, at, tr('🔌 {0}: вимикають світло', [place.name]),
                tr('До {0} · {1}', [kyivTime(iv.end), long]),
                subtitle: sub,
                details: '${tr('До {0} · {1}', [kyivTime(iv.end), long])}\n${_later(offs, iv.end)}',
                group: place.id,
                expiresAt: iv.end)
            : Reminder(
                0,
                at,
                tr('⏳ {0}: через {1} вимкнуть світло', [place.name, _leadText(lead)]),
                '${_range(iv)} · $long',
                subtitle: sub,
                details: '${_range(iv)} · $long\n${tr('Встигніть зарядити телефон і павербанк.')}',
                group: place.id,
                countdownTo: iv.start,
                expiresAt: iv.start));
      }
      if (whenBack &&
          iv.end > now &&
          iv.end < now + 2 * 86400 &&
          (scheduleEnd == null || iv.end < scheduleEnd)) {
        out.add(Reminder(0, iv.end, tr('💡 {0}: світло мають увімкнути', [place.name]),
            tr('За графіком о {0}', [kyivTime(iv.end)]),
            subtitle: sub,
            details: '${tr('За графіком о {0}', [kyivTime(iv.end)])}\n${_later(offs, iv.end)}',
            group: place.id,
            back: true));
      }
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return [
    for (var i = 0; i < out.length && i < limit; i++) out[i].withId(1000 + i),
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

  /// Вигляд сповіщення: значок-блискавка в кольорі теми, підзаголовок
  /// з місцем, розгорнутий текст, групування за місцем і зворотний відлік
  /// до відключення (Android).
  static NotificationDetails _details(Reminder r) {
    final accent = Settings.instance.accent.day;
    return NotificationDetails(
      android: AndroidNotificationDetails(
        r.back ? 'power_back' : 'outages',
        r.back ? tr('Світло повертається') : tr('Відключення світла'),
        channelDescription: r.back
            ? tr('Коли за графіком мають увімкнути світло')
            : tr('Нагадування перед відключенням за графіком'),
        importance: r.back ? Importance.defaultImportance : Importance.high,
        priority: r.back ? Priority.defaultPriority : Priority.high,
        icon: r.back ? 'ic_stat_bulb' : 'ic_stat_bolt',
        color: accent,
        subText: r.subtitle,
        styleInformation: BigTextStyleInformation(r.details.isEmpty ? r.body : r.details),
        groupKey: 'svitlo.${r.group}',
        category: AndroidNotificationCategory.reminder,
        when: r.countdownTo == null ? null : r.countdownTo! * 1000,
        usesChronometer: r.countdownTo != null,
        chronometerCountDown: r.countdownTo != null,
        showWhen: true,
        timeoutAfter: r.expiresAt == null ? null : (r.expiresAt! - r.at) * 1000,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        subtitle: r.subtitle,
        threadIdentifier: r.group,
      ),
    );
  }

  /// Сповіщення про екстрені відключення: одне на кожну нову подію для
  /// місця (той самий текст повторно не надсилаємо).
  /// [hidden] — користувач закрив повідомлення («світло є»): нового
  /// сповіщення не надсилаємо.
  Future<void> alertEmergencies(List<(Place, String?, bool)> items) async {
    if (!supported) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final (place, text, hidden) in items) {
        final key = 'emergency_seen_${place.id}';
        if (text == null) {
          // Було екстрене, тепер немає — повідомляємо, що скінчилось.
          final was = prefs.getString(key);
          await prefs.remove(key);
          if (was != null && Settings.instance.emergencyAlerts) {
            await _init();
            await _plugin.show(
              id: 500 + (place.id.hashCode & 0xFF),
              title: tr('✅ {0}: екстрені відключення скінчились', [place.name]),
              body: tr('Знову діє звичайний графік.'),
              notificationDetails: NotificationDetails(
                android: AndroidNotificationDetails(
                  'emergency',
                  tr('Екстрені відключення'),
                  channelDescription: tr('Коли графіки скасовують через аварію чи дефіцит'),
                  importance: Importance.high,
                  priority: Priority.high,
                  icon: 'ic_stat_bulb',
                  color: Settings.instance.accent.day,
                ),
                iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true, threadIdentifier: place.id),
              ),
            );
          }
          continue;
        }
        final sig = text.hashCode.toString();
        if (prefs.getString(key) == sig) continue;
        await prefs.setString(key, sig);
        if (hidden || !Settings.instance.emergencyAlerts) continue;
        await _init();
        final q = place.address?.queue;
        await _plugin.show(
          id: 500 + (place.id.hashCode & 0xFF),
          title: tr('⚠️ {0}: екстрені відключення', [place.name]),
          body: text,
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              'emergency',
              tr('Екстрені відключення'),
              channelDescription: tr('Коли графіки скасовують через аварію чи дефіцит'),
              importance: Importance.max,
              priority: Priority.max,
              icon: 'ic_stat_bolt',
              color: const Color(0xFFD9442E),
              subText: q == null ? place.name : '${place.name} · ${tr('черга {0}', [queueShort(q)])}',
              styleInformation: BigTextStyleInformation(text),
              category: AndroidNotificationCategory.alarm,
            ),
            iOS: DarwinNotificationDetails(
              presentAlert: true,
              presentSound: true,
              subtitle: place.name,
              threadIdentifier: place.id,
              interruptionLevel: InterruptionLevel.timeSensitive,
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('emergency: $e');
    }
  }

  /// Приклад нагадування «через 30 хв» — щоб побачити, як воно виглядає.
  Future<void> showSample() async {
    if (!supported) return;
    try {
      await _init();
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final start = now + 30 * 60, end = start + 4 * 3600;
      final place = PlaceStore.instance.places.firstOrNull;
      final name = place?.name ?? tr('Дім');
      final q = place?.address?.queue;
      final long = tr('{0} без світла', [formatDuration(end - start)]);
      final range = '${kyivTime(start)}–${kyivTime(end)}';
      final r = Reminder(
        999,
        now,
        tr('⏳ {0}: через {1} вимкнуть світло', [name, _leadText(30)]),
        '$range · $long',
        subtitle: q == null ? name : '$name · ${tr('черга {0}', [queueShort(q)])}',
        details: '$range · $long\n${tr('Встигніть зарядити телефон і павербанк.')}',
        group: 'sample',
        countdownTo: start,
      );
      await _plugin.show(id: r.id, title: r.title, body: r.body, notificationDetails: _details(r));
    } catch (e) {
      debugPrint('sample: $e');
    }
  }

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
    // Лише заплановані: cancelAll() прибирав і вже показані сповіщення
    // («вимикають світло», екстрені), а графік оновлюється кожні 15 хв.
    await _plugin.cancelAllPendingNotifications();
    if (!s.remind) return;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    for (final r in planReminders(items,
        now: now, leads: s.leads, whenBack: s.remindBack)) {
      try {
        await _plugin.zonedSchedule(
          id: r.id,
          scheduledDate:
              tz.TZDateTime.fromMillisecondsSinceEpoch(tz.UTC, r.at * 1000),
          notificationDetails: _details(r),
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
