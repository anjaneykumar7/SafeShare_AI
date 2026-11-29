import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ShareLessOnDeviceAI") {
      OnDeviceAIChannel.register(messenger: registrar.messenger())
    }
  }
}

/// Bridge for on-device inference (`shareless/on_device_ai`).
///
/// ShareLess runs all AI through Firebase AI Logic. Its hybrid (on-device +
/// cloud) SDK for Apple platforms needs a newer Xcode than this project builds
/// with, so on iPhone the bridge reports "unavailable": detection uses the
/// deterministic rules engine, and cloud AI (Firebase AI Logic) still works
/// for blacked-out text after the user approves it.
enum OnDeviceAIChannel {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "shareless/on_device_ai", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "getCapability":
        result([
          "available": false,
          "provider": "apple_foundation_models",
          "status": "unsupported",
          "reason": "On-device AI on iPhone needs Firebase AI Logic hybrid for Apple platforms (not in this build)",
        ])
      case "download":
        result(["started": false, "reason": "Not supported on iPhone in this build"])
      case "generate":
        result(FlutterError(code: "unavailable", message: "On-device AI is not available on iPhone in this build", details: nil))
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
