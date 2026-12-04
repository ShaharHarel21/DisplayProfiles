import SwiftUI
import AppKit
import Carbon

/// A global shortcut: a key (virtual key code) and Carbon modifier flags. Stored on a Profile as
/// `{"keyCode": 40, "modifiers": 4352}`; a profile without one has no such field.
struct KeyCombo: Codable, Equatable, Hashable {
    var keyCode: Int
    var modifiers: Int   // Carbon: cmdKey 256, shiftKey 512, optionKey 2048, controlKey 4096

    static let command = cmdKey, shift = shiftKey, option = optionKey, control = controlKey

    /// Without one of ⌘ ⌥ ⌃ a shortcut would fire on plain typing; ⇧ alone is not enough.
    static let required = cmdKey | optionKey | controlKey
    var isValid: Bool {
        (0...126).contains(keyCode) && modifiers & ~(Self.required | Self.shift) == 0 && modifiers & Self.required != 0
    }

    init(keyCode: Int, modifiers: Int) { self.keyCode = keyCode; self.modifiers = modifiers }
    init(keyCode: Int, flags: NSEvent.ModifierFlags) { self.init(keyCode: keyCode, modifiers: Self.carbon(flags)) }

    static func carbon(_ f: NSEvent.ModifierFlags) -> Int {
        (f.contains(.command) ? cmdKey : 0) | (f.contains(.shift) ? shiftKey : 0) |
        (f.contains(.option) ? optionKey : 0) | (f.contains(.control) ? controlKey : 0)
    }

    var eventModifiers: SwiftUI.EventModifiers {
        var m: SwiftUI.EventModifiers = []
        if modifiers & Self.command != 0 { m.insert(.command) }
        if modifiers & Self.shift != 0 { m.insert(.shift) }
        if modifiers & Self.option != 0 { m.insert(.option) }
        if modifiers & Self.control != 0 { m.insert(.control) }
        return m
    }

    // MARK: display

    /// Modifiers in the order macOS menus print them (⌃⌥⇧⌘), then the key: "⌃⌥⌘K".
    /// `keyName` is how a key is spelled; the default follows the keyboard layout, tests pass their own.
    func display(keyName: (Int) -> String? = KeyCombo.layoutName) -> String {
        var s = ""
        if modifiers & Self.control != 0 { s += "⌃" }
        if modifiers & Self.option != 0 { s += "⌥" }
        if modifiers & Self.shift != 0 { s += "⇧" }
        if modifiers & Self.command != 0 { s += "⌘" }
        return s + (keyName(keyCode) ?? "?")
    }

    /// Key codes of F1...F20.
    static let fKeys = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]

    /// Keys that are not letters or digits, spelled as macOS menus spell them.
    static let specialNames: [Int: String] = {
        var n: [Int: String] = [36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 76: "⌅", 117: "⌦",
                                115: "↖", 119: "↘", 116: "⇞", 121: "⇟", 123: "←", 124: "→", 125: "↓", 126: "↑"]
        for (i, c) in fKeys.enumerated() { n[c] = "F\(i + 1)" }
        return n
    }()

    /// US layout, the fallback when the layout can't be read.
    static let usNames: [Int: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E",
        15: "R", 16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-",
        28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";",
        42: "\\", 43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 50: "`",
    ]

    /// The key's name on the current keyboard layout, from its Latin (ASCII-capable) one so a Hebrew layout
    /// still shows "K", as menus do.
    static func layoutName(_ code: Int) -> String? {
        if let s = specialNames[code] { return s }
        guard let src = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let p = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return usNames[code] }
        let data = Unmanaged<CFData>.fromOpaque(p).takeUnretainedValue()
        let layout = unsafeBitCast(CFDataGetBytePtr(data), to: UnsafePointer<UCKeyboardLayout>.self)
        var dead: UInt32 = 0, len = 0
        var chars = [UniChar](repeating: 0, count: 4)
        let r = UCKeyTranslate(layout, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                               OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, chars.count, &len, &chars)
        let s = String(utf16CodeUnits: chars, count: len).uppercased()
        guard r == noErr, len > 0, let u = s.unicodeScalars.first, u.value > 0x20, u.value != 0x7F else { return usNames[code] }
        return s
    }

    /// The same key as a SwiftUI key equivalent, for showing the shortcut on a menu row. Nil for a key it can't name.
    var keyEquivalent: KeyEquivalent? {
        switch keyCode {
        case 36: return .return
        case 48: return .tab
        case 49: return .space
        case 51: return .delete
        case 53: return .escape
        case 117: return .deleteForward
        case 115: return .home
        case 119: return .end
        case 116: return .pageUp
        case 121: return .pageDown
        case 123: return .leftArrow
        case 124: return .rightArrow
        case 125: return .downArrow
        case 126: return .upArrow
        default:
            // F1...F20 are private-use characters in a menu key equivalent
            if let i = Self.fKeys.firstIndex(of: keyCode), let u = Unicode.Scalar(0xF704 + i) { return KeyEquivalent(Character(u)) }
            guard let n = Self.layoutName(keyCode)?.lowercased(), n.count == 1, let c = n.first else { return nil }
            return KeyEquivalent(c)
        }
    }
}

/// What the menu shows on a profile's row.
enum MenuShortcut: Equatable {
    case global(KeyCombo)   // the profile's own system-wide shortcut
    case numbered(Int)      // ⌘1...⌘9 by position in the list
}

/// The rules around profile shortcuts, apart from any window or Carbon call so they can be tested.
enum HotKeys {
    /// The profile that already has `combo`, if it is not `id` itself.
    static func owner(of combo: KeyCombo, excluding id: UUID?, in profiles: [Profile]) -> Profile? {
        profiles.first { $0.id != id && $0.shortcut == combo }
    }

    /// A profile's own shortcut when it has one, else ⌘N for the first nine. The ⌘N is dropped when another
    /// profile has that very combo as its global one, so two rows never claim the same key.
    static func menuShortcut(at i: Int, in profiles: [Profile]) -> MenuShortcut? {
        if let c = profiles[i].shortcut { return .global(c) }
        guard i < 9 else { return nil }
        let digit = KeyCombo(keyCode: [18, 19, 20, 21, 23, 22, 26, 28, 25][i], modifiers: KeyCombo.command)
        return profiles.contains(where: { $0.shortcut == digit }) ? nil : .numbered(i + 1)
    }

    enum Issue: Equatable {
        case otherProfile(String)   // blocks saving
        case appShortcut            // plain ⌘C, ⌘Q...: refused, every app uses them
        case macOS                  // a system shortcut (Spotlight, screenshots, ...): warning only
        case mayClash               // RegisterEventHotKey failed: another app may hold it; warning only
        var blocks: Bool {
            switch self {
            case .otherProfile, .appShortcut: return true
            default: return false
            }
        }
    }

    /// Most specific problem first. Another profile's shortcut and a reserved plain-⌘ combo are refused;
    /// a clash with macOS or a possible clash with another app is only a warning.
    static func issue(for c: KeyCombo, profileID: UUID?, in profiles: [Profile],
                      systemTaken: (KeyCombo) -> Bool, mayClashWithOtherApp: () -> Bool) -> Issue? {
        if let p = owner(of: c, excluding: profileID, in: profiles) { return .otherProfile(p.name) }
        if isReservedCommand(c) { return .appShortcut }
        if systemTaken(c) { return .macOS }
        if mayClashWithOtherApp() { return .mayClash }
        return nil
    }

    /// Plain ⌘ plus C V X Z A S Q W Tab Space: every app uses these, so they are refused.
    /// Only exact ⌘ (not ⌘⇧ or ⌘⌥ of the same key).
    static let reservedCommandKeys: Set<Int> = [8, 9, 7, 6, 0, 1, 12, 13, 48, 49]
    static func isReservedCommand(_ c: KeyCombo) -> Bool {
        c.modifiers == KeyCombo.command && reservedCommandKeys.contains(c.keyCode)
    }

    /// "⌘C is used by every app. Try ⌃⌥ or ⌃⌥⌘."
    static func reservedMessage(_ c: KeyCombo) -> String {
        L.t("%@ is used by every app. Try ⌃⌥ or ⌃⌥⌘.", c.display())
    }
}

/// System shortcuts macOS has switched on (Spotlight, screenshots, Mission Control...), from `CopySymbolicHotKeys`.
enum SystemHotKeys {
    struct Entry: Equatable { var keyCode: Int; var modifiers: Int }

    static func isTaken(_ c: KeyCombo, entries: [Entry] = SystemHotKeys.enabled()) -> Bool {
        entries.contains { $0.keyCode == c.keyCode && $0.modifiers == c.modifiers }
    }

    static func enabled() -> [Entry] {
        var u: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&u) == noErr, let all = u?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return all.compactMap { d in
            guard d[kHISymbolicHotKeyEnabled as String] as? Bool == true,
                  let k = d[kHISymbolicHotKeyCode as String] as? Int, let m = d[kHISymbolicHotKeyModifiers as String] as? Int,
                  k != 65535 else { return nil }   // 65535: an entry with no key
            return Entry(keyCode: k, modifiers: m)
        }
    }
}

/// Registers the profiles' shortcuts system-wide with Carbon's RegisterEventHotKey: no Accessibility
/// permission needed, and the pressed keys go to this app instead of the one in front.
final class HotKeyCenter {
    static let shared = HotKeyCenter()
    /// Called on the main queue with the profile whose shortcut was pressed.
    var onPress: ((UUID) -> Void)?
    /// Profiles whose shortcut could not be registered (another app holds it).
    private(set) var failed: Set<UUID> = []

    private var wanted: [UUID: KeyCombo] = [:]
    private var applied: [UUID: KeyCombo]?   // what was last tried; nil when nothing is registered
    private var refs: [UUID: EventHotKeyRef] = [:]
    private var idToProfile: [UInt32: UUID] = [:]
    private var nextID: UInt32 = 1
    private var suspended = false
    private var handler: EventHandlerRef?
    private let signature: OSType = 0x4450_5248   // 'DPRH'

    /// Makes the registered shortcuts match `profiles`: new ones added, changed ones replaced, removed ones dropped.
    func sync(_ profiles: [Profile]) {
        wanted = Dictionary(profiles.compactMap { p in p.shortcut.flatMap { $0.isValid ? (p.id, $0) : nil } }, uniquingKeysWith: { a, _ in a })
        register()
    }

    /// While a shortcut is being recorded nothing is registered, so the keys reach the recorder
    /// (otherwise an existing shortcut would fire instead of being typed).
    func setSuspended(_ on: Bool) {
        guard suspended != on else { return }
        suspended = on
        if on { unregisterAll() } else { register() }
    }

    /// True when this process could not register `c`, which usually means another process holds it exclusively.
    /// Most launchers (Raycast, Alfred) share the combo, so RegisterEventHotKey still succeeds and this stays false;
    /// a warning based on it is only a "may clash", never a promise that we detected the other app.
    func mayClashWithOtherApp(_ c: KeyCombo, for id: UUID) -> Bool {
        if applied?[id] == c { return failed.contains(id) }
        if applied?.values.contains(c) == true { return false }   // another profile of ours: reported as that
        var ref: EventHotKeyRef?
        let r = RegisterEventHotKey(UInt32(c.keyCode), UInt32(c.modifiers), EventHotKeyID(signature: signature, id: 0), GetApplicationEventTarget(), 0, &ref)
        if r == noErr, let ref { UnregisterEventHotKey(ref); return false }
        return true
    }

    private func register() {
        guard !suspended else { return }
        if applied == wanted { return }
        unregisterAll()
        installHandler()
        for (id, c) in wanted {
            var ref: EventHotKeyRef?
            let hid = nextID; nextID += 1
            let r = RegisterEventHotKey(UInt32(c.keyCode), UInt32(c.modifiers), EventHotKeyID(signature: signature, id: hid), GetApplicationEventTarget(), 0, &ref)
            if r == noErr, let ref { refs[id] = ref; idToProfile[hid] = id }
            else { failed.insert(id); NSLog("DisplayProfiles: could not register shortcut \(c.display()) (status \(r))") }
        }
        applied = wanted
    }

    private func unregisterAll() {
        for ref in refs.values { UnregisterEventHotKey(ref) }
        refs = [:]; idToProfile = [:]; failed = []; applied = nil
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hid = EventHotKeyID()
            guard let event, GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                               nil, MemoryLayout<EventHotKeyID>.size, nil, &hid) == noErr else { return OSStatus(eventNotHandledErr) }
            HotKeyCenter.shared.pressed(hid.id)
            return noErr
        }, 1, &spec, nil, &handler)
    }

    private func pressed(_ hid: UInt32) {
        guard let id = idToProfile[hid] else { return }
        // off the Carbon callback: applying a layout takes a while
        DispatchQueue.main.async { [weak self] in self?.onPress?(id) }
    }
}
