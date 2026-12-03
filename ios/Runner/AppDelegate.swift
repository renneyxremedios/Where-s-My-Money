import Flutter
import UIKit
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
    func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
        GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
        let channel = FlutterMethodChannel(name: "app.wheresmymoney/ledger",
                                           binaryMessenger: engineBridge.applicationRegistrar.messenger())
        channel.setMethodCallHandler { call, result in
            do {
                switch call.method {
                case "read":
                    result(try SharedLedger.read())
                case "write":
                    guard let args = call.arguments as? [String: Any], let next = args["data"] as? String else {
                        result(FlutterError(code: "arguments", message: "Missing ledger", details: nil))
                        return
                    }
                    let current = try SharedLedger.read()
                    guard current == (args["previous"] as? String) else { result(false); return }
                    try Data(next.utf8).write(to: SharedLedger.fileURL(),
                        options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                    WidgetCenter.shared.reloadTimelines(ofKind: SharedLedger.widgetKind)
                    result(true)
                default:
                    result(FlutterMethodNotImplemented)
                }
            } catch {
                result(FlutterError(code: "storage", message: error.localizedDescription, details: nil))
            }
        }
    }
}