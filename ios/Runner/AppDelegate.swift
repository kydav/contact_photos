import Flutter
import UIKit
import firebase_app_check

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    // App Check has to register before firebase_core, which starts Firebase as
    // it registers. Flutter 3.50 registers firebase_core first, and then the
    // provider passed to activate() in Dart is ignored (flutterfire #18966).
    // Remove once on firebase_app_check 0.5.2+ with a matching firebase_core.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AppCheckFirst") {
      FirebaseAppCheckPlugin.register(with: registrar)
    }
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
