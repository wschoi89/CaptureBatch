import AppKit

/// Flow: shortcut → area capture → after every capture the whole batch is written to the clipboard
/// as file URLs → one ⌘V in ChatGPT / Claude / Claude Code attaches every image separately.
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = BatchStore()
    private let hotKeys = HotKeyCenter()
    private let defaults = UserDefaults.standard
    private var statusItem: NSStatusItem!
    private var expiryTimer: Timer?
    private var thumbnails: [URL: NSImage] = [:]
    private weak var thumbnailStrip: ThumbnailStripView?
    private weak var countItem: NSMenuItem?
    private var countTitle: String {
        let n = store.images.count
        return L("현재 묶음: \(n)장", n == 1 ? "Current batch: 1 image" : "Current batch: \(n) images")
    }
    private var isCapturing = false
    private var hotKeyFailures: [Int] = []          // 1: capture, 2: new batch
    private var settingsWindow: ShortcutSettingsWindow?
    private var onboardingWindow: OnboardingWindow?
    private lazy var pasteMonitor = PasteMonitor { [weak self] in self?.pasteDetected() }

    // MARK: Settings

    var captureHotKey: HotKeySpec {
        get { loadHotKey(DefaultsKey.captureKeyCode, DefaultsKey.captureModifiers) ?? Config.defaultCaptureHotKey }
        set { saveHotKey(newValue, DefaultsKey.captureKeyCode, DefaultsKey.captureModifiers) }
    }
    var newBatchHotKey: HotKeySpec {
        get { loadHotKey(DefaultsKey.newBatchKeyCode, DefaultsKey.newBatchModifiers) ?? Config.defaultNewBatchHotKey }
        set { saveHotKey(newValue, DefaultsKey.newBatchKeyCode, DefaultsKey.newBatchModifiers) }
    }
    private func loadHotKey(_ codeKey: String, _ modKey: String) -> HotKeySpec? {
        guard defaults.object(forKey: codeKey) != nil, defaults.object(forKey: modKey) != nil else { return nil }
        return HotKeySpec(keyCode: UInt32(defaults.integer(forKey: codeKey)), modifiers: UInt32(defaults.integer(forKey: modKey)))
    }
    private func saveHotKey(_ spec: HotKeySpec, _ codeKey: String, _ modKey: String) {
        defaults.set(Int(spec.keyCode), forKey: codeKey)
        defaults.set(Int(spec.modifiers), forKey: modKey)
    }

    /// A capture this long after the previous one starts a new batch; 0 = never.
    var newBatchDelay: TimeInterval {
        get { defaults.double(forKey: DefaultsKey.newBatchDelay) }
        set { defaults.set(newValue, forKey: DefaultsKey.newBatchDelay) }
    }
    /// True if the next capture will start a new batch (the current one has timed out).
    private var nextCaptureStartsNewBatch: Bool {
        guard newBatchDelay > 0, !store.images.isEmpty, let last = store.lastCaptureAt else { return false }
        return Date().timeIntervalSince(last) > newBatchDelay
    }

    /// Also put the file paths as plain text. macOS Terminal pastes nothing when the clipboard holds only
    /// file URLs (Claude Code then says "No image found in clipboard"); with path text it pastes the paths
    /// and Claude Code attaches them as images. Browsers still attach the files and ignore the text.
    private var pathText: Bool {
        get { defaults.bool(forKey: DefaultsKey.pathText) }
        set { defaults.set(newValue, forKey: DefaultsKey.pathText) }
    }
    private var autoCopy: Bool {
        get { defaults.bool(forKey: DefaultsKey.autoCopy) }
        set { defaults.set(newValue, forKey: DefaultsKey.autoCopy) }
    }
    /// changeCount right after our last write; tells whether the clipboard still holds our batch.
    private var ownChangeCount: Int {
        get { defaults.integer(forKey: DefaultsKey.ownChangeCount) }
        set { defaults.set(newValue, forKey: DefaultsKey.ownChangeCount) }
    }
    private var copiedCount: Int {
        get { defaults.integer(forKey: DefaultsKey.copiedCount) }
        set { defaults.set(newValue, forKey: DefaultsKey.copiedCount) }
    }

    // MARK: Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: [DefaultsKey.autoCopy: true, DefaultsKey.pathText: true,
                                     DefaultsKey.newBatchDelay: Config.defaultNewBatchDelay, DefaultsKey.ownChangeCount: -1])
        store.restore()
        store.cleanup()
        scheduleExpiry()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu

        registerHotKeys()
        startPasteMonitor()

        refreshStatus()
        Log.write("launch \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "?"): screen permission=\(ScreenPermission.granted) input monitoring=\(PasteMonitor.granted)")

        let reopenGuide = defaults.bool(forKey: DefaultsKey.showGuideAfterRelaunch)
        defaults.removeObject(forKey: DefaultsKey.showGuideAfterRelaunch)
        if reopenGuide || !defaults.bool(forKey: DefaultsKey.didShowOnboarding) || !ScreenPermission.granted {
            showOnboarding()
        }
    }

    /// Opening the app again while it runs (Finder, Spotlight, Launchpad) shows the guide,
    /// since a menu bar app has no window and would otherwise look like it did nothing.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showOnboarding()
        return false
    }

    // MARK: Hotkeys

    func registerHotKeys() {
        hotKeys.unregisterAll()
        hotKeyFailures = []
        if !hotKeys.register(captureHotKey, id: 1, action: { [weak self] in self?.capture() }) { hotKeyFailures.append(1) }
        if !hotKeys.register(newBatchHotKey, id: 2, action: { [weak self] in self?.newBatch() }) { hotKeyFailures.append(2) }
        Log.write("hotkeys: capture=\(captureHotKey.display) newBatch=\(newBatchHotKey.display) failed=\(hotKeyFailures)")
        onboardingWindow?.refresh()
    }
    func suspendHotKeys() { hotKeys.unregisterAll() }

    /// Starts watching for ⌘V / ⌃V once Input Monitoring is allowed (called at launch, by the guide while it is
    /// open, and before each capture, so a permission granted later takes effect without a relaunch if
    /// macOS allows it).
    /// Not after asking for the permission in this process: the guide relaunches instead (see PasteMonitor).
    func startPasteMonitor() {
        if PasteMonitor.requestedThisSession { return }
        _ = pasteMonitor.start()
    }
    var pasteMonitorRunning: Bool { pasteMonitor.isRunning }

    @objc func enablePasteMonitor() {
        if !PasteMonitor.granted { PasteMonitor.request() }
        startPasteMonitor()
        if !pasteMonitor.isRunning { showOnboarding() }  // the guide relaunches once the permission is granted
    }
    func hotKeyFailed(_ id: Int) -> Bool { hotKeyFailures.contains(id) }

    // MARK: Windows

    @objc func showOnboarding() {
        if onboardingWindow == nil { onboardingWindow = OnboardingWindow(app: self) }
        activateApp()
        onboardingWindow?.refresh()
        onboardingWindow?.makeKeyAndOrderFront(nil)
    }

    @objc func openShortcutSettings() {
        if settingsWindow == nil { settingsWindow = ShortcutSettingsWindow(app: self) }
        activateApp()
        settingsWindow?.refresh()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let n = store.images.count

        let count = info(countTitle)
        menu.addItem(count)
        countItem = count
        if n > 0 {
            if clipboardIsOurs, store.lastCopiedBatchID == store.batchID, copiedCount == n {
                menu.addItem(info(L("클립보드에 복사됨 — ⌘V로 붙여넣기", "On the clipboard — paste with ⌘V")))
            } else {
                menu.addItem(info(L("클립보드에 없음 — \"묶음 복사\"로 다시 복사", "Not on the clipboard — use \"Copy Batch\"")))
            }
            if newBatchDelay > 0, let last = store.lastCaptureAt {
                let left = max(0, Int(newBatchDelay - Date().timeIntervalSince(last)))
                menu.addItem(info(L("\(left)초 안에 캡처하면 이 묶음에 추가", "Capture within \(left)s to add to this batch")))
            }
        } else if copiedCount > 0, clipboardIsOurs {
            // The batch expired, but its images are still on the clipboard.
            menu.addItem(info(L("클립보드: 이전 묶음 \(copiedCount)장 — 아직 ⌘V로 붙여넣기 가능",
                                "Clipboard: previous batch (\(copiedCount)) — still pastes with ⌘V")))
        }
        if n > 0 { addThumbnails(to: menu) }
        if !ScreenPermission.granted {
            menu.addItem(item(L("⚠︎ 화면 기록 권한 필요…", "⚠︎ Screen Recording permission needed…"), #selector(showOnboarding)))
        }
        for id in hotKeyFailures {
            let spec = id == 1 ? captureHotKey : newBatchHotKey
            menu.addItem(item(L("⚠︎ \(spec.display) 단축키를 다른 앱이 사용 중…", "⚠︎ Shortcut \(spec.display) is used by another app…"),
                              #selector(openShortcutSettings)))
        }
        menu.addItem(.separator())

        let cap = item(isCapturing ? L("캡처 중…", "Capturing…") : L("캡처", "Capture"), #selector(capture), hotKey: captureHotKey)
        cap.isEnabled = !isCapturing
        menu.addItem(cap)
        let copy = item(L("묶음 복사", "Copy Batch"), #selector(copyBatchAction))
        copy.isEnabled = n > 0
        menu.addItem(copy)
        menu.addItem(item(L("새 묶음", "New Batch"), #selector(newBatch), hotKey: newBatchHotKey))
        let del = item(L("마지막 장 삭제", "Delete Last Image"), #selector(deleteLast))
        del.isEnabled = n > 0
        menu.addItem(del)
        menu.addItem(item(L("폴더 열기", "Show in Finder"), #selector(openFolder)))
        menu.addItem(.separator())

        let settings = NSMenu()
        let auto = item(L("캡처마다 자동 복사", "Copy After Every Capture"), #selector(toggleAutoCopy))
        auto.state = autoCopy ? .on : .off
        settings.addItem(auto)
        let delays = NSMenu()
        for t in Config.newBatchDelayChoices {
            let d = item(t == 0 ? L("사용 안 함 (직접 새 묶음)", "Never (only New Batch)") : durationText(t), #selector(setNewBatchDelay(_:)))
            d.representedObject = t
            d.state = t == newBatchDelay ? .on : .off
            delays.addItem(d)
        }
        let delaysItem = NSMenuItem(title: L("새 묶음 시작 시간", "Start New Batch After"), action: nil, keyEquivalent: "")
        delaysItem.submenu = delays
        settings.addItem(delaysItem)
        let paste = item(L("붙여넣으면 새 묶음", "New Batch After Pasting"), #selector(enablePasteMonitor))
        paste.state = pasteMonitor.isRunning ? .on : .off
        paste.isEnabled = !pasteMonitor.isRunning
        settings.addItem(paste)
        let pt = item(L("경로 텍스트도 복사 (터미널용)", "Also Copy Paths as Text (for Terminal)"), #selector(togglePathText))
        pt.state = pathText ? .on : .off
        settings.addItem(pt)
        settings.addItem(.separator())
        let login = item(L("로그인 시 자동 실행", "Open at Login"), #selector(toggleLoginItem))
        login.state = LoginItem.isEnabled ? .on : (LoginItem.needsApproval ? .mixed : .off)
        settings.addItem(login)
        settings.addItem(item(L("단축키…", "Shortcuts…"), #selector(openShortcutSettings)))
        let settingsItem = NSMenuItem(title: L("설정", "Settings"), action: nil, keyEquivalent: "")
        settingsItem.submenu = settings
        menu.addItem(settingsItem)
        menu.addItem(item(L("사용 방법…", "How to Use…"), #selector(showOnboarding)))
        menu.addItem(.separator())
        menu.addItem(item(L("피드백 보내기…", "Send Feedback…"), #selector(sendFeedback)))
        menu.addItem(item(L("문제 신고…", "Report a Problem…"), #selector(reportProblem)))
        menu.addItem(item(L("업데이트 확인…", "Check for Updates…"), #selector(checkForUpdates)))
        menu.addItem(info("CaptureBatch \(appVersion) · macOS \(macOSVersion)"))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L("CaptureBatch 종료", "Quit CaptureBatch"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    // MARK: Thumbnails

    /// One row of thumbnails (click to open, ✕ to delete), updated in place while the menu stays open.
    private func addThumbnails(to menu: NSMenu) {
        menu.addItem(.separator())
        let strip = ThumbnailStripView()
        strip.onOpen = { [weak self] i in self?.openImage(at: i) }
        strip.onDelete = { [weak self] i in self?.deleteImage(at: i) }
        strip.update(images: store.images.map { thumbnail(for: $0) })
        let row = NSMenuItem()
        row.view = strip
        menu.addItem(row)
        thumbnailStrip = strip
        thumbnails = thumbnails.filter { store.images.contains($0.key) }   // drop deleted/old images
    }

    /// Scaled to fit the strip cell (2× pixels for Retina), cached per file.
    private func thumbnail(for url: URL) -> NSImage? {
        if let t = thumbnails[url] { return t }
        guard let src = NSImage(contentsOf: url), src.size.width > 0, src.size.height > 0 else { return nil }
        let box = ThumbnailStripView.cell
        let scale = min(box.width * 2 / src.size.width, box.height * 2 / src.size.height, 1)
        let size = NSSize(width: max(1, (src.size.width * scale).rounded()), height: max(1, (src.size.height * scale).rounded()))
        let t = NSImage(size: size, flipped: false) { rect in src.draw(in: rect); return true }
        thumbnails[url] = t
        return t
    }

    private func openImage(at index: Int) {
        guard store.images.indices.contains(index) else { return }
        statusItem.menu?.cancelTracking()
        NSWorkspace.shared.open(store.images[index])
    }

    private func deleteImage(at index: Int) {
        guard store.images.indices.contains(index) else { return }
        let wasOurs = clipboardIsOurs
        thumbnails = [:]                      // files are renumbered
        store.remove(at: index)
        Log.write("deleted image \(index + 1); \(store.images.count) left")
        if store.images.isEmpty {
            clearClipboardIfOurs()
        } else if autoCopy || wasOurs {
            copyBatch()
        }
        scheduleExpiry()
        refreshStatus()
        // Refresh the open menu in place.
        if store.images.isEmpty {
            statusItem.menu?.cancelTracking()
        } else {
            thumbnailStrip?.update(images: store.images.map { thumbnail(for: $0) })
            countItem?.title = countTitle
        }
    }

    private func info(_ title: String) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.isEnabled = false
        return i
    }

    private func item(_ title: String, _ action: Selector, hotKey: HotKeySpec? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: hotKey?.keyEquivalent ?? "")
        if let hotKey, !hotKey.keyEquivalent.isEmpty { i.keyEquivalentModifierMask = hotKey.menuModifiers }
        i.target = self
        return i
    }

    private func refreshStatus() {
        guard let button = statusItem?.button else { return }
        button.image = NSImage(systemSymbolName: isCapturing ? "camera.fill" : "camera", accessibilityDescription: "CaptureBatch")
        button.image?.isTemplate = true
        button.imagePosition = .imageLeading
        button.title = " \(store.images.count)"
    }

    // MARK: Capture

    @objc func capture() {
        guard !isCapturing else { return }
        startPasteMonitor()
        guard ScreenPermission.granted else {
            // Without permission screencapture records only the wallpaper; show the guide instead.
            showOnboarding()
            return
        }

        let tmp = store.tempCaptureURL()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        // Interactive area selection (Space toggles window mode, Esc cancels); macOS handles multiple displays and Retina.
        p.arguments = ["-i", tmp.path]
        let outPipe = Pipe()
        p.standardError = outPipe
        p.standardOutput = outPipe
        p.terminationHandler = { [weak self] proc in
            let out = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let status = proc.terminationStatus
            DispatchQueue.main.async { self?.finishCapture(tmp, status: status, output: out) }
        }
        do {
            try p.run()
            isCapturing = true
            refreshStatus()
        } catch {
            alert(L("캡처를 시작하지 못했습니다", "Could not start the capture"), error.localizedDescription)
        }
    }

    private func finishCapture(_ tmp: URL, status: Int32, output: String) {
        isCapturing = false
        defer { refreshStatus() }

        let size = (try? FileManager.default.attributesOfItem(atPath: tmp.path)[.size] as? Int) ?? 0
        Log.write("capture: status=\(status) bytes=\(size) output=\(output.isEmpty ? "-" : output)")
        guard size > 0 else {
            try? FileManager.default.removeItem(at: tmp)
            // Esc cancels silently (no file, no output) and leaves the batch unchanged.
            if !output.isEmpty {
                alert(L("캡처에 실패했습니다", "Capture failed"), "screencapture: \(output)\n\n\(L("로그", "Log")): \(Log.url.path)")
            }
            return
        }

        if !store.images.isEmpty {
            if nextCaptureStartsNewBatch {
                Log.write("new batch: more than \(Int(newBatchDelay))s since last capture")
                newBatch()
            }
        }
        do {
            try store.add(capturedFile: tmp)
        } catch {
            try? FileManager.default.removeItem(at: tmp)
            alert(L("캡처 파일을 저장하지 못했습니다", "Could not save the capture"), error.localizedDescription)
            return
        }
        if autoCopy { copyBatch() }
        scheduleExpiry()
    }

    // MARK: Clipboard

    /// All paths separated by spaces, shell-escaped (paths normally contain no spaces).
    private var pathTextValue: String {
        store.images.map { $0.path.replacingOccurrences(of: " ", with: "\\ ") }.joined(separator: " ")
    }

    @objc func copyBatchAction() { copyBatch() }

    private func copyBatch() {
        guard !store.images.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        // One item per image with public.file-url (like copying files in Finder);
        // the first item also carries all paths as text when pathText is on.
        let text = pathTextValue
        let items = store.images.enumerated().map { (i, url) -> NSPasteboardItem in
            let item = NSPasteboardItem()
            item.setString(url.absoluteString, forType: .fileURL)
            if i == 0 && pathText { item.setString(text, forType: .string) }
            return item
        }
        let ok = pb.writeObjects(items)
        ownChangeCount = pb.changeCount
        copiedCount = ok ? store.images.count : 0
        store.lastCopiedBatchID = store.batchID
        Log.write("clipboard: ok=\(ok) images=\(store.images.count) pathText=\(pathText)")
        if !ok { alert(L("클립보드에 쓰지 못했습니다", "Could not write to the clipboard"), L("다시 시도해 주세요.", "Please try again.")) }
        refreshStatus()
    }

    /// True if changeCount is unchanged since our write and every file on the clipboard is in our folder.
    private var clipboardIsOurs: Bool {
        let pb = NSPasteboard.general
        guard pb.changeCount == ownChangeCount else { return false }
        let urls = (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        let rootPath = store.root.standardizedFileURL.path + "/"
        return !urls.isEmpty && urls.allSatisfy { $0.standardizedFileURL.path.hasPrefix(rootPath) }
    }

    /// Called when the batch becomes empty. Never touches clipboard content written by another app.
    private func clearClipboardIfOurs() {
        if clipboardIsOurs { NSPasteboard.general.clearContents() }
        ownChangeCount = -1
        copiedCount = 0
    }

    // MARK: Actions

    /// When the new-batch delay passes, end the batch so the menu bar shows 0. The clipboard is left alone,
    /// so the previous batch can still be pasted until something else is copied.
    private func scheduleExpiry() {
        expiryTimer?.invalidate()
        expiryTimer = nil
        guard newBatchDelay > 0, !store.images.isEmpty, let last = store.lastCaptureAt else { return }
        let fire = last.addingTimeInterval(newBatchDelay)
        if fire <= Date() { expireBatch(); return }
        let t = Timer(fire: fire, interval: 0, repeats: false) { [weak self] _ in self?.expireBatch() }
        RunLoop.main.add(t, forMode: .common)
        expiryTimer = t
    }

    private func expireBatch() {
        guard !store.images.isEmpty else { return }
        Log.write("batch ended: \(Int(newBatchDelay))s since last capture (\(store.images.count) image(s) stay on the clipboard)")
        store.startNew()
        refreshStatus()
    }

    /// ⌘V or ⌃V somewhere while the pasteboard holds this batch: it has been pasted, so the next capture starts a
    /// new batch. The pasteboard is left alone, so the same batch pastes again until something else is copied.
    private func pasteDetected() {
        guard !store.images.isEmpty, !isCapturing,
              NSPasteboard.general.changeCount == ownChangeCount,
              store.lastCopiedBatchID == store.batchID, copiedCount == store.images.count else { return }
        Log.write("pasted: new batch (\(store.images.count) image(s) stay on the clipboard)")
        expiryTimer?.invalidate()
        expiryTimer = nil
        store.startNew()
        refreshStatus()
    }

    @objc func newBatch() {
        expiryTimer?.invalidate()
        store.startNew()
        clearClipboardIfOurs()
        refreshStatus()
    }

    @objc func deleteLast() {
        guard !store.images.isEmpty else { return }
        let wasOurs = clipboardIsOurs
        thumbnails = [:]                      // the next capture reuses this file name
        store.removeLast()
        if store.images.isEmpty {
            clearClipboardIfOurs()
        } else if autoCopy || wasOurs {
            copyBatch()   // do not leave the deleted file's path on the clipboard
        }
        scheduleExpiry()
        refreshStatus()
    }

    @objc func setNewBatchDelay(_ sender: NSMenuItem) {
        guard let t = sender.representedObject as? TimeInterval else { return }
        newBatchDelay = t
        scheduleExpiry()
        onboardingWindow?.refresh()
    }

    @objc func togglePathText() {
        pathText.toggle()
        if clipboardIsOurs && !store.images.isEmpty { copyBatch() }
    }

    @objc func toggleAutoCopy() {
        autoCopy.toggle()
        if autoCopy && !store.images.isEmpty { copyBatch() }
    }

    @objc func toggleLoginItem() {
        if LoginItem.needsApproval {
            NSWorkspace.shared.open(Config.loginItemsSettingsURL)
            return
        }
        LoginItem.set(!LoginItem.isEnabled)
        onboardingWindow?.refresh()
    }

    // MARK: Feedback (GitHub)

    private var appVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }
    private var macOSVersion: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }

    /// Opens a GitHub issue form with the version fields pre-filled (field ids match .github/ISSUE_TEMPLATE).
    private func openIssue(template: String) {
        var c = URLComponents(url: Config.repoURL.appendingPathComponent("issues/new"), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "template", value: template),
                        URLQueryItem(name: "version", value: appVersion),
                        URLQueryItem(name: "macos", value: "macOS \(macOSVersion)")]
        if let url = c.url { NSWorkspace.shared.open(url) }
    }

    @objc func sendFeedback() { openIssue(template: "feature_request.yml") }
    @objc func reportProblem() { openIssue(template: "bug_report.yml") }
    @objc func checkForUpdates() { NSWorkspace.shared.open(Config.repoURL.appendingPathComponent("releases/latest")) }

    @objc func openFolder() {
        let dir = store.batchID.map(store.batchDir) ?? store.root
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }

    private func alert(_ title: String, _ text: String) {
        activateApp()
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.addButton(withTitle: "OK")
        a.runModal()
    }
}
