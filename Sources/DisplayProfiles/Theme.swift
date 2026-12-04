import SwiftUI
import AppKit

/// The app's look in one place: brand colour, corner radii and spacing, so every screen matches.
enum Theme {
    /// Brand green (brand/GUIDELINES.md). Light: #1F6B3A, 6.5:1 with white text. Dark: #2A7F48, 5.0:1 with
    /// white text and 3.4:1 against a dark window, so it works as a fill or stroke. Never use it for small
    /// text in dark mode (below 4.5:1 there): text stays primary or secondary.
    static let accent = Color(nsColor: NSColor(name: "DisplayProfilesAccent") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0x2A / 255, green: 0x7F / 255, blue: 0x48 / 255, alpha: 1)
            : NSColor(srgbRed: 0x1F / 255, green: 0x6B / 255, blue: 0x3A / 255, alpha: 1)
    })

    static let corner: CGFloat = 10        // panels, the layout stage
    static let tileCorner: CGFloat = 6     // a display in the editor
    static let spacing: CGFloat = 12       // between blocks
    static let tightSpacing: CGFloat = 6   // inside a row
}
