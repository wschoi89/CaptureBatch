import AppKit
import Carbon.HIToolbox

enum Config {
    /// Default for "Start New Batch After": a capture this long after the previous one starts a new batch.
    /// A paste (⌘V or ⌃V, see PasteMonitor) also starts a new batch when Input Monitoring is allowed. Watching the
    /// pasteboard cannot detect it: macOS / other apps read the clipboard right after every copy, so a lazy
    /// pasteboard provider cannot tell a real ⌘V from a background read.
    static let defaultNewBatchDelay: TimeInterval = 60
    /// Choices offered in the menu; 0 means never (only ⌃⇧0 / New Batch starts over).
    static let newBatchDelayChoices: [TimeInterval] = [30, 60, 3 * 60, 5 * 60, 0]
    /// Batch folders older than this are deleted at launch (except the current and last copied batch).
    static let keepBatchesFor: TimeInterval = 24 * 60 * 60
    /// Default shortcuts for new users; changeable in "Shortcuts…".
    /// ⌃⇧4 mirrors macOS area capture (⌘⇧4) and does not collide with any system shortcut.
    static let defaultCaptureHotKey = HotKeySpec(keyCode: UInt32(kVK_ANSI_4), modifiers: UInt32(controlKey | shiftKey))
    static let defaultNewBatchHotKey = HotKeySpec(keyCode: UInt32(kVK_ANSI_0), modifiers: UInt32(controlKey | shiftKey))
    static let privacySettingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!
    static let inputMonitoringSettingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!
    static let repoURL = URL(string: "https://github.com/wschoi89/CaptureBatch")!
    static let loginItemsSettingsURL = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!
}

enum DefaultsKey {
    static let autoCopy = "autoCopy"
    static let pathText = "pathText"
    static let newBatchDelay = "newBatchDelay"
    static let captureKeyCode = "captureKeyCode"
    static let captureModifiers = "captureModifiers"
    static let newBatchKeyCode = "newBatchKeyCode"
    static let newBatchModifiers = "newBatchModifiers"
    static let currentBatchID = "currentBatchID"
    static let lastCopiedBatchID = "lastCopiedBatchID"
    static let lastCaptureAt = "lastCaptureAt"
    static let ownChangeCount = "ownChangeCount"
    static let copiedCount = "copiedCount"
    static let didRequestScreenCapture = "didRequestScreenCapture"
    static let didRequestInputMonitoring = "didRequestInputMonitoring"
    static let didShowOnboarding = "didShowOnboarding"
    static let showGuideAfterRelaunch = "showGuideAfterRelaunch"
}

/// UI language: Korean if it is the user's first preferred language, otherwise English.
let isKorean: Bool = Locale.preferredLanguages.first?.hasPrefix("ko") ?? false

/// Localized string: `L("한국어", "English")`.
func L(_ ko: String, _ en: String) -> String { isKorean ? ko : en }

/// Appends to ~/Library/Logs/CaptureBatch.log (capture results, clipboard writes, paste detection).
enum Log {
    static let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/CaptureBatch.log")
    static func write(_ msg: String) {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let line = "[\(f.string(from: Date()))] \(msg)\n"
        guard let data = line.data(using: .utf8) else { return }
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(data); try? h.close()
        } else {
            try? data.write(to: url)
        }
    }
}

/// "30 seconds", "1 minute", "3 minutes" / "30초", "1분", "3분".
func durationText(_ t: TimeInterval) -> String {
    let s = Int(t)
    if s < 60 { return L("\(s)초", "\(s) seconds") }
    let m = s / 60
    return L("\(m)분", m == 1 ? "1 minute" : "\(m) minutes")
}

func activateApp() {
    if #available(macOS 14.0, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
}
