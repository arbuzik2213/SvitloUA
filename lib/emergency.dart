import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Закриті користувачем повідомлення про екстрені відключення («світло вже
/// є»). Закрите повідомлення не показуємо, доки текст не зміниться.
class EmergencyDismissals extends ChangeNotifier {
  EmergencyDismissals._();
  static final instance = EmergencyDismissals._();

  static const _prefix = 'em_dismissed_';
  final _m = <String, String>{};

  static String _sig(String text) => text.hashCode.toString();

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _m
      ..clear()
      ..addAll({
        for (final k in prefs.getKeys().where((k) => k.startsWith(_prefix)))
          k.substring(_prefix.length): prefs.getString(k) ?? '',
      });
  }

  /// Текст, який варто показати (null — немає або закрито).
  String? visible(String placeId, String? text) =>
      text == null || _m[placeId] == _sig(text) ? null : text;

  Future<void> dismiss(String placeId, String text) async {
    _m[placeId] = _sig(text);
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString('$_prefix$placeId', _sig(text));
  }

  /// Екстрені скінчились — наступне повідомлення знову покажемо.
  Future<void> clear(String placeId) async {
    if (_m.remove(placeId) == null) return;
    await (await SharedPreferences.getInstance()).remove('$_prefix$placeId');
  }
}
