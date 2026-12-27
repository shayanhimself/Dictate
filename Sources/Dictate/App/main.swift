import AppKit

// No top-level `await`: it would make this file async, and tasks on the main actor would then never
// run while `app.run()` below is running.
CommandLineTool.runIfAsked()

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
