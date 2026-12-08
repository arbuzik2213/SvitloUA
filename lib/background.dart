import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';

import 'refresh.dart';
import 'sources/dtek_bridge.dart';

/// Ідентифікатор фонового завдання (на iOS — той самий у Info.plist і AppDelegate).
const backgroundTaskId = 'ua.svitlo.refresh';

/// Точка входу фонового ізоляту: оновлює графіки, нагадування й віджет.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, data) async {
    // Без екрана немає WebView: для сайтів DTEK лишається збережений графік,
    // Чернігів пропускаємо.
    DtekBridge.disabled = true;
    try {
      await refreshAllInBackground();
    } catch (e) {
      debugPrint('background: $e');
    }
    return true;
  });
}

/// Реєструє оновлення приблизно раз на пів години (система може рідше:
/// Android — щонайменше 15 хв, iOS сам вирішує, коли запускати).
Future<void> setupBackgroundRefresh() async {
  if (kIsWeb ||
      !(defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS)) {
    return;
  }
  try {
    await Workmanager().initialize(callbackDispatcher);
    await Workmanager().registerPeriodicTask(
      backgroundTaskId,
      backgroundTaskId,
      frequency: const Duration(minutes: 30),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  } catch (e) {
    debugPrint('background setup: $e');
  }
}
