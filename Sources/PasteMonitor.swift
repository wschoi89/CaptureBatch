import AppKit
import Carbon.HIToolbox

/// Notices ⌘V or ⌃V (also with ⌥/⇧) in any app, so the batch can start over once it has been pasted. Reading the
/// pasteboard is no signal (macOS and other apps read it right after every copy), but the key press is.
///
/// A listen-only event tap: it needs Input Monitoring permission (not Accessibility), cannot change or block
/// any key, and only compares each key press against ⌘V / ⌃V. Nothing is stored or logged.
/// ⌃V counts because Claude Code and Codex in a terminal paste images with it.
/// Without the permission CaptureBatch works as before and starts new batches by time only.
final class PasteMonitor {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private let onPaste: () -> Void

    init(onPaste: @escaping () -> Void) { self.onPaste = onPaste }

    static var granted: Bool { CGPreflightListenEventAccess() }
    /// Set when this process asked for the permission while it was not granted. An event tap made in the same
    /// process after the grant did not always receive key presses, so the guide relaunches once it is granted.
    static private(set) var requestedThisSession = false
    var isRunning: Bool { tap != nil }

    /// Ask the system first (that adds CaptureBatch to the Input Monitoring list); if we asked before,
    /// macOS shows no prompt again, so open System Settings instead.
    static func request() {
        let d = UserDefaults.standard
        let askedBefore = d.bool(forKey: DefaultsKey.didRequestInputMonitoring)
        d.set(true, forKey: DefaultsKey.didRequestInputMonitoring)
        if !Self.granted { requestedThisSession = true }
        let granted = CGRequestListenEventAccess()
        Log.write("input monitoring requested: granted=\(granted) askedBefore=\(askedBefore)")
        if !granted && askedBefore { NSWorkspace.shared.open(Config.inputMonitoringSettingsURL) }
    }

    /// Starts the tap if the permission is there. Safe to call repeatedly.
    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }
        guard Self.granted else { return false }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        let me = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
                                          eventsOfInterest: mask, callback: { _, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<PasteMonitor>.fromOpaque(userInfo).takeUnretainedValue()
            switch type {
            case .tapDisabledByTimeout, .tapDisabledByUserInput:
                if let t = monitor.tap { CGEvent.tapEnable(tap: t, enable: true) }
            case .keyDown:
                let flags = event.flags
                if event.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_ANSI_V),
                   flags.contains(.maskCommand) != flags.contains(.maskControl),
                   event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                    DispatchQueue.main.async { monitor.onPaste() }
                }
            default:
                break
            }
            return Unmanaged.passUnretained(event)
        }, userInfo: me) else {
            Log.write("paste monitor: could not create event tap")
            return false
        }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = source
        Log.write("paste monitor on")
        return true
    }
}
