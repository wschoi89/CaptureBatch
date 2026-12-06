import AppKit
import ServiceManagement

/// "Open at login" via SMAppService (macOS 13+).
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    @discardableResult
    static func set(_ on: Bool) -> Bool {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            Log.write("login item \(on ? "on" : "off"): status=\(SMAppService.mainApp.status.rawValue)")
            return true
        } catch {
            Log.write("login item \(on ? "on" : "off") failed: \(error.localizedDescription)")
            return false
        }
    }
}

enum ScreenPermission {
    static var granted: Bool { CGPreflightScreenCaptureAccess() }

    /// Always ask the system first: that is what adds CaptureBatch to the Screen Recording list in
    /// System Settings (macOS shows its own prompt only the first time). If we already asked before,
    /// also open System Settings so the user can switch it on there.
    static func request() {
        let d = UserDefaults.standard
        let askedBefore = d.bool(forKey: DefaultsKey.didRequestScreenCapture)
        d.set(true, forKey: DefaultsKey.didRequestScreenCapture)
        let granted = CGRequestScreenCaptureAccess()
        Log.write("screen permission requested: granted=\(granted) askedBefore=\(askedBefore)")
        if !granted {
            registerWithSystem()
            if askedBefore { NSWorkspace.shared.open(Config.privacySettingsURL) }
        }
    }

    /// CGRequestScreenCaptureAccess alone does not always add the app to the Screen Recording list in
    /// System Settings; an actual capture attempt does. Capture 1×1 px silently and delete it.
    private static func registerWithSystem() {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("capturebatch-probe-\(UUID().uuidString).png")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-x", "-R0,0,1,1", file.path]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        p.terminationHandler = { _ in try? FileManager.default.removeItem(at: file) }
        try? p.run()
    }
}

/// Quit and reopen (macOS applies a newly granted screen recording permission only after a relaunch).
func relaunchApp() {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/sh")
    p.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", Bundle.main.bundlePath]
    try? p.run()
    NSApp.terminate(nil)
}
