import Flutter
import UIKit
#if canImport(FoundationModels)
import FoundationModels
#endif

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
/// Uses Apple Foundation Models (Apple Intelligence) on iOS 26+ compatible
/// hardware. On anything else it reports "unavailable" and the app stays in
/// deterministic local mode; it never falls back to the cloud.
enum OnDeviceAIChannel {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "shareless/on_device_ai", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "getCapability":
        result(capability())
      case "download":
        // Apple Intelligence models are managed by the system (Settings).
        result(["started": false, "reason": "Apple Intelligence manages its models in Settings"])
      case "generate":
        guard let args = call.arguments as? [String: Any],
              let prompt = args["prompt"] as? String else {
          result(FlutterError(code: "bad_args", message: "prompt is required", details: nil))
          return
        }
        let instructions = args["instructions"] as? String ?? ""
        generate(prompt: prompt, instructions: instructions, result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  static func capability() -> [String: Any] {
    #if canImport(FoundationModels)
    if #available(iOS 26.0, *) {
      switch SystemLanguageModel.default.availability {
      case .available:
        return ["available": true, "provider": "apple_foundation_models", "status": "available"]
      case .unavailable(let reason):
        return [
          "available": false,
          "provider": "apple_foundation_models",
          "status": "unavailable",
          "reason": "Apple Intelligence unavailable: \(reason)",
        ]
      @unknown default:
        return ["available": false, "provider": "apple_foundation_models", "reason": "Unknown availability"]
      }
    }
    #endif
    return [
      "available": false,
      "provider": "apple_foundation_models",
      "status": "unsupported",
      "reason": "Apple Intelligence needs iOS 26 on compatible hardware",
    ]
  }

  static func generate(prompt: String, instructions: String, result: @escaping FlutterResult) {
    #if canImport(FoundationModels)
    if #available(iOS 26.0, *) {
      Task {
        do {
          let session = LanguageModelSession(instructions: instructions)
          let response = try await session.respond(to: prompt)
          let text = response.content
          DispatchQueue.main.async {
            result(["text": text, "provider": "apple_foundation_models"])
          }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "generation_failed", message: error.localizedDescription, details: nil))
          }
        }
      }
      return
    }
    #endif
    result(FlutterError(code: "unavailable", message: "Apple Intelligence is not available", details: nil))
  }
}
