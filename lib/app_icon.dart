import 'package:flutter/foundation.dart';
import 'package:flutter_dynamic_icon_plus/flutter_dynamic_icon_plus.dart';

/// Варіанти іконки (див. tool/make_icons.py) і їхні назви для меню.
const appIcons = <(String, String)>[
  ('classic', 'Класична'),
  ('orange', 'Помаранчева'),
  ('green', 'Зелена'),
  ('blue', 'Блакитна'),
  ('violet', 'Фіолетова'),
  ('pink', 'Рожева'),
  ('light', 'Світла'),
  ('sun', 'Сонячна'),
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
      iconName: key == 'classic' ? null : (ios ? 'AppIcon-$key' : 'icon_$key'),
    );
    return true;
  } catch (e) {
    debugPrint('app icon: $e');
    return false;
  }
}
