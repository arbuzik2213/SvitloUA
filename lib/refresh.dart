import 'package:flutter/foundation.dart';

import 'models.dart';
import 'places.dart';
import 'reminders.dart';
import 'sources/schedule_service.dart';
import 'stats.dart';
import 'widget_data.dart';

/// Оновлює все, що залежить від графіків: статистику, нагадування, віджет.
/// Викликається з головного екрана та з фонового завдання.
/// [emergencies] — екстрені відключення за місцями (id → текст), щоб
/// сповістити, коли вони почалися.
Future<void> afterSchedulesLoaded(
  List<(Place, RegionSchedule)> items, {
  Map<String, String?> emergencies = const {},
}) async {
  for (final (place, s) in items) {
    await StatsStore.instance.record(place, s);
  }
  await Reminders.instance.reschedule(items);
  await Reminders.instance.alertEmergencies(
      [for (final (place, _) in items) (place, emergencies[place.id])]);
  await WidgetData.update(items, emergencies: emergencies);
}

/// Фонове оновлення: завантажує графіки всіх місць без інтерфейсу.
Future<void> refreshAllInBackground() async {
  await Settings.instance.load();
  await PlaceStore.instance.load();
  final service = ScheduleService();
  final items = <(Place, RegionSchedule)>[];
  final emergencies = <String, String?>{};
  for (final place in PlaceStore.instance.places) {
    final o = place.oblast;
    if (o == null || place.address == null || !o.nativeSchedule) continue;
    try {
      final r = await service.load(o, place.address);
      items.add((place, r.schedule));
      emergencies[place.id] = r.emergency;
    } catch (e) {
      debugPrint('background ${place.name}: $e');
    }
  }
  await afterSchedulesLoaded(items, emergencies: emergencies);
}
