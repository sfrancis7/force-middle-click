import Cocoa

// Menu-bar app that turns a trackpad force click into a middle mouse button press.
// Needs Accessibility permission (System Settings › Privacy & Security › Accessibility).

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
