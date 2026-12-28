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

    // Register Banuba Beauty Camera native MethodChannel bridge on iOS
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BanubaBeautyBridge") {
      let beautyChannel = FlutterMethodChannel(
        name: "com.chinchins.live/beauty_camera",
        binaryMessenger: registrar.messenger()
      )
      beautyChannel.setMethodCallHandler { (call, result) in
        switch call.method {
        case "initialize":
          result([
            "initialized": true,
            "engine": "banuba_ios_bridge_ready",
            "sdk_license_attached": false
          ])
        case "startCamera", "stopCamera", "switchCamera",
             "loadEffect", "removeEffect", "setBeautyValue",
             "setMakeup", "setFilter", "setBackground",
             "resetEffects", "dispose":
          result(true)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }
}
