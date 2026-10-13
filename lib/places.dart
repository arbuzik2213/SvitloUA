import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'address.dart';
import 'regions.dart';

/// Збережений графік: «Дім», «Робота», «Батьки»…
class Place {
  final String id;
  final String name;
  final String oblastId;

  /// Адреса або лише черга; null — область, де графік тільки на сайті.
  final SavedAddress? address;

  const Place({
    required this.id,
    required this.name,
    required this.oblastId,
    this.address,
  });

  Oblast? get oblast => oblastById(oblastId);

  Place copyWith({String? name, String? oblastId, SavedAddress? address, bool clearAddress = false}) =>
      Place(
        id: id,
        name: name ?? this.name,
        oblastId: oblastId ?? this.oblastId,
        address: clearAddress ? null : (address ?? this.address),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'oblastId': oblastId,
        'address': address?.toJson(),
      };

  factory Place.fromJson(Map<String, dynamic> j) => Place(
        id: '${j['id']}',
        name: '${j['name']}',
        oblastId: '${j['oblastId']}',
        address: j['address'] == null
            ? null
            : SavedAddress.fromJson(Map<String, dynamic>.from(j['address'] as Map)),
      );
}

/// Список графіків користувача. Слухачі оновлюються після кожної зміни.
class PlaceStore extends ChangeNotifier {
  PlaceStore._();
  static final instance = PlaceStore._();

  static const _key = 'places_v1';

  List<Place> _places = const [];
  bool _loaded = false;

  List<Place> get places => _places;
  bool get loaded => _loaded;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString(_key);
    if (s != null) {
      try {
        _places = [
          for (final p in jsonDecode(s) as List) Place.fromJson(Map<String, dynamic>.from(p as Map)),
        ];
      } catch (_) {
        _places = const [];
      }
    } else {
      // Перший запуск після оновлення: переносимо стару адресу як «Дім».
      final old = await SavedAddress.load();
      final oblastId = old?.oblastId ?? await SavedOblast.load();
      if (oblastId != null && oblastById(oblastId) != null) {
        _places = [Place(id: _newId(), name: 'Дім', oblastId: oblastId, address: old)];
        await _save();
      }
    }
    _loaded = true;
    notifyListeners();
  }

  Place? byId(String id) => _places.where((p) => p.id == id).firstOrNull;

  Future<Place> add({required String name, required String oblastId, SavedAddress? address}) async {
    final p = Place(id: _newId(), name: name, oblastId: oblastId, address: address);
    _places = [..._places, p];
    await _save();
    notifyListeners();
    return p;
  }

  Future<void> update(Place place) async {
    _places = [for (final p in _places) p.id == place.id ? place : p];
    await _save();
    notifyListeners();
  }

  Future<void> remove(String id) async {
    _places = _places.where((p) => p.id != id).toList();
    await _save();
    notifyListeners();
  }

  Future<void> move(int from, int to) async {
    final list = [..._places];
    final p = list.removeAt(from);
    list.insert(to > from ? to - 1 : to, p);
    _places = list;
    await _save();
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode([for (final p in _places) p.toJson()]));
  }

  static String _newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);
}

/// Налаштування застосунку.
class Settings extends ChangeNotifier {
  Settings._();
  static final instance = Settings._();

  ThemeModeSetting _theme = ThemeModeSetting.system;
  bool _showTomorrow = true;
  bool _remind = false;
  int _leadMinutes = 30;
  bool _remindBack = false;

  ThemeModeSetting get theme => _theme;
  bool get showTomorrow => _showTomorrow;

  /// Нагадувати перед відключенням.
  bool get remind => _remind;

  /// За скільки хвилин до відключення.
  int get leadMinutes => _leadMinutes;

  /// Також повідомляти, коли світло мають увімкнути.
  bool get remindBack => _remindBack;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _theme = ThemeModeSetting.values.byName(prefs.getString('theme') ?? 'system');
    _showTomorrow = prefs.getBool('show_tomorrow') ?? true;
    _remind = prefs.getBool('remind') ?? false;
    _leadMinutes = prefs.getInt('remind_lead') ?? 30;
    _remindBack = prefs.getBool('remind_back') ?? false;
    notifyListeners();
  }

  Future<void> setTheme(ThemeModeSetting t) async {
    _theme = t;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString('theme', t.name);
  }

  Future<void> setShowTomorrow(bool v) async {
    _showTomorrow = v;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('show_tomorrow', v);
  }

  Future<void> setRemind(bool v) async {
    _remind = v;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('remind', v);
  }

  Future<void> setLeadMinutes(int v) async {
    _leadMinutes = v;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setInt('remind_lead', v);
  }

  Future<void> setRemindBack(bool v) async {
    _remindBack = v;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('remind_back', v);
  }

  /// Видаляє збережені графіки (кеш), але не список місць.
  Future<int> clearCache() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.startsWith('sched')).toList();
    for (final k in keys) {
      await prefs.remove(k);
    }
    return keys.length;
  }
}

enum ThemeModeSetting { system, light, dark }
