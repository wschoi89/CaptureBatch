import Foundation

/// Captured images on disk: ~/Library/Caches/CaptureBatch/batches/<batchID>/001.png, 002.png, …
///
/// The path must not contain spaces: macOS Terminal escapes spaces ("Application\ Support") when it pastes
/// file paths, and Claude Code then fails to recognize them as images. Hence Caches, not Application Support.
final class BatchStore {
    let root: URL
    private(set) var batchID: String?
    private(set) var images: [URL] = []
    private let defaults = UserDefaults.standard
    private let fm = FileManager.default

    var lastCaptureAt: Date? {
        get { defaults.object(forKey: DefaultsKey.lastCaptureAt) as? Date }
        set { defaults.set(newValue, forKey: DefaultsKey.lastCaptureAt) }
    }
    var lastCopiedBatchID: String? {
        get { defaults.string(forKey: DefaultsKey.lastCopiedBatchID) }
        set { defaults.set(newValue, forKey: DefaultsKey.lastCopiedBatchID) }
    }

    init() {
        let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        root = caches.appendingPathComponent("CaptureBatch/batches", isDirectory: true)
    }

    func batchDir(_ id: String) -> URL { root.appendingPathComponent(id, isDirectory: true) }

    /// Continue the current batch after a relaunch.
    func restore() {
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        guard let id = defaults.string(forKey: DefaultsKey.currentBatchID) else { return }
        let dir = batchDir(id)
        let names = (try? fm.contentsOfDirectory(atPath: dir.path)) ?? []
        let pngs = names.filter { $0.range(of: #"^\d{3}\.png$"#, options: .regularExpression) != nil }.sorted()
        if pngs.isEmpty {
            setBatchID(nil)
        } else {
            batchID = id
            images = pngs.map { dir.appendingPathComponent($0) }
        }
    }

    /// Delete batch folders older than Config.keepBatchesFor and leftover temp captures.
    func cleanup() {
        let keep = Set([batchID, lastCopiedBatchID].compactMap { $0 })
        let cutoff = Date().addingTimeInterval(-Config.keepBatchesFor)
        let entries = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey])) ?? []
        for url in entries {
            let name = url.lastPathComponent
            if name.hasPrefix("capture-tmp-") { try? fm.removeItem(at: url); continue }
            guard !keep.contains(name),
                  let v = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey]),
                  v.isDirectory == true,
                  let modified = v.contentModificationDate, modified < cutoff else { continue }
            try? fm.removeItem(at: url)
        }
    }

    func tempCaptureURL() -> URL {
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        // screencapture refuses file names starting with "." ("cannot write file to intended destination").
        return root.appendingPathComponent("capture-tmp-\(UUID().uuidString).png")
    }

    /// Move a captured temp file into the current batch as the next number, creating the batch if needed.
    func add(capturedFile tmp: URL) throws {
        let id: String
        if let current = batchID {
            id = current
        } else {
            id = Self.newBatchID()
            setBatchID(id)
        }
        let dir = batchDir(id)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(String(format: "%03d.png", images.count + 1))
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.moveItem(at: tmp, to: dest)
        images.append(dest)
        lastCaptureAt = Date()
    }

    func removeLast() {
        guard let last = images.popLast() else { return }
        try? fm.removeItem(at: last)
    }

    /// Remove one image and renumber the rest so names stay 001…N (add() relies on that).
    func remove(at index: Int) {
        guard images.indices.contains(index) else { return }
        try? fm.removeItem(at: images[index])
        images.remove(at: index)
        for i in index..<images.count {
            let dest = images[i].deletingLastPathComponent().appendingPathComponent(String(format: "%03d.png", i + 1))
            if (try? fm.moveItem(at: images[i], to: dest)) != nil { images[i] = dest }
        }
    }

    /// Start a new batch. Old files stay (they may still be on the clipboard); cleanup() removes them later.
    func startNew() {
        setBatchID(nil)
        images = []
        lastCaptureAt = nil
    }

    private func setBatchID(_ id: String?) {
        batchID = id
        defaults.set(id, forKey: DefaultsKey.currentBatchID)
    }

    private static func newBatchID() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss-SSS"
        return f.string(from: Date())
    }
}
