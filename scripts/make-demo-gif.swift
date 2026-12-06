// Renders docs/demo.gif: an illustration of the CaptureBatch flow
// (capture a chart, scroll down and capture a table, switch to Terminal and capture an error →
// thumbnails in the menu → one ⌘V attaches all three).
// Usage: swift scripts/make-demo-gif.swift [output.gif]
import AppKit
import ImageIO
import UniformTypeIdentifiers

let W: CGFloat = 800, H: CGFloat = 480
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/demo.gif"

enum Scene { case doc(scroll: CGFloat), terminal, chat }

struct Frame {
    var scene = Scene.doc(scroll: 0)
    var count = 0
    var selection: CGRect?
    var flash = false
    var menu = false
    var attachments = 0
    var keycap: String?
    var caption = ""
    var delay = 0.1
}

// Screen rects of the three captures (top-left origin).
let docScrolled: CGFloat = 250
let regions = [
    CGRect(x: 78, y: 134, width: 274, height: 190),   // chart, top of the page
    CGRect(x: 78, y: 98, width: 644, height: 238),    // table, after scrolling down
    CGRect(x: 210, y: 259, width: 492, height: 96),   // error, in another app
]

func color(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

func fill(_ r: CGRect, _ c: NSColor, radius: CGFloat = 0) {
    c.setFill()
    NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
}

func stroke(_ r: CGRect, _ c: NSColor, radius: CGFloat = 0, width: CGFloat = 1, dash: [CGFloat] = []) {
    c.setStroke()
    let p = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
    p.lineWidth = width
    if !dash.isEmpty { p.setLineDash(dash, count: dash.count, phase: 0) }
    p.stroke()
}

func text(_ s: String, _ at: CGPoint, size: CGFloat, weight: NSFont.Weight = .regular, _ c: NSColor = .black,
          center: Bool = false, mono: Bool = false) {
    let font = mono ? NSFont.monospacedSystemFont(ofSize: size, weight: weight) : NSFont.systemFont(ofSize: size, weight: weight)
    let a = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: c])
    var p = at
    if center { p.x -= a.size().width / 2 }
    a.draw(at: p)
}

func symbol(_ name: String, in r: CGRect, _ c: NSColor) {
    guard let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: r.height, weight: .medium).applying(.init(paletteColors: [c]))) else { return }
    let s = img.size
    let rect = CGRect(x: r.midX - s.width / 2, y: r.midY - s.height / 2, width: s.width, height: s.height)
    img.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
}

func drawCGImage(_ img: CGImage, in r: CGRect) {
    NSImage(cgImage: img, size: r.size).draw(in: r, from: .zero, operation: .sourceOver, fraction: 1,
                                             respectFlipped: true, hints: nil)
}

func closeButton(center c: CGPoint) {
    fill(CGRect(x: c.x - 8, y: c.y - 8, width: 16, height: 16), color(0x000000, 0.65), radius: 8)
    NSColor.white.setStroke()
    let p = NSBezierPath()
    p.lineWidth = 1.6
    p.move(to: CGPoint(x: c.x - 3.5, y: c.y - 3.5)); p.line(to: CGPoint(x: c.x + 3.5, y: c.y + 3.5))
    p.move(to: CGPoint(x: c.x + 3.5, y: c.y - 3.5)); p.line(to: CGPoint(x: c.x - 3.5, y: c.y + 3.5))
    p.stroke()
}

func badge(_ n: Int, at p: CGPoint) {
    fill(CGRect(x: p.x, y: p.y, width: 16, height: 15), color(0x000000, 0.6), radius: 4)
    text("\(n)", CGPoint(x: p.x + 8, y: p.y), size: 10.5, weight: .bold, .white, center: true)
}

let docRect = CGRect(x: 60, y: 54, width: 680, height: 352)
let termRect = CGRect(x: 196, y: 128, width: 548, height: 262)

func window(_ title: String, _ r: CGRect = docRect, active: Bool = true, dark: Bool = false) {
    fill(r.offsetBy(dx: 0, dy: 4), color(0x000000, active ? 0.14 : 0.08), radius: 11)
    fill(r, dark ? color(0x1E1F29) : .white, radius: 10)
    let bar = dark ? color(0x2B2D3A) : color(0xECECEE)
    fill(CGRect(x: r.minX, y: r.minY, width: r.width, height: 30), bar, radius: 10)
    fill(CGRect(x: r.minX, y: r.minY + 20, width: r.width, height: 10), bar)
    for (i, c) in [0xFF5F57, 0xFEBC2E, 0x28C840].enumerated() {
        fill(CGRect(x: r.minX + 14 + CGFloat(i) * 20, y: r.minY + 9, width: 12, height: 12),
             active ? color(UInt32(c)) : color(0xCDCDD0), radius: 6)
    }
    text(title, CGPoint(x: r.midX, y: r.minY + 7), size: 13, weight: .semibold,
         dark ? color(0xC8CCD8) : color(active ? 0x3A3A3C : 0x9A9AA0), center: true)
}

/// A long report page, scrolled by `scroll` points, clipped to the window body.
func docContent(scroll: CGFloat, showScroller: Bool) {
    let body = CGRect(x: docRect.minX, y: docRect.minY + 30, width: docRect.width, height: docRect.height - 30)
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(rect: body).addClip()
    let o = CGPoint(x: body.minX, y: body.minY - scroll)   // page origin on screen
    func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + x, y: o.y + y) }

    text("Growth report — Q4", P(24, 18), size: 20, weight: .bold)
    // Chart
    let a = CGRect(x: o.x + 24, y: o.y + 56, width: 262, height: 178)
    text("Weekly signups", CGPoint(x: a.minX + 10, y: a.minY + 6), size: 14, weight: .semibold)
    let bars: [CGFloat] = [0.35, 0.5, 0.42, 0.68, 0.6, 0.85, 0.95]
    for (i, v) in bars.enumerated() {
        let h = 110 * v
        fill(CGRect(x: a.minX + 14 + CGFloat(i) * 34, y: a.maxY - 12 - h, width: 22, height: h),
             i == bars.count - 1 ? color(0x2F6FEB) : color(0x9DBCF5), radius: 3)
    }
    // Summary text
    text("Summary", P(316, 62), size: 14, weight: .semibold)
    for (i, w) in [320, 300, 330, 290, 310, 180].enumerated() {
        fill(CGRect(x: o.x + 316, y: o.y + 94 + CGFloat(i) * 20, width: CGFloat(w), height: 8), color(0xD5D8DE), radius: 4)
    }
    // Table further down
    text("Conversion by step", P(24, 268), size: 16, weight: .bold)
    let rows = [("Step", "Users", "Rate"), ("Visited pricing", "12,480", "100%"), ("Started trial", "3,912", "31.3%"),
                ("Invited a teammate", "1,604", "12.9%"), ("Added payment", "702", "5.6%"), ("Upgraded", "511", "4.1%")]
    for (i, r) in rows.enumerated() {
        let y = o.y + 300 + CGFloat(i) * 32
        if i == 0 { fill(CGRect(x: o.x + 24, y: y, width: 632, height: 32), color(0xF1F3F7), radius: 4) }
        else { fill(CGRect(x: o.x + 24, y: y, width: 632, height: 1), color(0xE3E5EA)) }
        let w: NSFont.Weight = i == 0 ? .semibold : .regular
        text(r.0, CGPoint(x: o.x + 38, y: y + 8), size: 13.5, weight: w)
        text(r.1, CGPoint(x: o.x + 400, y: y + 8), size: 13.5, weight: w)
        text(r.2, CGPoint(x: o.x + 560, y: y + 8), size: 13.5, weight: w, i == 5 ? color(0x1F9D55) : .black)
    }
    for (i, w) in [600, 560, 610, 420].enumerated() {
        fill(CGRect(x: o.x + 24, y: o.y + 520 + CGFloat(i) * 20, width: CGFloat(w), height: 8), color(0xD5D8DE), radius: 4)
    }
    if showScroller {
        let pageH: CGFloat = 620
        let h = body.height * body.height / pageH
        let y = body.minY + 4 + (body.height - h - 8) * (scroll / (pageH - body.height))
        fill(CGRect(x: body.maxX - 10, y: y, width: 6, height: h), color(0x000000, 0.35), radius: 3)
    }
    NSGraphicsContext.restoreGraphicsState()
}

func terminalContent() {
    let lines: [(String, UInt32)] = [
        ("~/app % npm run build", 0xE6E8EF), ("> app@1.4.0 build", 0x8B93A7), ("> vite build", 0x8B93A7),
        ("✓ 214 modules transformed.", 0x5FD38D), ("✗ Build failed in 1.92s", 0xFF6B6B),
        ("TypeError: Cannot read properties", 0xFF6B6B), ("  of undefined (reading 'map')", 0xFF6B6B),
        ("    at render (src/Chart.tsx:42:18)", 0x8B93A7), ("~/app % ", 0xE6E8EF),
    ]
    for (i, l) in lines.enumerated() {
        text(l.0, CGPoint(x: termRect.minX + 20, y: termRect.minY + 42 + CGFloat(i) * 23), size: 13.5, color(l.1), mono: true)
    }
}

func menuBar(app: String, count: Int, highlight: Bool, menuOpen: Bool) {
    fill(CGRect(x: 0, y: 0, width: W, height: 26), color(0xF4F4F6))
    fill(CGRect(x: 0, y: 26, width: W, height: 1), color(0xD0D0D4))
    symbol("apple.logo", in: CGRect(x: 14, y: 5, width: 16, height: 15), .black)
    var x: CGFloat = 44
    for (i, t) in [app, "File", "Edit", "View", "Window"].enumerated() {
        let weight: NSFont.Weight = i == 0 ? .bold : .regular
        text(t, CGPoint(x: x, y: 5), size: 13, weight: weight)
        let width = (t as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: weight)]).width
        x += width + 22
    }
    let item = CGRect(x: 672, y: 3, width: 50, height: 20)
    if highlight || menuOpen { fill(item, highlight ? color(0x2F6FEB) : color(0x000000, 0.12), radius: 5) }
    let fg: NSColor = highlight ? .white : .black
    symbol("camera.fill", in: CGRect(x: item.minX + 6, y: item.minY + 3, width: 20, height: 13), fg)
    text("\(count)", CGPoint(x: item.minX + 31, y: item.minY + 1), size: 13, weight: .semibold, fg)
    text("10:42", CGPoint(x: 740, y: 5), size: 13)
}

func menuPanel(count: Int, thumbs: [CGImage]) {
    let r = CGRect(x: 404, y: 30, width: 380, height: 214)
    fill(r.offsetBy(dx: 0, dy: 3), color(0x000000, 0.14), radius: 11)
    fill(r, color(0xFAFAFB), radius: 10)
    stroke(r, color(0xD0D0D4), radius: 10)
    text("Current batch: \(count) images", CGPoint(x: r.minX + 14, y: r.minY + 10), size: 13, color(0x6E6E73))
    text("On the clipboard — paste with ⌘V", CGPoint(x: r.minX + 14, y: r.minY + 30), size: 13, color(0x6E6E73))
    for (i, t) in thumbs.prefix(count).enumerated() {
        let cell = CGRect(x: r.minX + 14 + CGFloat(i) * 112, y: r.minY + 58, width: 104, height: 66)
        fill(cell, color(0xE6E7EA), radius: 6)
        drawCGImage(t, in: fit(CGSize(width: t.width, height: t.height), in: cell))
        stroke(cell, color(0xC9CACF), radius: 6)
        badge(i + 1, at: CGPoint(x: cell.minX + 4, y: cell.maxY - 19))
        closeButton(center: CGPoint(x: cell.maxX - 11, y: cell.minY + 11))
    }
    fill(CGRect(x: r.minX + 8, y: r.minY + 136, width: r.width - 16, height: 1), color(0xDDDDE1))
    for (i, row) in [("Capture", "⌃⇧4"), ("New Batch", "⌃⇧0"), ("Delete Last Image", "")].enumerated() {
        let y = r.minY + 144 + CGFloat(i) * 22
        text(row.0, CGPoint(x: r.minX + 14, y: y), size: 13)
        if !row.1.isEmpty { text(row.1, CGPoint(x: r.maxX - 46, y: y), size: 13, color(0x8E8E93)) }
    }
}

func fit(_ s: CGSize, in r: CGRect) -> CGRect {
    let k = min(r.width / s.width, r.height / s.height)
    let w = s.width * k, h = s.height * k
    return CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h)
}

func chatContent(attachments: Int, thumbs: [CGImage]) {
    // A generic AI chat window (not any specific product).
    fill(CGRect(x: 380, y: 104, width: 320, height: 34), color(0xEEF0F4), radius: 17)
    fill(CGRect(x: 396, y: 117, width: 230, height: 8), color(0xC9CDD6), radius: 4)
    fill(CGRect(x: 100, y: 156, width: 26, height: 26), color(0x2F6FEB), radius: 13)
    symbol("sparkle", in: CGRect(x: 100, y: 160, width: 26, height: 18), .white)
    for (i, w) in [380, 340, 250].enumerated() {
        fill(CGRect(x: 140, y: 162 + CGFloat(i) * 18, width: CGFloat(w), height: 8), color(0xD5D8DE), radius: 4)
    }
    let box = attachments > 0 ? CGRect(x: 100, y: 268, width: 600, height: 118) : CGRect(x: 100, y: 330, width: 600, height: 56)
    fill(box, .white, radius: 18)
    stroke(box, color(0xC9CBD1), radius: 18, width: 1.2)
    for (i, t) in thumbs.prefix(attachments).enumerated() {
        let cell = CGRect(x: box.minX + 14 + CGFloat(i) * 92, y: box.minY + 12, width: 82, height: 56)
        fill(cell, color(0xE6E7EA), radius: 8)
        drawCGImage(t, in: fit(CGSize(width: t.width, height: t.height), in: cell))
        stroke(cell, color(0xC9CACF), radius: 8)
    }
    text("Ask anything", CGPoint(x: box.minX + 18, y: box.maxY - 36), size: 15, color(0x9A9AA0))
    fill(CGRect(x: box.maxX - 46, y: box.maxY - 44, width: 32, height: 32), attachments > 0 ? .black : color(0xD5D8DE), radius: 16)
    symbol("arrow.up", in: CGRect(x: box.maxX - 46, y: box.maxY - 38, width: 32, height: 18), .white)
}

func render(_ f: Frame, thumbs: [CGImage]) -> CGImage {
    let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.translateBy(x: 0, y: H); ctx.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)

    fill(CGRect(x: 0, y: 0, width: W, height: H), color(0xC9D6EA))
    switch f.scene {
    case .doc(let scroll):
        window("Growth report — Q4")
        docContent(scroll: scroll, showScroller: scroll > 0 && scroll < docScrolled)
    case .terminal:
        window("Growth report — Q4", active: false)
        docContent(scroll: docScrolled, showScroller: false)
        window("zsh — ~/app", termRect, dark: true)
        terminalContent()
    case .chat:
        window("AI chat")
        chatContent(attachments: f.attachments, thumbs: thumbs)
    }
    if let sel = f.selection {
        let dim = NSBezierPath(rect: CGRect(x: 0, y: 27, width: W, height: H - 27))
        dim.append(NSBezierPath(rect: sel))
        dim.windingRule = .evenOdd
        color(0x000000, 0.28).setFill()
        dim.fill()
        stroke(sel, .white, width: 1.5, dash: [6, 4])
        text("\(Int(sel.width)) × \(Int(sel.height))", CGPoint(x: sel.maxX + 6, y: sel.maxY + 2), size: 11, weight: .medium, .white)
        if f.flash { fill(sel, color(0xFFFFFF, 0.7)) }
    }
    let app: String
    switch f.scene { case .doc: app = "Preview"; case .terminal: app = "Terminal"; case .chat: app = "Safari" }
    menuBar(app: app, count: f.count, highlight: f.flash, menuOpen: f.menu)
    if f.menu { menuPanel(count: f.count, thumbs: thumbs) }
    if let k = f.keycap {
        let r = CGRect(x: W / 2 - 70, y: 180, width: 140, height: 84)
        fill(r, color(0x000000, 0.75), radius: 18)
        text(k, CGPoint(x: W / 2, y: r.minY + 16), size: 42, weight: .semibold, .white, center: true)
    }
    if !f.caption.isEmpty {
        let r = CGRect(x: 0, y: H - 52, width: W, height: 52)
        fill(r, color(0x111318, 0.88))
        text(f.caption, CGPoint(x: W / 2, y: r.minY + 14), size: 19, weight: .semibold, .white, center: true)
    }
    NSGraphicsContext.current = nil
    return ctx.makeImage()!
}

// Thumbnails are crops of the plain screens.
let scenes: [Scene] = [.doc(scroll: 0), .doc(scroll: docScrolled), .terminal]
let thumbs = zip(scenes, regions).map { render(Frame(scene: $0.0), thumbs: []).cropping(to: $0.1)! }

var frames: [Frame] = []
func capture(_ i: Int, _ scene: Scene, _ caption: String, hold: Double) {
    let r = regions[i]
    for step in 1...4 {
        let k = CGFloat(step) / 4
        frames.append(Frame(scene: scene, count: i, selection: CGRect(x: r.minX, y: r.minY, width: r.width * k, height: r.height * k),
                            caption: caption, delay: 0.09))
    }
    frames.append(Frame(scene: scene, count: i, selection: r, caption: caption, delay: 0.25))
    frames.append(Frame(scene: scene, count: i + 1, selection: r, flash: true, caption: caption, delay: 0.12))
    frames.append(Frame(scene: scene, count: i + 1, caption: caption, delay: hold))
}

let top = Scene.doc(scroll: 0)
frames.append(Frame(scene: top, caption: "⌃⇧4 captures an area — keep going, anywhere", delay: 1.5))
capture(0, top, "1 · a chart at the top of the page", hold: 0.8)
for k in 1...7 {
    let t = CGFloat(k) / 7, eased = t * t * (3 - 2 * t)
    frames.append(Frame(scene: .doc(scroll: docScrolled * eased), count: 1, caption: "Scroll down…", delay: 0.08))
}
frames.append(Frame(scene: .doc(scroll: docScrolled), count: 1, caption: "Scroll down…", delay: 0.4))
capture(1, .doc(scroll: docScrolled), "2 · a table further down", hold: 0.8)
frames.append(Frame(scene: .doc(scroll: docScrolled), count: 2, keycap: "⌘⇥", caption: "Switch to another app…", delay: 0.7))
frames.append(Frame(scene: .terminal, count: 2, caption: "Switch to another app…", delay: 0.7))
capture(2, .terminal, "3 · an error in Terminal", hold: 1.0)
frames.append(Frame(scene: .terminal, count: 3, menu: true, caption: "All three wait in the menu — ✕ drops one", delay: 2.4))
frames.append(Frame(scene: .chat, count: 3, caption: "Go to ChatGPT, Claude or Claude Code", delay: 1.3))
frames.append(Frame(scene: .chat, count: 3, keycap: "⌘V", caption: "Paste once", delay: 0.7))
frames.append(Frame(scene: .chat, count: 3, attachments: 3, caption: "All three attached, each as its own image", delay: 3.2))

let url = URL(fileURLWithPath: out)
try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, frames.count, nil)!
CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
for f in frames {
    CGImageDestinationAddImage(dest, render(f, thumbs: thumbs),
        [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: f.delay,
                                         kCGImagePropertyGIFUnclampedDelayTime: f.delay]] as CFDictionary)
}
guard CGImageDestinationFinalize(dest) else { fatalError("could not write \(out)") }
print("wrote \(out): \(frames.count) frames, \(String(format: "%.1f", frames.map(\.delay).reduce(0, +)))s")
