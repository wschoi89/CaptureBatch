#!/usr/bin/env swift
// Draws the app icon and writes Resources/AppIcon.icns.
// Usage (from the repo root): swift scripts/make-icon.swift
// Design: three stacked "screenshot" cards on a blue squircle, the front one with a viewfinder.

import AppKit

let size: CGFloat = 1024
let out = URL(fileURLWithPath: "Resources/AppIcon.icns")
let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("CaptureBatch.iconset", isDirectory: true)

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    let s = CGFloat(px) / size
    ctx.cgContext.scaleBy(x: s, y: s)

    // Background squircle (macOS icon grid: 824pt body inside 1024 canvas).
    let body = NSRect(x: 100, y: 100, width: 824, height: 824)
    let bg = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(calibratedRed: 0.30, green: 0.52, blue: 1.00, alpha: 1),
               ending: NSColor(calibratedRed: 0.20, green: 0.27, blue: 0.85, alpha: 1))!.draw(in: bg, angle: -90)

    // Three stacked cards.
    let card = NSSize(width: 470, height: 360)
    let offsets: [(CGFloat, CGFloat, CGFloat)] = [(-70, 80, 0.45), (-35, 40, 0.7), (0, 0, 1.0)]
    for (dx, dy, alpha) in offsets {
        let r = NSRect(x: 512 - card.width / 2 + dx + 35, y: 450 - card.height / 2 + dy - 40,
                       width: card.width, height: card.height)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
        shadow.shadowBlurRadius = 24
        shadow.shadowOffset = NSSize(width: 0, height: -8)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSColor.white.withAlphaComponent(alpha).setFill()
        NSBezierPath(roundedRect: r, xRadius: 36, yRadius: 36).fill()
        NSGraphicsContext.restoreGraphicsState()
        if alpha == 1.0 {
            // Viewfinder corners on the front card.
            let inset = r.insetBy(dx: 70, dy: 60)
            let path = NSBezierPath()
            path.lineWidth = 26
            path.lineCapStyle = .round
            let l: CGFloat = 70
            for (x, y, sx, sy) in [(inset.minX, inset.minY, 1.0, 1.0), (inset.maxX, inset.minY, -1.0, 1.0),
                                   (inset.minX, inset.maxY, 1.0, -1.0), (inset.maxX, inset.maxY, -1.0, -1.0)] {
                path.move(to: NSPoint(x: x, y: y + sy * l)); path.line(to: NSPoint(x: x, y: y))
                path.line(to: NSPoint(x: x + sx * l, y: y))
            }
            NSColor(calibratedRed: 0.20, green: 0.33, blue: 0.90, alpha: 1).setStroke()
            path.stroke()
        }
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

try? FileManager.default.removeItem(at: tmp)
try! FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! render(base).write(to: tmp.appendingPathComponent("icon_\(base)x\(base).png"))
    try! render(base * 2).write(to: tmp.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", tmp.path, "-o", out.path]
try! p.run(); p.waitUntilExit()
try! render(512).write(to: URL(fileURLWithPath: "Resources/AppIcon-512.png"))
print(p.terminationStatus == 0 ? "wrote \(out.path)" : "iconutil failed")
