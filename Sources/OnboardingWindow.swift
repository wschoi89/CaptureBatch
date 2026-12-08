import AppKit

/// First-run guide, also reachable from "How to Use…": permission, shortcut, paste, open at login.
/// A menu bar app has no window, so this is what users see when they open the app.
final class OnboardingWindow: NSWindow {
    private weak var app: AppDelegate?
    private let permissionStatus = NSTextField(labelWithString: "")
    private let permissionButton = NSButton(title: "", target: nil, action: nil)
    private let relaunchHint = NSTextField(wrappingLabelWithString: "")
    private let relaunchButton = NSButton(title: "", target: nil, action: nil)
    private let captureStep = NSTextField(wrappingLabelWithString: "")
    private let pasteStep = NSTextField(wrappingLabelWithString: "")
    private let pasteMonitorStatus = NSTextField(wrappingLabelWithString: "")
    private let pasteMonitorButton = NSButton(title: "", target: nil, action: nil)
    private let loginCheckbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private var timer: Timer?

    init(app: AppDelegate) {
        self.app = app
        super.init(contentRect: NSRect(x: 0, y: 0, width: 520, height: 460), styleMask: [.titled, .closable],
                   backing: .buffered, defer: false)
        title = "CaptureBatch"
        isReleasedWhenClosed = false

        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.widthAnchor.constraint(equalToConstant: 64).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 64).isActive = true
        let heading = NSTextField(labelWithString: "CaptureBatch")
        heading.font = .boldSystemFont(ofSize: 22)
        let tagline = NSTextField(wrappingLabelWithString: L(
            "스크린샷을 여러 장 찍고, AI 입력창에 ⌘V 한 번으로 모두 첨부하세요.",
            "Take several screenshots, then attach them all to your AI chat with a single ⌘V."))
        tagline.textColor = .secondaryLabelColor
        let header = NSStackView(views: [icon, NSStackView(views: [heading, tagline], orientation: .vertical, alignment: .leading)])
        header.spacing = 14

        // Step 1: permission
        permissionButton.target = self
        permissionButton.action = #selector(permissionClicked)
        permissionButton.bezelStyle = .rounded
        relaunchButton.title = L("앱 다시 시작", "Relaunch")
        relaunchButton.target = self
        relaunchButton.action = #selector(relaunchClicked)
        relaunchButton.bezelStyle = .rounded
        relaunchHint.stringValue = L("이미 허용했다면 앱을 다시 시작해야 적용됩니다.",
                                     "Already allowed it? macOS applies it after a relaunch.")
        relaunchHint.textColor = .secondaryLabelColor
        relaunchHint.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        let step1 = step("1", L("화면 기록 권한 허용", "Allow Screen Recording"),
                         body: [NSStackView(views: [permissionStatus, permissionButton]),
                                NSStackView(views: [relaunchHint, relaunchButton])])

        // Step 2: paste detection (recommended)
        pasteMonitorButton.title = L("입력 모니터링 허용…", "Allow Input Monitoring…")
        pasteMonitorButton.target = self
        pasteMonitorButton.action = #selector(pasteMonitorClicked)
        pasteMonitorButton.bezelStyle = .rounded
        let pasteMonitorInfo = NSTextField(wrappingLabelWithString: L(
            "⌘V(터미널은 ⌃V)로 붙여넣으면 바로 새 묶음이 시작됩니다. CaptureBatch는 ⌘V·⌃V가 눌렸는지만 확인하며, 다른 키는 기록하거나 저장하지 않습니다.",
            "A ⌘V paste (⌃V in a terminal) starts a new batch right away. CaptureBatch only checks whether ⌘V or ⌃V was pressed; no other key is recorded or stored."))
        pasteMonitorInfo.textColor = .secondaryLabelColor
        pasteMonitorInfo.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        pasteMonitorInfo.preferredMaxLayoutWidth = 400
        let step2 = step("2", L("붙여넣기 감지 허용 (권장)", "Allow paste detection (recommended)"),
                         body: [pasteMonitorInfo, NSStackView(views: [pasteMonitorStatus, pasteMonitorButton])])

        // Step 3: capture
        let shortcuts = NSButton(title: L("단축키 바꾸기…", "Change Shortcut…"), target: app, action: #selector(AppDelegate.openShortcutSettings))
        shortcuts.bezelStyle = .rounded
        let step3 = step("3", L("원하는 만큼 캡처", "Capture as many as you like"), body: [captureStep, shortcuts])

        // Step 4: paste
        let step4 = step("4", L("한 번에 붙여넣기", "Paste them all at once"), body: [pasteStep])

        let menuNote = NSTextField(wrappingLabelWithString: L(
            "메뉴 막대의 📷 아이콘에 현재 장수가 표시됩니다. 아이콘이 안 보이면 메뉴 막대가 꽉 찬 것일 수 있습니다(⌘를 누른 채 아이콘을 드래그해 정리).",
            "The 📷 icon in the menu bar shows how many images are in the batch. Can't see it? Your menu bar may be full — ⌘-drag icons to make room."))
        menuNote.textColor = .secondaryLabelColor
        menuNote.font = .systemFont(ofSize: NSFont.smallSystemFontSize)

        loginCheckbox.title = L("로그인 시 자동 실행", "Open at login")
        loginCheckbox.target = self
        loginCheckbox.action = #selector(loginClicked)
        let done = NSButton(title: L("시작하기", "Get Started"), target: self, action: #selector(doneClicked))
        done.bezelStyle = .rounded
        done.keyEquivalent = "\r"
        let footer = NSStackView(views: [loginCheckbox, NSView(), done])
        footer.distribution = .fill

        let stack = NSStackView(views: [header, step1, step2, step3, step4, menuNote, footer])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.edgeInsets = NSEdgeInsets(top: 22, left: 24, bottom: 20, right: 24)
        for v in [tagline, captureStep, pasteStep, menuNote, relaunchHint] { v.preferredMaxLayoutWidth = 400 }
        pasteMonitorStatus.preferredMaxLayoutWidth = 250
        pasteMonitorStatus.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        footer.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -48).isActive = true
        contentView = stack
        center()
    }

    private func step(_ number: String, _ title: String, body: [NSView]) -> NSView {
        let badge = NSTextField(labelWithString: number)
        badge.font = .boldSystemFont(ofSize: 15)
        badge.textColor = .controlAccentColor
        badge.alignment = .center
        badge.widthAnchor.constraint(equalToConstant: 22).isActive = true
        let heading = NSTextField(labelWithString: title)
        heading.font = .boldSystemFont(ofSize: 14)
        let column = NSStackView(views: [heading] + body)
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 6
        let row = NSStackView(views: [badge, column])
        row.alignment = .top
        row.spacing = 8
        return row
    }

    func refresh() {
        guard let app else { return }
        let granted = ScreenPermission.granted
        permissionStatus.stringValue = granted ? L("✓ 허용됨", "✓ Allowed") : L("아직 허용되지 않음", "Not allowed yet")
        permissionStatus.textColor = granted ? .systemGreen : .systemOrange
        permissionButton.title = L("권한 허용하기…", "Allow…")
        permissionButton.isHidden = granted
        relaunchHint.isHidden = granted
        relaunchButton.isHidden = granted

        var text = L("\(app.captureHotKey.display) 키를 누르고 영역을 드래그하세요. Space를 누르면 창을 골라 찍고, Esc를 누르면 취소합니다.",
                     "Press \(app.captureHotKey.display) and drag over an area. Press Space to pick a window, Esc to cancel.")
        if app.hotKeyFailed(1) {
            text += "\n" + L("⚠︎ 이 단축키를 다른 앱이 쓰고 있습니다. 다른 조합으로 바꾸세요.",
                             "⚠︎ Another app already uses this shortcut. Please pick a different one.")
        }
        captureStep.stringValue = text

        // Granted in System Settings after we asked: relaunch once so the new process gets key events,
        // and reopen this guide so the user sees it worked.
        if PasteMonitor.requestedThisSession && PasteMonitor.granted && !app.pasteMonitorRunning {
            UserDefaults.standard.set(true, forKey: DefaultsKey.showGuideAfterRelaunch)
            Log.write("input monitoring granted: relaunching")
            relaunchApp()
            return
        }
        app.startPasteMonitor()
        let watching = app.pasteMonitorRunning
        var paste = L("ChatGPT · Claude · Claude Code 입력창에서 ⌘V를 한 번 누르면 모든 캡처가 각각 첨부됩니다.",
                      "In ChatGPT, Claude or Claude Code, press ⌘V once: every capture is attached as its own image.")
        let newBatch = app.newBatchHotKey.display
        if watching {
            paste += " " + L("붙여넣으면 숫자가 0으로 돌아가고 다음 캡처부터 새 묶음이 시작됩니다(방금 묶음은 다른 걸 복사하기 전까지 다시 붙여넣을 수 있음).",
                             "Once you paste, the count resets to 0 and the next capture starts a new batch (the pasted batch still pastes again until you copy something else).")
        }
        if app.newBatchDelay > 0 {
            let d = durationText(app.newBatchDelay)
            paste += " " + (watching
                ? L("붙여넣지 않아도 마지막 캡처하고 \(d) 뒤에는 새 묶음이 시작됩니다.", "Without a paste, a new batch starts \(d) after your last capture.")
                : L("마지막 캡처하고 \(d) 뒤에는 숫자가 0으로 돌아가고 새 묶음이 시작됩니다(이전 묶음은 계속 붙여넣을 수 있음).",
                    "\(d) after your last capture the count resets to 0 and the next capture starts a new batch (the previous batch still pastes)."))
        }
        paste += " " + L("바로 새로 시작하려면 \(newBatch) 키를 누르세요.", "Press \(newBatch) to start over right away.")
        pasteStep.stringValue = paste

        if watching {
            pasteMonitorStatus.stringValue = L("✓ 붙여넣으면 자동으로 새 묶음", "✓ New batch after every paste")
            pasteMonitorStatus.textColor = .systemGreen
        } else if PasteMonitor.granted {
            pasteMonitorStatus.stringValue = L("허용됨 — 앱을 다시 시작하면 적용됩니다", "Allowed — relaunch to apply")
            pasteMonitorStatus.textColor = .systemOrange
        } else {
            pasteMonitorStatus.stringValue = L("아직 허용되지 않음", "Not allowed yet")
            pasteMonitorStatus.textColor = .systemOrange
        }
        pasteMonitorButton.isHidden = watching
        pasteMonitorButton.title = PasteMonitor.granted ? L("앱 다시 시작", "Relaunch") : L("입력 모니터링 허용…", "Allow Input Monitoring…")
        loginCheckbox.state = LoginItem.isEnabled ? .on : .off
    }

    override func makeKeyAndOrderFront(_ sender: Any?) {
        super.makeKeyAndOrderFront(sender)
        // Permission changes happen in System Settings; poll while the guide is open.
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in self?.refresh() }
    }

    override func close() {
        timer?.invalidate()
        timer = nil
        super.close()
    }

    @objc private func permissionClicked() { ScreenPermission.request() }
    @objc private func relaunchClicked() { relaunchApp() }
    @objc private func pasteMonitorClicked() {
        if PasteMonitor.granted { relaunchApp() } else { PasteMonitor.request() }
        refresh()
    }

    @objc private func loginClicked() {
        if LoginItem.needsApproval {
            NSWorkspace.shared.open(Config.loginItemsSettingsURL)
        } else {
            LoginItem.set(loginCheckbox.state == .on)
        }
        refresh()
    }

    @objc private func doneClicked() {
        UserDefaults.standard.set(true, forKey: DefaultsKey.didShowOnboarding)
        close()
    }
}

private extension NSStackView {
    convenience init(views: [NSView], orientation: NSUserInterfaceLayoutOrientation, alignment: NSLayoutConstraint.Attribute) {
        self.init(views: views)
        self.orientation = orientation
        self.alignment = alignment
        self.spacing = 4
    }
}
