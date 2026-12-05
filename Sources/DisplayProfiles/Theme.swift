import SwiftUI
import AppKit

/// The app's look in one place: brand colour, corner radii and spacing, so every screen matches.
enum Theme {
    /// Brand blue. Light: #1D5FB8, 6.2:1 with white text. Dark: #2F74D0, 4.6:1 with white text and 3.6:1
    /// against a dark window, so it works as a fill or stroke. Never use it for small text in dark mode:
    /// text stays primary or secondary.
    static let accent = Color(nsColor: NSColor(name: "DisplayProfilesAccent") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0x2F / 255, green: 0x74 / 255, blue: 0xD0 / 255, alpha: 1)
            : NSColor(srgbRed: 0x1D / 255, green: 0x5F / 255, blue: 0xB8 / 255, alpha: 1)
    })

    /// Fill of prominent buttons: gray, not the accent. Light: #48484D, 9.1:1 with white text. Dark: #636366, 6.0:1.
    static let button = Color(nsColor: NSColor(name: "DisplayProfilesButton") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0x63 / 255, green: 0x63 / 255, blue: 0x66 / 255, alpha: 1)
            : NSColor(srgbRed: 0x48 / 255, green: 0x48 / 255, blue: 0x4D / 255, alpha: 1)
    })

    static let corner: CGFloat = 10        // panels, the layout stage
    static let tileCorner: CGFloat = 6     // a display in the editor
    static let spacing: CGFloat = 12       // between blocks
    static let tightSpacing: CGFloat = 6   // inside a row
}
