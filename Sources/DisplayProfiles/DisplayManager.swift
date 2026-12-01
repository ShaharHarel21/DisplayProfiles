import Foundation
import CoreGraphics
import AppKit
import IOKit

enum DisplayManager {
    /// The displays in use. With the MacBook lid closed the built-in display is left out: some Macs keep it
    /// online though it shows nothing, and profiles saved with the lid open must not match then.
    static func onlineIDs() -> [CGDirectDisplayID] {
        var n: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &n)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(n))
        CGGetOnlineDisplayList(n, &ids, &n)
        let online = Array(ids.prefix(Int(n)))
        guard isLidClosed() else { return online }
        return online.filter { CGDisplayIsBuiltin($0) == 0 }
    }

    /// True when a MacBook's lid is closed (clamshell mode). False on Macs without a lid.
    static func isLidClosed() -> Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return false }
        defer { IOObjectRelease(root) }
        let v = IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue()
        return (v as? Bool) ?? false
    }

    static func name(for id: CGDirectDisplayID) -> String {
        if let s = NSScreen.screens.first(where: {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id }) {
            return s.localizedName
        }
        return CGDisplayIsBuiltin(id) != 0 ? "Built-in Display" : "Display \(id)"
    }

    /// Stable keys per display. Identical monitors are disambiguated by display UUID
    /// (fallback: numeric suffix if the UUID is unavailable).
    static func keys() -> [(CGDirectDisplayID, String)] {
        let ids = onlineIDs().sorted()
        let base: [(CGDirectDisplayID, String)] = ids.map { id in
            (id, CGDisplayIsBuiltin(id) != 0 ? "builtin" :
                "\(CGDisplayVendorNumber(id))-\(CGDisplayModelNumber(id))-\(CGDisplaySerialNumber(id))")
        }
        var counts: [String: Int] = [:]
        for (_, k) in base { counts[k, default: 0] += 1 }
        var seen: [String: Int] = [:]
        return base.map { (id, k0) in
            var k = k0
            if counts[k0, default: 0] > 1 {
                if let u = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
                   let str = CFUUIDCreateString(nil, u) as String? {
                    k += "-" + str
                } else {
                    let c = seen[k0, default: 0]; seen[k0] = c + 1
                    if c > 0 { k += "-\(c)" }
                }
            }
            return (id, k)
        }
    }

    static func currentKeys() -> [String] { keys().map(\.1).sorted() }

    static func allModes(for id: CGDirectDisplayID) -> [CGDisplayMode] {
        let opts = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
        return (CGDisplayCopyAllDisplayModes(id, opts) as? [CGDisplayMode]) ?? []
    }

    /// The mode for a saved display: same size in points and refresh rate; the saved pixel size when
    /// the profile has one, else the sharpest (HiDPI) of the matches.
    static func pickMode(_ modes: [CGDisplayMode], for d: DisplayConfig) -> CGDisplayMode? {
        let (mw, mh) = d.isSideways ? (d.height, d.width) : (d.width, d.height)   // modes are listed unrotated
        let fit = modes.filter { $0.width == mw && $0.height == mh &&
                                 abs($0.refreshRate - d.refresh) < 1 && $0.isUsableForDesktopGUI() }
        if let pw = d.pixelWidth, let m = fit.first(where: { $0.pixelWidth == pw && $0.pixelHeight == d.pixelHeight }) { return m }
        return fit.max { $0.pixelWidth < $1.pixelWidth }
    }

    static func modes(for id: CGDirectDisplayID) -> [DisplayMode] {
        let all = allModes(for: id)
        let set = Set(all.filter { $0.isUsableForDesktopGUI() }
            .map { DisplayMode(width: $0.width, height: $0.height, refresh: $0.refreshRate) })
        return set.sorted { ($0.width, $0.refresh) > ($1.width, $1.refresh) }
    }

    static func captureCurrent() -> [DisplayConfig] {
        let pairs = keys()
        let mainID = CGMainDisplayID()
        var keyByID: [CGDirectDisplayID: String] = [:]
        for (i, k) in pairs { keyByID[i] = k }
        return pairs.map { (id, key) in
            let b = CGDisplayBounds(id)
            let mode = CGDisplayCopyDisplayMode(id)
            let mirror = CGDisplayMirrorsDisplay(id)
            return DisplayConfig(key: key, name: name(for: id), x: Int(b.origin.x), y: Int(b.origin.y),
                                 width: Int(b.width), height: Int(b.height),
                                 refresh: mode?.refreshRate ?? 60, isMain: id == mainID,
                                 mirrorOf: mirror == kCGNullDirectDisplay ? nil : keyByID[mirror],
                                 pixelWidth: mode?.pixelWidth, pixelHeight: mode?.pixelHeight,
                                 rotation: Int(CGDisplayRotation(id)))
        }
    }

    /// Moves displays to the given origins only (no mode change, so no flicker), for this login session.
    /// The alignment guide calls it on every arrow key.
    @discardableResult
    static func applyOrigins(_ displays: [DisplayConfig]) -> Bool {
        guard let main = displays.first(where: \.isMain) ?? displays.first else { return false }
        var idByKey: [String: CGDirectDisplayID] = [:]
        for (id, k) in keys() { idByKey[k] = id }
        var cfg: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&cfg) == .success, let c = cfg else { return false }
        for d in displays where d.mirrorOf == nil {
            guard let id = idByKey[d.key] else { continue }
            CGConfigureDisplayOrigin(c, id, Int32(d.x - main.x), Int32(d.y - main.y))
        }
        return CGCompleteDisplayConfiguration(c, .forSession) == .success
    }

    /// Turns a display to 0, 90, 180 or 270 degrees through the framebuffer transform. True when the display
    /// already has that rotation or the request was accepted. Fails where macOS refuses it (some Apple silicon
    /// setups): then the display stays as it was.
    @discardableResult
    static func setRotation(_ id: CGDirectDisplayID, degrees: Int) -> Bool {
        if Int(CGDisplayRotation(id)) == degrees { return true }
        let code: UInt32
        switch degrees {
        case 0: code = 0x0
        case 90: code = 0x10
        case 180: code = 0x20
        case 270: code = 0x30
        default: return false
        }
        let service = CGDisplayIOServicePort(id)
        guard service != 0 else { return false }
        let kIOFBSetTransform: UInt32 = 0x0000_0400
        guard IOServiceRequestProbe(service, kIOFBSetTransform | (code << 16)) == KERN_SUCCESS else { return false }
        // the new orientation takes a moment to show up
        for _ in 0..<20 {
            if Int(CGDisplayRotation(id)) == degrees { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return false
    }

    @discardableResult
    static func apply(_ profile: Profile) -> Bool {
        guard let first = profile.displays.first else { return false }
        // rotate first: the modes and positions below are those of the rotated screens
        var rotated = true
        for (id, k) in keys() {
            if let d = profile.displays.first(where: { $0.key == k }), !setRotation(id, degrees: d.degrees) { rotated = false }
        }
        var idByKey: [String: CGDirectDisplayID] = [:]
        for (id, k) in keys() { idByKey[k] = id }
        var cfg: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&cfg) == .success, let c = cfg else { return false }
        let main = profile.displays.first(where: \.isMain) ?? first
        for d in profile.displays {
            guard let id = idByKey[d.key] else { continue }
            if let m = pickMode(allModes(for: id), for: d) {
                CGConfigureDisplayWithDisplayMode(c, id, m, nil)
            }
            // Main display must sit at (0,0): translate everything relative to it.
            CGConfigureDisplayOrigin(c, id, Int32(d.x - main.x), Int32(d.y - main.y))
            if let mk = d.mirrorOf, let mid = idByKey[mk] {
                CGConfigureDisplayMirrorOfDisplay(c, id, mid)
            } else {
                CGConfigureDisplayMirrorOfDisplay(c, id, kCGNullDirectDisplay)
            }
        }
        let err = CGCompleteDisplayConfiguration(c, .permanently)
        if err != .success { return false }  // config ref is invalid after Complete; do not cancel
        return rotated
    }
}
