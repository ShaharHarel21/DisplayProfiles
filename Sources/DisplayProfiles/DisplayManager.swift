import Foundation
import CoreGraphics
import AppKit
import IOKit
import IOKit.graphics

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

    /// The unrotated point size used to pick a display mode for `d`. Modes are listed unrotated, so a
    /// 90°/270° saved layout (portrait, as it sits on the desk) is swapped back to landscape. The same
    /// swap applies when this Mac does not turn screens: otherwise apply would ask for a portrait mode
    /// the landscape screen cannot do. 0° and 180° are unchanged. The stored profile is not modified.
    static func modeSize(of d: DisplayConfig) -> (width: Int, height: Int) {
        d.isSideways ? (d.height, d.width) : (d.width, d.height)
    }

    /// The point size to compare against a live display. When this Mac does not turn screens, the screen keeps
    /// the orientation it has now (`liveSideways`): a profile that has it the other way (a portrait profile from
    /// 1.7.0 on a landscape screen, say) has its size swapped to match, and one that has it the same way, such as
    /// a monitor the user stood on its side in System Settings, is used as-is. When rotation is applied, the
    /// stored size is used as-is (the live screen will have been turned). The stored profile is not modified.
    static func layoutSize(of d: DisplayConfig, liveSideways: Bool = false, canRotate: Bool = canRotateDisplays) -> (width: Int, height: Int) {
        (!canRotate && d.isSideways != liveSideways) ? (d.height, d.width) : (d.width, d.height)
    }

    /// True when the live display's point size matches `saved`, using `layoutSize` (and accepting
    /// pixel sizes stored either unrotated or swapped with a 90°/270° portrait bounds when rotation
    /// is off).
    static func sizeMatches(_ saved: DisplayConfig, live: DisplayConfig, canRotate: Bool = canRotateDisplays) -> Bool {
        let s = layoutSize(of: saved, liveSideways: live.isSideways, canRotate: canRotate)
        guard live.width == s.width && live.height == s.height else { return false }
        guard let pw = saved.pixelWidth else { return true }
        if live.pixelWidth == pw { return true }
        return !canRotate && saved.isSideways != live.isSideways && live.pixelWidth == saved.pixelHeight
    }

    /// The mode for a saved display: same size in points and refresh rate; the saved pixel size when
    /// the profile has one, else the sharpest (HiDPI) of the matches.
    /// `liveSideways`: the screen stands at 90° or 270° now.
    static func pickMode(_ modes: [CGDisplayMode], for d: DisplayConfig, liveSideways: Bool = false,
                         canRotate: Bool = canRotateDisplays) -> CGDisplayMode? {
        // when this Mac turns screens (Intel): the unrotated size, with the other orientation as the fallback
        // for a profile saved before rotation was recorded while the display was sideways. When it doesn't,
        // the screen keeps its orientation and macOS lists its modes as it stands (a portrait monitor lists
        // 1440 × 2560), so look for the size as it stands now and never the other way round
        let (mw, mh) = canRotate ? modeSize(of: d) : layoutSize(of: d, liveSideways: liveSideways, canRotate: false)
        let usable = modes.filter { abs($0.refreshRate - d.refresh) < 1 && $0.isUsableForDesktopGUI() }
        var fit = usable.filter { $0.width == mw && $0.height == mh }
        if fit.isEmpty, canRotate { fit = usable.filter { $0.width == mh && $0.height == mw } }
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
            let mm = CGDisplayScreenSize(id)   // 0 × 0 when the display doesn't report it
            return DisplayConfig(key: key, name: name(for: id), x: Int(b.origin.x), y: Int(b.origin.y),
                                 width: Int(b.width), height: Int(b.height),
                                 refresh: mode?.refreshRate ?? 60, isMain: id == mainID,
                                 mirrorOf: mirror == kCGNullDirectDisplay ? nil : keyByID[mirror],
                                 pixelWidth: mode?.pixelWidth, pixelHeight: mode?.pixelHeight,
                                 rotation: rotation(of: id),
                                 mmWidth: mm.width > 0 ? Double(mm.width) : nil, mmHeight: mm.height > 0 ? Double(mm.height) : nil)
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

    /// The display's rotation, clockwise, as 0, 90, 180 or 270.
    static func rotation(of id: CGDirectDisplayID) -> Int {
        (Int(CGDisplayRotation(id).rounded()) % 360 + 360) % 360
    }

    /// Turns a display to 0, 90, 180 or 270 degrees. macOS has no public call for this, so it tries the
    /// private MonitorPanel framework that System Settings uses (works on Apple silicon and Intel), then the
    /// older framebuffer transform (Intel only). True when the display already has that rotation or turns to
    /// it within half a second. The wait blocks the main thread, once per display that refuses, so it is kept short.
    @discardableResult
    static func setRotation(_ id: CGDirectDisplayID, degrees: Int) -> Bool {
        guard canRotateDisplays else { return false }
        if rotation(of: id) == degrees { return true }
        guard [0, 90, 180, 270].contains(degrees) else { return false }
        guard rotateWithMonitorPanel(id, degrees: degrees) || rotateWithFramebuffer(id, degrees: degrees) else { return false }
        for _ in 0..<10 {   // the new orientation takes a moment to show up
            if rotation(of: id) == degrees { return true }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return rotation(of: id) == degrees
    }

    private static let monitorPanelLoaded =
        dlopen("/System/Library/PrivateFrameworks/MonitorPanel.framework/MonitorPanel", RTLD_LAZY) != nil

    /// `[[[MPDisplayMgr alloc] init] displayWithID:id]`, then `setOrientation:` when `canChangeOrientation`.
    private static func rotateWithMonitorPanel(_ id: CGDirectDisplayID, degrees: Int) -> Bool {
        guard monitorPanelLoaded, let mgrClass = NSClassFromString("MPDisplayMgr") as? NSObject.Type else { return false }
        let mgr = mgrClass.init()
        defer { withExtendedLifetime(mgr) {} }   // the display object may only be valid while its manager lives
        let byID = NSSelectorFromString("displayWithID:")
        guard mgr.responds(to: byID), let byIDImp = mgr.method(for: byID) else { return false }
        typealias DisplayWithID = @convention(c) (AnyObject, Selector, Int32) -> Unmanaged<AnyObject>?
        guard let display = unsafeBitCast(byIDImp, to: DisplayWithID.self)(mgr, byID, Int32(bitPattern: id))?
                .takeUnretainedValue() as? NSObject else { return false }

        let can = NSSelectorFromString("canChangeOrientation")
        if display.responds(to: can), let canImp = display.method(for: can) {
            typealias CanChange = @convention(c) (AnyObject, Selector) -> ObjCBool
            guard unsafeBitCast(canImp, to: CanChange.self)(display, can).boolValue else { return false }
        }
        let set = NSSelectorFromString("setOrientation:")
        guard display.responds(to: set), let setImp = display.method(for: set) else { return false }
        typealias SetOrientation = @convention(c) (AnyObject, Selector, Int32) -> Void
        unsafeBitCast(setImp, to: SetOrientation.self)(display, set, Int32(degrees))
        return true
    }

    /// The framebuffer transform request (`kIOFBSetTransform`). Intel Macs only: on Apple silicon there is
    /// no framebuffer service for the display and this returns false.
    private static func rotateWithFramebuffer(_ id: CGDirectDisplayID, degrees: Int) -> Bool {
        // IOGraphicsTypes.h: SwapAxes 0x10, InvertX 0x20, InvertY 0x40
        let code: UInt32
        switch degrees {
        case 90: code = 0x10 | 0x20    // kIOScaleRotate90
        case 180: code = 0x20 | 0x40   // kIOScaleRotate180
        case 270: code = 0x10 | 0x40   // kIOScaleRotate270
        default: code = 0              // kIOScaleRotate0
        }
        let service = framebuffer(of: id)
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        let kIOFBSetTransform: UInt32 = 0x0000_0400
        return IOServiceRequestProbe(service, kIOFBSetTransform | (code << 16)) == KERN_SUCCESS
    }

    /// The display's IOFramebuffer service (what `CGDisplayIOServicePort` used to return, before macOS made it
    /// unavailable): the parent of the `IODisplayConnect` whose vendor, model and serial match. 0 when there is
    /// none, as on Apple silicon, or when two connected displays match alike (same model, no serial), so a
    /// rotation never lands on the wrong screen. The caller releases it.
    private static func framebuffer(of id: CGDirectDisplayID) -> io_service_t {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IODisplayConnect"), &iterator) == KERN_SUCCESS
        else { return 0 }
        defer { IOObjectRelease(iterator) }
        let kIODisplayOnlyPreferredName: IOOptionBits = 0x0000_0200
        var found: io_registry_entry_t = 0
        while case let connect = IOIteratorNext(iterator), connect != 0 {
            defer { IOObjectRelease(connect) }
            guard let info = IODisplayCreateInfoDictionary(connect, kIODisplayOnlyPreferredName)?
                    .takeRetainedValue() as? [String: Any] else { continue }
            func number(_ key: String) -> UInt32 { (info[key] as? NSNumber)?.uint32Value ?? 0 }
            guard number("DisplayVendorID") == CGDisplayVendorNumber(id),
                  number("DisplayProductID") == CGDisplayModelNumber(id) else { continue }
            let serial = number("DisplaySerialNumber"), cgSerial = CGDisplaySerialNumber(id)
            if serial != 0, cgSerial != 0, serial != cgSerial { continue }
            var parent: io_registry_entry_t = 0
            // a match without a framebuffer, or a second match: can't tell which one is this display's
            guard IORegistryEntryGetParentEntry(connect, kIOServicePlane, &parent) == KERN_SUCCESS else {
                if found != 0 { IOObjectRelease(found) }
                return 0
            }
            if found != 0 {
                IOObjectRelease(parent); IOObjectRelease(found)
                return 0
            }
            found = parent
        }
        return found
    }

    /// False on Apple silicon, including when running under Rosetta. Saved rotation stays in the profile
    /// and is not applied; the editor hides the Rotation control.
    static var canRotateDisplays: Bool {
        #if arch(arm64)
        return false
        #else
        var translated = Int32(0)
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("sysctl.proc_translated", &translated, &size, nil, 0) == 0, translated == 1 {
            return false
        }
        return true
        #endif
    }

    /// Rotations `apply` will try on this Mac. Empty when this Mac does not turn screens, so a saved
    /// rotation is left as it is and `setRotation` is never called. A display with no stored rotation
    /// (profiles from before rotation existed) is also left alone.
    static func rotationsToApply(in profile: Profile, canRotate: Bool = canRotateDisplays) -> [(key: String, degrees: Int)] {
        guard canRotate else { return [] }
        return profile.displays.compactMap { d in d.rotation.map { (d.key, $0) } }
    }

    /// Whether a saved rotation is considered in place. On a Mac that does not turn screens, any saved
    /// value is treated as a match so auto-apply and the guide lines still work; the value itself is kept.
    static func rotationIsCompatible(saved: Int?, live: Int, canRotate: Bool = canRotateDisplays) -> Bool {
        guard canRotate else { return true }
        return saved == nil || saved == live
    }

    /// What `apply` got done: the layout (modes, positions, mirroring) and the rotations are separate, as
    /// macOS can refuse a rotation while it takes the rest. When this Mac does not turn screens (Apple
    /// silicon), `rotated` is true: nothing was attempted, so there is no "couldn't be rotated" notice.
    struct ApplyResult { var configured: Bool; var rotated: Bool }

    @discardableResult
    static func apply(_ profile: Profile) -> ApplyResult {
        guard let first = profile.displays.first else { return ApplyResult(configured: false, rotated: false) }
        // rotate first: the modes and positions below are those of the rotated screens
        var rotated = true
        let wanted = Dictionary(uniqueKeysWithValues: rotationsToApply(in: profile).map { ($0.key, $0.degrees) })
        for (id, k) in keys() {
            if let r = wanted[k], !setRotation(id, degrees: r) { rotated = false }
        }
        var idByKey: [String: CGDirectDisplayID] = [:]
        for (id, k) in keys() { idByKey[k] = id }
        var cfg: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&cfg) == .success, let c = cfg else { return ApplyResult(configured: false, rotated: rotated) }
        let main = profile.displays.first(where: \.isMain) ?? first
        for d in profile.displays {
            guard let id = idByKey[d.key] else { continue }
            if let m = pickMode(allModes(for: id), for: d, liveSideways: [90, 270].contains(rotation(of: id))) {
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
        // config ref is invalid after Complete; do not cancel
        return ApplyResult(configured: err == .success, rotated: rotated)
    }
}
