// Draws the app icon (the tiled-D mark, white on a green rounded square) and writes Resources/AppIcon.icns.
// The mark's geometry is brand/symbol.svg (and brand/symbol-small.svg for 16 and 32 px), on a 256 grid.
// Run from the repo root: swift scripts/make-icon.swift
import AppKit

/// A rectangle on the 256 grid (y down, as in the SVG) with its own radius per corner: top-left, top-right,
/// bottom-right, bottom-left. Tangent arcs make it independent of the flip.
func tile(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: [CGFloat]) -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: x + r[0], y: y))
    p.addArc(tangent1End: CGPoint(x: x + w, y: y), tangent2End: CGPoint(x: x + w, y: y + h), radius: r[1])
    p.addArc(tangent1End: CGPoint(x: x + w, y: y + h), tangent2End: CGPoint(x: x, y: y + h), radius: r[2])
    p.addArc(tangent1End: CGPoint(x: x, y: y + h), tangent2End: CGPoint(x: x, y: y), radius: r[3])
    p.addArc(tangent1End: CGPoint(x: x, y: y), tangent2End: CGPoint(x: x + w, y: y), radius: r[0])
    p.closeSubpath()
    return p
}

/// The mark: a portrait screen as the stem, two screens as the bowl. `small` widens the gaps for 16-32 px.
func mark(small: Bool) -> [CGPath] {
    small ? [tile(36, 24, 56, 208, [14, 14, 14, 14]),
             tile(112, 24, 108, 94, [14, 80, 14, 14]),
             tile(112, 138, 108, 94, [14, 14, 80, 14])]
          : [tile(36, 24, 60, 208, [12, 12, 12, 12]),
             tile(108, 24, 112, 98, [12, 86, 12, 12]),
             tile(108, 134, 112, 98, [12, 12, 86, 12])]
}

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let k = CGFloat(px) / 1024
    // macOS icon grid: an 824 pt rounded square centred on the 1024 canvas
    let tileRect = NSRect(x: 100 * k, y: 100 * k, width: 824 * k, height: 824 * k)
    let shape = NSBezierPath(roundedRect: tileRect, xRadius: 185 * k, yRadius: 185 * k)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
    shadow.shadowOffset = NSSize(width: 0, height: -10 * k); shadow.shadowBlurRadius = 24 * k; shadow.set()
    NSColor(red: 0.12, green: 0.42, blue: 0.23, alpha: 1).setFill(); shape.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: NSColor(red: 0.20, green: 0.56, blue: 0.33, alpha: 1),
               ending: NSColor(red: 0.10, green: 0.36, blue: 0.20, alpha: 1))!.draw(in: shape, angle: -90)
    // the mark, 480 pt tall, centred on the tile; the 256 grid is flipped into AppKit's y-up space
    let s = 480 * k / 208
    ctx.saveGState()
    ctx.translateBy(x: 512 * k - 128 * s, y: 512 * k + 128 * s)
    ctx.scaleBy(x: s, y: -s)
    ctx.setFillColor(NSColor.white.cgColor)
    for p in mark(small: px <= 64) { ctx.addPath(p) }
    ctx.fillPath()
    ctx.restoreGState()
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
