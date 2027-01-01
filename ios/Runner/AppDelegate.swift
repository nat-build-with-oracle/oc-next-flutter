import Flutter
import GameController
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    keepOutOfBackups()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// The last lines, the drafts and the words that did not go out stay on this device, as on Android. The mark is on the folder "kept", and
  /// holds for all that Dart writes below it (keptFolder in keep.dart): so that one is made here, and never deleted.
  private func keepOutOfBackups() {
    let files = FileManager.default
    guard let own = files.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
    var kept = own.appendingPathComponent("kept", isDirectory: true), mark = URLResourceValues()
    mark.isExcludedFromBackup = true
    try? files.createDirectory(at: kept, withIntermediateDirectories: true)
    try? kept.setResourceValues(mark)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // are there real keys? (lib/ui/keys.dart)
    FlutterMethodChannel(name: "oc-next/device", binaryMessenger: engineBridge.applicationRegistrar.messenger()).setMethodCallHandler { call, result in
      result(call.method == "hasKeys" ? GCKeyboard.coalesced != nil : FlutterMethodNotImplemented)
    }
  }
}
