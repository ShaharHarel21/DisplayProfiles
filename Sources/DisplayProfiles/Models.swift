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
    var id: String { key }
}

struct Profile: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var displays: [DisplayConfig]
    var hotkey: String? = nil
    var matchKeys: [String] { displays.map(\.key).sorted() }
}

struct DisplayMode: Hashable, Identifiable {
    var width: Int, height: Int, refresh: Double
    var id: String { "\(width)x\(height)@\(Int(refresh))" }
    var label: String { "\(width)×\(height) @ \(Int(refresh))Hz" }
}
