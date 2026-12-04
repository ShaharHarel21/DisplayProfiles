import Foundation
import CoreGraphics

struct DisplayConfig: Codable, Identifiable, Equatable {
    var key: String          // vendor-model-serial[-n]
    var name: String
    var x: Int
    var y: Int
    var width: Int           // mode size in points
    var height: Int
    var refresh: Double
    var isMain: Bool
    var mirrorOf: String?    // key of the display this one mirrors
    var pixelWidth: Int? = nil   // backing pixels: tells a HiDPI mode from a low-res one of the same size
    var pixelHeight: Int? = nil
    var rotation: Int? = nil     // degrees (0, 90, 180, 270); nil in profiles saved before rotation existed: left as it is
    var mmWidth: Double? = nil   // real size in millimetres as it sits, from macOS; nil before 2.0 or when macOS doesn't know
    var mmHeight: Double? = nil
    var deskX: Double? = nil     // top-left on the real-size desk drawing, in millimetres; nil until the editor places it
    var deskY: Double? = nil
    var id: String { key }
    /// width and height are the screen as it sits on the desk (after rotation); a sideways display has the mode's size swapped.
    var degrees: Int { rotation ?? 0 }
    var isSideways: Bool { degrees == 90 || degrees == 270 }
}

struct Profile: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var displays: [DisplayConfig]
    var shortcut: KeyCombo? = nil   // system-wide key combo that applies this profile; absent in profiles saved before shortcuts existed
    var matchKeys: [String] { displays.map(\.key).sorted() }
    /// False for values only a hand-edited file holds, which would crash apply: a display listed twice,
    /// or numbers far beyond any real desk (they overflow the Int32 coordinates macOS takes).
    var isValid: Bool {
        let sane = -1_000_000...1_000_000
        return Set(displays.map(\.key)).count == displays.count &&
            displays.allSatisfy { d in [d.x, d.y, d.width, d.height].allSatisfy { sane.contains($0) } && (0...10_000).contains(d.refresh) }
    }
}

struct DisplayMode: Hashable, Identifiable {
    var width: Int, height: Int, refresh: Double
    var id: String { "\(width)x\(height)@\(Int(refresh))" }
    var label: String { "\(width)×\(height) @ \(Int(refresh))Hz" }
}
