import 'package:flutter/foundation.dart';
import 'package:flutter_dynamic_icon_plus/flutter_dynamic_icon_plus.dart';
import 'i18n.dart';

/// Варіанти іконки (див. tool/make_icons.py) і їхні назви для меню.
List<(String, String)> get appIcons => [
  ('classic', tr('Класична')),
  ('orange', tr('Помаранчева')),
  ('green', tr('Зелена')),
  ('blue', tr('Блакитна')),
  ('violet', tr('Фіолетова')),
  ('pink', tr('Рожева')),
  ('light', tr('Світла')),
  ('sun', tr('Сонячна')),
];

bool get appIconSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android);

/// Міняє іконку на головному екрані телефона. На iOS система одразу показує
/// своє повідомлення; на Android зміна застосується після закриття застосунку.
Future<bool> changeAppIcon(String key) async {
  if (!appIconSupported) return false;
  try {
    if (!await FlutterDynamicIconPlus.supportsAlternateIcons) return false;
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    await FlutterDynamicIconPlus.setAlternateIconName(
      // iOS: назва набору іконок у каталозі; Android: повна назва activity-alias.
      iconName: ios
          ? (key == 'classic' ? null : 'AppIcon-$key')
          : 'ua.svitlo.svitlo_ua.icon_$key',
    );
    return true;
  } catch (e) {
    debugPrint('app icon: $e');
    return false;
  }
}
