import AppKit
import Carbon.HIToolbox

/// Click to record; the next key combination becomes the shortcut. Esc cancels.
final class ShortcutRecorder: NSButton {
    var onStart: () -> Void = {}
    var onFinish: (HotKeySpec?) -> Void = { _ in }
    private(set) var recording = false

    override var acceptsFirstResponder: Bool { true }

    func start() {
        recording = true
        title = L("키 조합을 누르세요… (Esc 취소)", "Press a key combination… (Esc to cancel)")
        window?.makeFirstResponder(self)
        onStart()
    }

    override func keyDown(with event: NSEvent) {
        if recording { handle(event) } else { super.keyDown(with: event) }
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if recording && event.type == .keyDown { handle(event); return true }
        return super.performKeyEquivalent(with: event)
    }
    override func resignFirstResponder() -> Bool {
        if recording { finish(nil) }
        return super.resignFirstResponder()
    }

    private func handle(_ event: NSEvent) {
        if Int(event.keyCode) == kVK_Escape { finish(nil); return }
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard !flags.intersection([.command, .control, .option]).isEmpty else {
            NSSound.beep()
            title = L("⌘ · ⌃ · ⌥ 중 하나 이상과 함께 누르세요", "Include at least one of ⌘ ⌃ ⌥")
            return
        }
        finish(HotKeySpec(keyCode: UInt32(event.keyCode), modifiers: HotKeySpec.carbonModifiers(flags)))
    }

    private func finish(_ spec: HotKeySpec?) {
        guard recording else { return }
        recording = false
        onFinish(spec)
    }
}

final class ShortcutSettingsWindow: NSWindow {
    private weak var app: AppDelegate?
    private let captureButton = ShortcutRecorder()
    private let newBatchButton = ShortcutRecorder()
    private let note = NSTextField(wrappingLabelWithString: "")

    init(app: AppDelegate) {
        self.app = app
        super.init(contentRect: NSRect(x: 0, y: 0, width: 440, height: 220), styleMask: [.titled, .closable],
                   backing: .buffered, defer: false)
        title = L("CaptureBatch 단축키", "CaptureBatch Shortcuts")
        isReleasedWhenClosed = false

        for (b, id) in [(captureButton, 1), (newBatchButton, 2)] {
            b.bezelStyle = .rounded
            b.widthAnchor.constraint(greaterThanOrEqualToConstant: 220).isActive = true
            b.target = self
            b.action = #selector(recordClicked(_:))
            // While recording, unregister global shortcuts so they do not swallow the keys.
            b.onStart = { [weak app] in app?.suspendHotKeys() }
            b.onFinish = { [weak self] spec in self?.finished(id: id, spec: spec) }
        }
        let reset = NSButton(title: L("기본값으로", "Restore Defaults") + " (\(Config.defaultCaptureHotKey.display) · \(Config.defaultNewBatchHotKey.display))",
                             target: self, action: #selector(resetDefaults))
        reset.bezelStyle = .rounded
        note.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = 390

        let grid = NSGridView(views: [
            [NSTextField(labelWithString: L("캡처", "Capture")), captureButton],
            [NSTextField(labelWithString: L("새 묶음", "New batch")), newBatchButton],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).width = 280
        grid.rowSpacing = 10
        let stack = NSStackView(views: [grid, note, reset])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        contentView = stack
        center()
    }

    func refresh() {
        guard let app else { return }
        captureButton.title = app.captureHotKey.display
        newBatchButton.title = app.newBatchHotKey.display
        var lines = [L("버튼을 누른 뒤 원하는 키 조합을 누르세요. ⌘ · ⌃ · ⌥ 중 하나 이상이 필요합니다.",
                       "Click a button, then press the combination you want. It must include ⌘, ⌃ or ⌥.")]
        if app.hotKeyFailed(1) || app.hotKeyFailed(2) {
            lines.append(L("⚠︎ 다른 앱이 이미 쓰는 조합입니다. 다른 조합을 고르세요.",
                           "⚠︎ Another app already uses this combination. Please pick a different one."))
        }
        if app.captureHotKey.conflictsWithSystemScreenshot || app.newBatchHotKey.conflictsWithSystemScreenshot {
            lines.append(L("⚠︎ macOS 스크린샷 단축키와 겹칩니다. 시스템 설정 > 키보드 > 키보드 단축키 > 스크린샷에서 해당 항목을 끄세요.",
                           "⚠︎ This is a macOS screenshot shortcut. Turn it off in System Settings > Keyboard > Keyboard Shortcuts > Screenshots."))
        }
        note.stringValue = lines.joined(separator: "\n")
    }

    @objc private func recordClicked(_ sender: ShortcutRecorder) {
        if !sender.recording { sender.start() }
    }

    private func finished(id: Int, spec: HotKeySpec?) {
        guard let app else { return }
        if let spec {
            let other = id == 1 ? app.newBatchHotKey : app.captureHotKey
            if spec == other {
                NSSound.beep()
            } else if id == 1 {
                app.captureHotKey = spec
            } else {
                app.newBatchHotKey = spec
            }
        }
        app.registerHotKeys()
        refresh()
    }

    @objc private func resetDefaults() {
        guard let app else { return }
        app.captureHotKey = Config.defaultCaptureHotKey
        app.newBatchHotKey = Config.defaultNewBatchHotKey
        app.registerHotKeys()
        refresh()
    }
}
