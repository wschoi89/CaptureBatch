import AppKit

/// A single row of thumbnails shown inside the menu. Click a thumbnail to open it in Preview,
/// click its ✕ to delete it. Scrolls horizontally when there are more than `maxVisible` images.
final class ThumbnailStripView: NSView {
    static let cell = NSSize(width: 96, height: 60)
    static let spacing: CGFloat = 8
    static let inset: CGFloat = 14       // lines up with menu item text
    static let maxVisible = 4

    var onOpen: (Int) -> Void = { _ in }
    var onDelete: (Int) -> Void = { _ in }

    private let scroll = NSScrollView()
    private let content = NSView()

    init() {
        super.init(frame: .zero)
        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.verticalScrollElasticity = .none
        scroll.documentView = content
        addSubview(scroll)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func update(images: [NSImage?]) {
        content.subviews.forEach { $0.removeFromSuperview() }
        let c = Self.cell, gap = Self.spacing

        for (i, image) in images.enumerated() {
            let x = CGFloat(i) * (c.width + gap)

            let thumb = NSButton(frame: NSRect(x: x, y: 0, width: c.width, height: c.height))
            thumb.isBordered = false
            thumb.title = ""
            thumb.image = image
            thumb.imageScaling = .scaleProportionallyUpOrDown
            thumb.wantsLayer = true
            thumb.layer?.cornerRadius = 6
            thumb.layer?.masksToBounds = true
            thumb.layer?.borderWidth = 1
            thumb.layer?.borderColor = NSColor.separatorColor.cgColor
            thumb.layer?.backgroundColor = NSColor.quaternaryLabelColor.cgColor
            thumb.tag = i
            thumb.target = self
            thumb.action = #selector(openClicked(_:))
            thumb.toolTip = L("미리보기로 열기", "Open in Preview")
            content.addSubview(thumb)

            let number = NSTextField(labelWithString: "\(i + 1)")
            number.font = .boldSystemFont(ofSize: 10)
            number.textColor = .white
            number.alignment = .center
            number.wantsLayer = true
            number.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.55).cgColor
            number.layer?.cornerRadius = 4
            number.frame = NSRect(x: x + 4, y: 4, width: i + 1 >= 10 ? 22 : 16, height: 14)
            content.addSubview(number)

            let close = NSButton(frame: NSRect(x: x + c.width - 22, y: c.height - 22, width: 20, height: 20))
            close.isBordered = false
            close.title = ""
            let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
                .applying(NSImage.SymbolConfiguration(paletteColors: [.white, NSColor.black.withAlphaComponent(0.65)]))
            close.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: L("삭제", "Delete"))?
                .withSymbolConfiguration(config)
            close.tag = i
            close.target = self
            close.action = #selector(deleteClicked(_:))
            close.toolTip = L("이 장 삭제", "Delete this image")
            content.addSubview(close)
        }

        let total = max(0, CGFloat(images.count) * (c.width + gap) - gap)
        let visible = min(total, CGFloat(Self.maxVisible) * (c.width + gap) - gap)
        content.frame = NSRect(x: 0, y: 0, width: total, height: c.height)
        scroll.frame = NSRect(x: Self.inset, y: 6, width: visible, height: c.height)
        frame = NSRect(x: 0, y: 0, width: visible + Self.inset * 2, height: c.height + 12)
    }

    @objc private func openClicked(_ sender: NSButton) { onOpen(sender.tag) }
    @objc private func deleteClicked(_ sender: NSButton) { onDelete(sender.tag) }
}
