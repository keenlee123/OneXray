import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        let controller = window?.rootViewController as! FlutterViewController
        let flutterApi = BridgeFlutterApi(binaryMessenger: controller.binaryMessenger)
        BridgeHostApiSetup.setUp(binaryMessenger: controller.binaryMessenger, api: AppHostApi(flutterApi: flutterApi))

        GeneratedPluginRegistrant.register(with: self)
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }
}
