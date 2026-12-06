// CaptureBatch — capture several screenshots, paste them into an AI chat with one ⌘V.
// No dependencies, no network, no accounts. Images and clipboard contents never leave the Mac.

import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
