// Draws the app icon (the website's three-bar mark on a green rounded square) and writes Resources/AppIcon.icns.
// Run from the repo root: swift scripts/make-icon.swift
import AppKit

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let k = CGFloat(px) / 1024
    // macOS icon grid: an 824 pt rounded square centred on the 1024 canvas
    let tile = NSRect(x: 100 * k, y: 100 * k, width: 824 * k, height: 824 * k)
    let shape = NSBezierPath(roundedRect: tile, xRadius: 185 * k, yRadius: 185 * k)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
    shadow.shadowOffset = NSSize(width: 0, height: -10 * k); shadow.shadowBlurRadius = 24 * k; shadow.set()
    NSColor(red: 0.12, green: 0.42, blue: 0.23, alpha: 1).setFill(); shape.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: NSColor(red: 0.20, green: 0.56, blue: 0.33, alpha: 1),
               ending: NSColor(red: 0.10, green: 0.36, blue: 0.20, alpha: 1))!.draw(in: shape, angle: -90)
    // the mark on its 24-unit grid (as in favicon.svg), 520 pt wide, centred; y flipped for AppKit
    let s = 520 * k / 24, o = 512 * k - 12 * s
    NSColor.white.setFill()
    for (x, y, w) in [(2.0, 2.5, 20.0), (2.0, 9.25, 14.0), (2.0, 16.0, 8.0)] {
        let r = NSRect(x: o + x * s, y: o + (24 - y - 5.5) * s, width: w * s, height: 5.5 * s)
        NSBezierPath(roundedRect: r, xRadius: 2.75 * s, yRadius: 2.75 * s).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let set = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: set)
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for pt in [16, 32, 128, 256, 512] {
    try! draw(pt).write(to: set.appendingPathComponent("icon_\(pt)x\(pt).png"))
    try! draw(pt * 2).write(to: set.appendingPathComponent("icon_\(pt)x\(pt)@2x.png"))
}
let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", "Resources/AppIcon.icns"]
try! p.run(); p.waitUntilExit()
print(p.terminationStatus == 0 ? "wrote Resources/AppIcon.icns" : "iconutil failed")
