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
    let diagnostics = FlutterMethodChannel(
      name: "kijisekkei/migration_diagnostics",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    diagnostics.setMethodCallHandler { call, result in
      guard call.method == "versions" else {
        result(FlutterMethodNotImplemented)
        return
      }
      Task { @MainActor in
        result([
          "app": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
          "os": UIDevice.current.systemVersion,
        ])
      }
    }
    let channel = FlutterMethodChannel(
      name: "kijisekkei/legacy_ios_migration",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "read" || call.method == "readRescueCandidates" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard Bundle.main.bundleIdentifier == LegacyIosMigration.bundleId else {
        result(["applicable": false])
        return
      }

      Task { @MainActor in
        if call.method == "readRescueCandidates" {
          result(LegacyIosMigration.readRescueCandidates(
            protectedDataAvailable: UIApplication.shared.isProtectedDataAvailable
          ))
          return
        }
        do {
          result(try LegacyIosMigration.read(
            protectedDataAvailable: UIApplication.shared.isProtectedDataAvailable
          ))
        } catch let error as LegacyIosMigration.ReadError {
          result(FlutterError(code: error.rawValue, message: nil, details: nil))
        } catch {
          result(FlutterError(code: "legacy_read_failed", message: nil, details: nil))
        }
      }
    }
  }
}
