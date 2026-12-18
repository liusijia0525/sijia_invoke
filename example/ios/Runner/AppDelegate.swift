import UIKit
import Flutter
import sijia_invoke

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
      GeneratedPluginRegistrant.register(with: self)
      SJMethodChannelRegistrar.shared().add(SJMethodChannelTestHandler());
      SJInvokeChannelRegistrar.shared().add(SJInvokeChannelTestHandler());
      
      return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
