import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // Bench window: 1280x720 content (points); the 3D view renders at pixel ratio 1.
    self.setContentSize(NSSize(width: 1280, height: 720))
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)

    // Bench diagnostics: macOS stops a Flutter window's frames while it is occluded.
    NotificationCenter.default.addObserver(
      forName: NSWindow.didChangeOcclusionStateNotification, object: self, queue: .main
    ) { [weak self] _ in
      let visible = self?.occlusionState.contains(.visible) ?? false
      print("OCCLUSION visible=\(visible) at \(Date().timeIntervalSince1970)")
      fflush(stdout)
    }

    super.awakeFromNib()
  }
}
