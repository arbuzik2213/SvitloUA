import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'places.dart';

/// Історія: скільки секунд без світла (за графіком) було кожного дня
/// для кожного місця. Записується щоразу, як завантажується графік.
class StatsStore {
  StatsStore._();
  static final instance = StatsStore._();

  static const _key = 'stats_v1';
  static const _keepDays = 120;

  /// placeId → (північ дня → секунди без світла)
  Map<String, Map<int, int>>? _data;

  Future<Map<String, Map<int, int>>> _load() async {
    if (_data != null) return _data!;
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString(_key);
    final out = <String, Map<int, int>>{};
    if (s != null) {
      try {
        (jsonDecode(s) as Map).forEach((place, days) {
          out['$place'] = {
            for (final e in (days as Map).entries) int.parse('${e.key}'): (e.value as num).toInt(),
          };
        });
      } catch (_) {}
    }
    return _data = out;
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode({
      for (final e in _data!.entries) e.key: {for (final d in e.value.entries) '${d.key}': d.value},
    }));
  }

  /// Записує дні з графіка, що вже настали (завтрашній ще може змінитися).
  Future<void> record(Place place, RegionSchedule s, {int? now}) async {
    final q = place.address?.queue;
    if (q == null) return;
    final n = now ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final data = await _load();
    final days = data[place.id] ??= {};
    var changed = false;
    for (final day in s.sortedDays) {
      if (day > n) continue;
      final sch = s.days[day]![q];
      final off = sch?.offSeconds ?? 0;
      if (days[day] != off) {
        days[day] = off;
        changed = true;
      }
    }
    // Старі записи прибираємо.
    final cutoff = n - _keepDays * 86400;
    final before = days.length;
    days.removeWhere((d, _) => d < cutoff);
    if (changed || days.length != before) await _save();
  }

  Future<Map<int, int>> daysFor(String placeId) async => {...?(await _load())[placeId]};

  Future<void> forget(String placeId) async {
    final data = await _load();
    if (data.remove(placeId) != null) await _save();
  }
}

/// Підсумок за останні [days] днів (включно з сьогодні).
class StatsSummary {
  final int totalSeconds;
  final int daysWithData;
  final int daysWithOutages;
  const StatsSummary(this.totalSeconds, this.daysWithData, this.daysWithOutages);

  double get averagePerDay => daysWithData == 0 ? 0 : totalSeconds / daysWithData;
}

StatsSummary summarize(Map<int, int> history, int today, int days) {
  // Межа з запасом у 2 год: доба при переході на літній/зимовий час — 23/25 год.
  final from = today - (days - 1) * 86400 - 7200;
  var total = 0, withData = 0, withOff = 0;
  history.forEach((day, v) {
    if (day < from || day > today) return;
    withData++;
    total += v;
    if (v > 0) withOff++;
  });
  return StatsSummary(total, withData, withOff);
}

/// Значення за день, що починається біля [day] (± 2 год через зміну часу).
int? valueNear(Map<int, int> history, int day) {
  for (final e in history.entries) {
    if ((e.key - day).abs() <= 7200) return e.value;
  }
  return null;
}
