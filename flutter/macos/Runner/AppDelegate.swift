import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  // Bench: opt out of App Nap / background QoS demotion, which macOS applies to an app that is
  // not frontmost after ~30 s and which slowed this demo to 20-30 fps while another app had focus.
  private var benchActivity: NSObjectProtocol?

  override func applicationDidFinishLaunching(_ notification: Notification) {
    if ProcessInfo.processInfo.environment["NO_ACTIVITY"] == nil {
      benchActivity = ProcessInfo.processInfo.beginActivity(
        options: [.userInitiated, .latencyCritical, .idleDisplaySleepDisabled],
        reason: "engine-study bench")
    }
    super.applicationDidFinishLaunching(notification)
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
