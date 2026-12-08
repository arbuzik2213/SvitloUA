import 'package:flutter/foundation.dart';

import 'emergency.dart';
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
  // Закриті користувачем («світло вже є») — не сповіщаємо й не показуємо.
  final d = EmergencyDismissals.instance;
  for (final (place, _) in items) {
    if (emergencies.containsKey(place.id) && emergencies[place.id] == null) {
      await d.clear(place.id);
    }
  }
  final visible = {
    for (final e in emergencies.entries) e.key: d.visible(e.key, e.value),
  };
  await Reminders.instance.reschedule(items);
  await Reminders.instance.alertEmergencies([
    for (final (place, _) in items)
      if (emergencies.containsKey(place.id))
        (place, emergencies[place.id], visible[place.id] == null),
  ]);
  await WidgetData.update(items, emergencies: visible);
}

/// Фонове оновлення: завантажує графіки всіх місць без інтерфейсу.
Future<void> refreshAllInBackground() async {
  await Settings.instance.load();
  await PlaceStore.instance.load();
  await EmergencyDismissals.instance.load();
  final service = ScheduleService();
  final items = <(Place, RegionSchedule)>[];
  final emergencies = <String, String?>{};
  for (final place in PlaceStore.instance.places) {
    final o = place.oblast;
    if (o == null || place.address == null || !o.nativeSchedule) continue;
    try {
      final r = await service.load(o, place.address);
      // Черга будинку змінилася — зберігаємо нову (і для нагадувань, віджета).
      var p = place;
      final fresh = r.updatedAddress(place.address);
      if (fresh != null) {
        p = place.copyWith(address: fresh);
        await PlaceStore.instance.update(p);
      }
      items.add((p, r.schedule));
      emergencies[place.id] = r.emergency;
    } catch (e) {
      debugPrint('background ${place.name}: $e');
    }
  }
  await afterSchedulesLoaded(items, emergencies: emergencies);
}
