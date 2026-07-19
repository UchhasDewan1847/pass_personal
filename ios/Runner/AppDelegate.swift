import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let privacyCoverTag = 0x5EC0DE

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }

  // Cover the window while the app is in the switcher so vault contents never
  // appear in the system's app-switcher snapshot.
  override func applicationWillResignActive(_ application: UIApplication) {
    guard let window = self.window, window.viewWithTag(privacyCoverTag) == nil else { return }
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
