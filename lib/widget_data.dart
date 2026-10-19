import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import 'i18n.dart';
import 'models.dart';
import 'places.dart';
import 'sources/common.dart';
import 'theme.dart';

/// Дані для віджета на головному екрані телефона.
///
/// Віджет сам рахує «є світло / немає» на поточну хвилину з інтервалів,
/// тож показує правду, навіть якщо застосунок давно не відкривали.
class WidgetData {
  WidgetData._();

  /// App Group для обміну даними з віджетом на iOS.
  static const appGroup = 'group.ua.svitlo.svitloUa';
  static const androidName = 'SvitloWidgetProvider';

  /// Три розміри віджета на Android — окремі пункти у списку віджетів.
  static const androidNames = [androidName, 'SvitloWidgetSmall', 'SvitloWidgetLarge'];
  static const iOSName = 'SvitloWidget';

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Дані одного місця: назва, черга, інтервали на 48 год.
  static Map<String, dynamic> _place(Place place, RegionSchedule s, int n, {bool emergency = false}) {
    final q = place.address?.queue;
    final known = q != null && s.queueNames.containsKey(q);
    return {
      'name': place.name,
      'queue': q == null ? '' : queueShort(q),
      'street': place.address?.line ?? '',
      'iv': known
          ? [
              for (final i in s.intervalsFor(q))
                if (i.end > n - 3600 && i.start < n + 2 * 86400) [i.start, i.end, i.power.index],
            ]
          : <List<int>>[],
      'empty': s.days.isEmpty || !known,
      'em': emergency,
    };
  }

  /// JSON для віджета: перше місце окремо (великий вигляд) і всі місця
  /// списком (коли їх кілька).
  @visibleForTesting
  static Map<String, dynamic>? build(
    List<(Place, RegionSchedule)> items, {
    int? now,
    String accentHex = '#F2B705',
    Map<String, dynamic> look = const {},
    Map<String, String?> emergencies = const {},
  }) {
    if (items.isEmpty) return null;
    final (place, s) = items.first;
    final q = place.address?.queue;
    final n = now ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final today = kyivToday(n);
    final known = q != null && s.queueNames.containsKey(q);
    final iv = known
        ? [
            for (final i in s.intervalsFor(q))
              if (i.end > n - 3600 && i.start < n + 2 * 86400)
                [i.start, i.end, i.power.index],
          ]
        : <List<int>>[];
    final todayQueues = s.days[today];
    final todaySlots = known && todayQueues != null ? todayQueues[q]?.slots : null;
    return {
      'name': place.name,
      'queue': q == null ? '' : queueShort(q),
      'updated': n,
      'day': today,
      'slots': todaySlots == null ? '' : todaySlots.map((p) => p.index).join(),
      'iv': iv,
      'street': place.address?.line ?? '',
      'places': [
        for (final (p, sc) in items.take(6)) _place(p, sc, n, emergency: emergencies[p.id] != null),
      ],
      'em': emergencies[place.id] != null,
      // Колір «світло є» з теми застосунку.
      'accent': accentHex,
      // Тема застосунку: режим, стиль фону й обидві палітри.
      ...look,
      // Порожній графік — відключень не заплановано (а не «невідомо»).
      'empty': s.days.isEmpty || !known,
      't': {
        'on': tr('Світло є'),
        'off': tr('Світла немає'),
        'maybe': tr('Можливо'),
        'until': tr('до {0}'),
        'back': tr('увімкнуть о {0}'),
        'next': tr('вимкнуть о {0}'),
        'none': tr('відключень не заплановано'),
        'unknown': tr('графік на зараз не опубліковано'),
        'queue': tr('черга {0}'),
        'today': tr('Сьогодні'),
        'tomorrow': tr('Завтра'),
        'upcoming': tr('Наступні відключення'),
        'clear': tr('без відключень'),
        'updated': tr('Оновлено {0}'),
        'now': tr('зараз'),
        // Одиниці часу мовою застосунку: «год»/«h», «хв»/«min».
        'h': formatHoursMinutes(1, 0).replaceAll('1', '').trim(),
        'm': formatHoursMinutes(0, 1).replaceAll('1', '').trim(),
        'em': tr('⚠ Екстрене відключення'),
        'emOff': tr('Графік не діє'),
        'emSub': tr('екстрені відключення в регіоні'),
        'noSched': tr('Графіків немає'),
        'noSchedSub': tr('найімовірніше, відключень не буде'),
      },
    };
  }

  static String? _group;

  /// Назва App Group: після переподпису (Impactor, Sideloadly) вона може
  /// відрізнятися від нашої, тож питаємо в iOS справжню.
  static Future<String> _groupId() async {
    if (_group != null) return _group!;
    String? id;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        id = await const MethodChannel('svitlo/app_group').invokeMethod<String>('id');
      } catch (_) {}
    }
    return _group = id ?? appGroup;
  }

  static Future<void> update(List<(Place, RegionSchedule)> items,
      {Map<String, String?> emergencies = const {}}) async {
    if (!supported) return;
    try {
      final st = Settings.instance;
      final data = build(items, accentHex: _hex(st.accent.day), look: look(st), emergencies: emergencies);
      await HomeWidget.setAppGroupId(await _groupId());
      await HomeWidget.saveWidgetData<String>('svitlo', data == null ? null : jsonEncode(data));
      if (defaultTargetPlatform == TargetPlatform.android) {
        for (final n in androidNames) {
          await HomeWidget.updateWidget(androidName: n);
        }
      } else {
        await HomeWidget.updateWidget(iOSName: iOSName);
      }
      // Android: перемальовуємо віджет у моменти, коли змінюється стан.
      if (data != null && defaultTargetPlatform == TargetPlatform.android) {
        final now = DateTime.now();
        final times = <DateTime>{
          for (final i in data['iv'] as List)
            for (final t in [i[0] as int, i[1] as int])
              DateTime.fromMillisecondsSinceEpoch(t * 1000),
        }.where((t) => t.isAfter(now)).toList()
          ..sort();
        for (final n in androidNames) {
          await HomeWidget.scheduleWidgetUpdates(times.take(20).toList(), androidName: n);
        }
      }
    } catch (e) {
      debugPrint('widget: $e');
    }
  }

  static String _hex(Color c) =>
      '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

  static Map<String, String> _palette(Palette p) => {
        'bg': _hex(p.paper),
        'surface': _hex(p.surface),
        'ink': _hex(p.ink),
        'muted': _hex(p.muted),
        'line': _hex(p.line),
        'on': _hex(p.light),
        'off': _hex(p.dark),
        'maybe': _hex(p.maybe),
        'onAccent': _hex(p.onLight),
      };

  /// Вигляд віджета з налаштувань: system/light/dark + стиль фону + палітри.
  static Map<String, dynamic> look(Settings st) => {
        'mode': switch (st.theme) {
          ThemeModeSetting.system => 'system',
          ThemeModeSetting.light => 'light',
          ThemeModeSetting.dark || ThemeModeSetting.black => 'dark',
        },
        'style': st.widgetStyle.name,
        'day': _palette(Palette.dayFor(st.accent)),
        'night': _palette(Palette.nightFor(st.accent, black: st.theme == ThemeModeSetting.black)),
      };
}
