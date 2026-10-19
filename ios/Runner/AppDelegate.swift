import Flutter
import UIKit
import UserNotifications
import workmanager_apple

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Показувати нагадування про відключення й коли застосунок відкритий.
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    // Фонове оновлення графіків (раз на ~30 хв, коли дозволить iOS).
    WorkmanagerPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    WorkmanagerPlugin.registerPeriodicTask(withIdentifier: "ua.svitlo.refresh", earliestBeginInSeconds: 1800)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Справжня назва App Group (після переподпису вона може змінитися) —
    // щоб застосунок писав дані туди ж, звідки читає віджет.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SvitloAppGroup") {
      let channel = FlutterMethodChannel(name: "svitlo/app_group", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        result(call.method == "id" ? AppDelegate.appGroupId() : FlutterMethodNotImplemented)
      }
    }
  }

  /// Перша App Group з embedded.mobileprovision (null — немає профілю).
  static func appGroupId() -> String? {
    guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
          let data = try? Data(contentsOf: url),
          let text = String(data: data, encoding: .isoLatin1),
          let start = text.range(of: "<?xml"),
          let end = text.range(of: "</plist>"),
          let plistData = String(text[start.lowerBound..<end.upperBound]).data(using: .isoLatin1),
          let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
          let ent = plist["Entitlements"] as? [String: Any],
          let groups = ent["com.apple.security.application-groups"] as? [String]
    else { return nil }
    return groups.first
  }
}
