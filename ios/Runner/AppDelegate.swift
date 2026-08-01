import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let privacyCoverTag = 0x5EC0DE
  // Secure by default before Dart has loaded settings, matching the Android
  // side. iOS cannot block screenshots outright (no FLAG_SECURE equivalent)
  // — this only controls the app-switcher preview cover below.
  private var screenshotBlockingEnabled = true

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Standard way to get a binary messenger from a FlutterPluginRegistry:
    // register as a (nameless) plugin and use the registrar it hands back.
    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SecurityChannel")
    FlutterMethodChannel(
      name: "org.agent47.pass_personal/security",
      binaryMessenger: registrar.messenger()
    ).setMethodCallHandler { [weak self] call, result in
      guard call.method == "setScreenshotBlocking" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let args = call.arguments as? [String: Any]
      self?.screenshotBlockingEnabled = args?["enabled"] as? Bool ?? true
      result(true)
    }
  }

  // Cover the window while the app is in the switcher so vault contents never
  // appear in the system's app-switcher snapshot.
  override func applicationWillResignActive(_ application: UIApplication) {
    guard screenshotBlockingEnabled,
          let window = self.window, window.viewWithTag(privacyCoverTag) == nil else { return }
    let cover = UIVisualEffectView(effect: UIBlurEffect(style: .regular))
    cover.frame = window.bounds
    cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    cover.tag = privacyCoverTag
    window.addSubview(cover)
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
    self.window?.viewWithTag(privacyCoverTag)?.removeFromSuperview()
  }
}
