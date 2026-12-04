import SwiftUI
import AppKit

/// A profile drawn as its own layout: each display a small screen to scale, the way they sit on the desk.
/// The menu shows it as a template image beside the profile's name; the profiles window as a thumbnail.
enum LayoutGlyph {
    struct Tile: Equatable {
        var rect: CGRect
        var isMain: Bool
    }

    /// The displays scaled to fit `size` and centred, y down. A mirrored display sits on its source, so it
    /// is left out. Each screen is inset by half of `gap`, so screens that touch show a gap like the logo's.
    static func tiles(_ displays: [DisplayConfig], in size: CGSize, gap: CGFloat = 1) -> [Tile] {
        let shown = displays.filter { $0.mirrorOf == nil }
        guard let minX = shown.map(\.x).min(), let minY = shown.map(\.y).min(),
              let maxX = shown.map({ $0.x + $0.width }).max(), let maxY = shown.map({ $0.y + $0.height }).max(),
              maxX > minX, maxY > minY, size.width > 0, size.height > 0 else { return [] }
        let w = CGFloat(maxX - minX), h = CGFloat(maxY - minY)
        let scale = min(size.width / w, size.height / h)
        let ox = (size.width - w * scale) / 2, oy = (size.height - h * scale) / 2
        return shown.map { d in
            let r = CGRect(x: ox + CGFloat(d.x - minX) * scale, y: oy + CGFloat(d.y - minY) * scale,
                           width: CGFloat(d.width) * scale, height: CGFloat(d.height) * scale)
            return Tile(rect: r.insetBy(dx: min(gap / 2, r.width / 4), dy: min(gap / 2, r.height / 4)), isMain: d.isMain)
        }
    }

    /// A 24 × 16 pt template image for a menu row: solid screens for the profile in place, outlined for the rest.
    /// One fixed size, so the names beside it line up.
    static func menuImage(_ displays: [DisplayConfig], filled: Bool) -> NSImage {
        let size = NSSize(width: 24, height: 16)
        let img = NSImage(size: size, flipped: true) { _ in
            for t in tiles(displays, in: CGSize(width: size.width - 2, height: size.height - 2), gap: 1.5) {
                let r = t.rect.offsetBy(dx: 1, dy: 1)
                NSColor.black.set()
                if filled {
                    NSBezierPath(roundedRect: r, xRadius: 1.5, yRadius: 1.5).fill()
                } else {
                    let p = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 1.5, yRadius: 1.5)
                    p.lineWidth = 1; p.stroke()
                }
            }
            return true
        }
        img.isTemplate = true
        return img
    }
}

/// The profile's layout as a thumbnail. `active`: drawn in the brand green (the selected sidebar row).
/// The main display carries a thin menu bar along its top edge, as in System Settings.
struct LayoutThumbnail: View {
    var displays: [DisplayConfig]
    var active = false

    var body: some View {
        Canvas { ctx, size in
            for t in LayoutGlyph.tiles(displays, in: size, gap: 2) {
                let shape = Path(roundedRect: t.rect, cornerRadius: min(2.5, t.rect.height / 4))
                ctx.fill(shape, with: .color(active ? Theme.accent.opacity(0.22) : Color.primary.opacity(0.08)))
                ctx.stroke(shape, with: .color(active ? Theme.accent : Color.primary.opacity(0.45)), lineWidth: 1)
                if t.isMain {
                    var bar = ctx
                    bar.clip(to: shape)
                    let strip = CGRect(x: t.rect.minX, y: t.rect.minY, width: t.rect.width, height: max(1.5, t.rect.height * 0.14))
                    bar.fill(Path(strip), with: .color(active ? Theme.accent : Color.primary.opacity(0.45)))
                }
            }
        }
        .accessibilityHidden(true)   // the name beside it says which profile it is
    }
}
