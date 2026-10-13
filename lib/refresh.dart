import 'package:flutter/foundation.dart';

import 'models.dart';
import 'places.dart';
import 'reminders.dart';
import 'sources/schedule_service.dart';
import 'stats.dart';
import 'widget_data.dart';

/// Оновлює все, що залежить від графіків: статистику, нагадування, віджет.
/// Викликається з головного екрана та з фонового завдання.
Future<void> afterSchedulesLoaded(List<(Place, RegionSchedule)> items) async {
  for (final (place, s) in items) {
    await StatsStore.instance.record(place, s);
  }
  await Reminders.instance.reschedule(items);
  await WidgetData.update(items);
}

/// Фонове оновлення: завантажує графіки всіх місць без інтерфейсу.
Future<void> refreshAllInBackground() async {
  await Settings.instance.load();
  await PlaceStore.instance.load();
  final service = ScheduleService();
  final items = <(Place, RegionSchedule)>[];
  for (final place in PlaceStore.instance.places) {
    final o = place.oblast;
    if (o == null || place.address == null || !o.nativeSchedule) continue;
    try {
      final r = await service.load(o, place.address);
      items.add((place, r.schedule));
    } catch (e) {
      debugPrint('background ${place.name}: $e');
    }
  }
  await afterSchedulesLoaded(items);
}
