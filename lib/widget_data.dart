import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import 'i18n.dart';
import 'models.dart';
import 'places.dart';
import 'sources/common.dart';

/// Дані для віджета на головному екрані телефона.
///
/// Віджет сам рахує «є світло / немає» на поточну хвилину з інтервалів,
/// тож показує правду, навіть якщо застосунок давно не відкривали.
class WidgetData {
  WidgetData._();

  /// App Group для обміну даними з віджетом на iOS.
  static const appGroup = 'group.ua.svitlo.svitloUa';
  static const androidName = 'SvitloWidgetProvider';
  static const iOSName = 'SvitloWidget';

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// JSON для віджета: перше місце зі списку.
  @visibleForTesting
  static Map<String, dynamic>? build(List<(Place, RegionSchedule)> items, {int? now, String accentHex = '#F2B705'}) {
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
      // Колір «світло є» з теми застосунку.
      'accent': accentHex,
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
      },
    };
  }

  static Future<void> update(List<(Place, RegionSchedule)> items) async {
    if (!supported) return;
    try {
      final a = Settings.instance.accent.day;
      final hex = '#${a.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
      final data = build(items, accentHex: hex);
      await HomeWidget.setAppGroupId(appGroup);
      await HomeWidget.saveWidgetData<String>('svitlo', data == null ? null : jsonEncode(data));
      await HomeWidget.updateWidget(androidName: androidName, iOSName: iOSName);
      // Android: перемальовуємо віджет у моменти, коли змінюється стан.
      if (data != null && defaultTargetPlatform == TargetPlatform.android) {
        final now = DateTime.now();
        final times = <DateTime>{
          for (final i in data['iv'] as List)
            for (final t in [i[0] as int, i[1] as int])
              DateTime.fromMillisecondsSinceEpoch(t * 1000),
        }.where((t) => t.isAfter(now)).toList()
          ..sort();
        await HomeWidget.scheduleWidgetUpdates(times.take(20).toList(), androidName: androidName);
      }
    } catch (e) {
      debugPrint('widget: $e');
    }
  }
}
