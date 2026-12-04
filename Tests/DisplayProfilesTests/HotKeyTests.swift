import XCTest
import SwiftUI
@testable import DisplayProfiles

final class HotKeyTests: XCTestCase {
    let cmd = KeyCombo.command, opt = KeyCombo.option, ctl = KeyCombo.control, shf = KeyCombo.shift
    func profile(_ name: String, _ c: KeyCombo? = nil) -> Profile { Profile(name: name, displays: [], shortcut: c) }

    // MARK: combo model

    func testNeedsCommandOptionOrControl() {
        XCTAssertTrue(KeyCombo(keyCode: 40, modifiers: cmd).isValid)
        XCTAssertTrue(KeyCombo(keyCode: 40, modifiers: opt | shf).isValid)
        XCTAssertTrue(KeyCombo(keyCode: 40, modifiers: ctl | opt | cmd | shf).isValid)
        XCTAssertFalse(KeyCombo(keyCode: 40, modifiers: 0).isValid)       // plain key
        XCTAssertFalse(KeyCombo(keyCode: 40, modifiers: shf).isValid)     // ⇧ alone is typing
        XCTAssertFalse(KeyCombo(keyCode: 200, modifiers: cmd).isValid)    // no such key
        XCTAssertFalse(KeyCombo(keyCode: 40, modifiers: cmd | 0x10000).isValid)   // unknown flag bits
    }

    func testCarbonModifiersFromEventFlags() {
        XCTAssertEqual(KeyCombo.carbon([.command, .shift]), cmd | shf)
        XCTAssertEqual(KeyCombo.carbon([.control, .option]), ctl | opt)
        XCTAssertEqual(KeyCombo.carbon([.capsLock, .function]), 0)   // not shortcut modifiers
        XCTAssertEqual(KeyCombo(keyCode: 0, flags: [.command, .option]), KeyCombo(keyCode: 0, modifiers: cmd | opt))
    }

    func testEventModifiersForTheMenu() {
        XCTAssertEqual(KeyCombo(keyCode: 0, modifiers: cmd | shf).eventModifiers, [.command, .shift])
        XCTAssertEqual(KeyCombo(keyCode: 0, modifiers: ctl | opt).eventModifiers, [.control, .option])
    }

    // MARK: display string

    func testDisplayListsModifiersInMenuOrder() {
        let us: (Int) -> String? = { KeyCombo.usNames[$0] }
        XCTAssertEqual(KeyCombo(keyCode: 40, modifiers: cmd | ctl | opt | shf).display(keyName: us), "⌃⌥⇧⌘K")
        XCTAssertEqual(KeyCombo(keyCode: 18, modifiers: cmd).display(keyName: us), "⌘1")
        XCTAssertEqual(KeyCombo(keyCode: 40, modifiers: ctl | opt).display(keyName: us), "⌃⌥K")
    }

    func testDisplayNamesSpecialKeysAndUnknownOnes() {
        XCTAssertEqual(KeyCombo(keyCode: 49, modifiers: ctl | cmd).display(), "⌃⌘Space")
        XCTAssertEqual(KeyCombo(keyCode: 126, modifiers: opt).display(), "⌥↑")
        XCTAssertEqual(KeyCombo(keyCode: 122, modifiers: cmd).display(), "⌘F1")
        XCTAssertEqual(KeyCombo(keyCode: 90, modifiers: cmd).display(), "⌘F20")
        XCTAssertEqual(KeyCombo(keyCode: 36, modifiers: cmd).display(), "⌘↩")
        XCTAssertEqual(KeyCombo(keyCode: 40, modifiers: cmd).display(keyName: { _ in nil }), "⌘?")
    }

    func testKeyEquivalentForTheMenu() {
        XCTAssertEqual(KeyCombo(keyCode: 49, modifiers: cmd).keyEquivalent, .space)
        XCTAssertEqual(KeyCombo(keyCode: 126, modifiers: cmd).keyEquivalent, .upArrow)
        XCTAssertEqual(KeyCombo(keyCode: 36, modifiers: cmd).keyEquivalent, .return)
        XCTAssertEqual(KeyCombo(keyCode: 122, modifiers: cmd).keyEquivalent, KeyEquivalent(Character(Unicode.Scalar(0xF704)!)))
        XCTAssertEqual(KeyCombo(keyCode: 120, modifiers: cmd).keyEquivalent, KeyEquivalent(Character(Unicode.Scalar(0xF705)!)))
    }

    // MARK: Codable

    func testComboEncodesAsKeyCodeAndModifiers() throws {
        let c = KeyCombo(keyCode: 40, modifiers: cmd | ctl)
        let enc = JSONEncoder(); enc.outputFormatting = .sortedKeys
        XCTAssertEqual(String(data: try enc.encode(c), encoding: .utf8), #"{"keyCode":40,"modifiers":4352}"#)
        XCTAssertEqual(try JSONDecoder().decode(KeyCombo.self, from: try enc.encode(c)), c)
    }

    func testOldProfilesWithoutShortcutStillDecode() throws {
        let json = #"[{"id":"7C9E6679-7425-40DE-944B-E07FC1F90AE7","name":"Office","displays":[]}]"#
        let ps = try JSONDecoder().decode([Profile].self, from: Data(json.utf8))
        XCTAssertEqual(ps.count, 1)
        XCTAssertEqual(ps[0].name, "Office")
        XCTAssertNil(ps[0].shortcut)
    }

    func testProfileShortcutRoundTripsAndNilIsNotWritten() throws {
        let with = profile("Desk", KeyCombo(keyCode: 2, modifiers: cmd | opt))
        let back = try JSONDecoder().decode(Profile.self, from: try JSONEncoder().encode(with))
        XCTAssertEqual(back.shortcut, KeyCombo(keyCode: 2, modifiers: cmd | opt))
        let without = String(data: try JSONEncoder().encode(profile("Plain")), encoding: .utf8)!
        XCTAssertFalse(without.contains("shortcut"))   // a profile without one stays as it was saved before
    }

    // MARK: conflicts

    func testOwnerIsAnotherProfileWithTheSameCombo() {
        let c = KeyCombo(keyCode: 40, modifiers: cmd | ctl)
        let a = profile("A", c), b = profile("B")
        XCTAssertEqual(HotKeys.owner(of: c, excluding: b.id, in: [a, b])?.name, "A")
        XCTAssertNil(HotKeys.owner(of: c, excluding: a.id, in: [a, b]))   // its own is not a conflict
        XCTAssertNil(HotKeys.owner(of: KeyCombo(keyCode: 40, modifiers: cmd | opt), excluding: b.id, in: [a, b]))
    }

    func testIssueOrderAndWhichOnesBlock() {
        let c = KeyCombo(keyCode: 40, modifiers: cmd | ctl)
        let a = profile("A", c), b = profile("B")
        func issue(_ k: KeyCombo, sys: Bool = false) -> HotKeys.Issue? {
            HotKeys.issue(for: k, profileID: b.id, in: [a, b], systemTaken: { _ in sys })
        }
        XCTAssertEqual(issue(c, sys: true), .otherProfile("A"))   // most specific first
        XCTAssertTrue(issue(c)!.blocks)
        XCTAssertEqual(issue(KeyCombo(keyCode: 12, modifiers: cmd), sys: true), .appShortcut)   // reserved beats macOS
        XCTAssertEqual(issue(KeyCombo(keyCode: 20, modifiers: cmd | shf), sys: true), .macOS)   // ⌘⇧3
        XCTAssertNil(issue(KeyCombo(keyCode: 38, modifiers: cmd | opt)))
        XCTAssertFalse(HotKeys.Issue.macOS.blocks)
        XCTAssertTrue(HotKeys.Issue.appShortcut.blocks)
    }

    func testReservedPlainCommandShortcutsAreBlocked() {
        // C V X Z A S Q W Tab Space, and only with modifiers exactly ⌘
        let keys = [8, 9, 7, 6, 0, 1, 12, 13, 48, 49]
        XCTAssertEqual(HotKeys.reservedCommandKeys, Set(keys))
        for k in keys {
            let plain = KeyCombo(keyCode: k, modifiers: cmd)
            XCTAssertTrue(HotKeys.isReservedCommand(plain), "key \(k)")
            XCTAssertEqual(HotKeys.issue(for: plain, profileID: nil, in: [], systemTaken: { _ in true }), .appShortcut)
            XCTAssertTrue(HotKeys.issue(for: plain, profileID: nil, in: [], systemTaken: { _ in false })!.blocks)
            // ⌘⇧, ⌘⌥, ⌃⌘ of the same key are not reserved
            for extra in [cmd | shf, cmd | opt, cmd | ctl] {
                let wider = KeyCombo(keyCode: k, modifiers: extra)
                XCTAssertFalse(HotKeys.isReservedCommand(wider), "key \(k) modifiers \(extra)")
                XCTAssertNotEqual(HotKeys.issue(for: wider, profileID: nil, in: [], systemTaken: { _ in false }), .appShortcut)
            }
        }
        // a plain ⌘ key that is not on the list (N, K, 1) is not reserved
        for k in [45, 40, 18] {
            XCTAssertFalse(HotKeys.isReservedCommand(KeyCombo(keyCode: k, modifiers: cmd)))
        }
    }

    func testReservedMessageNamesTheComboAndSuggestsControlOption() {
        let c = KeyCombo(keyCode: 8, modifiers: cmd)
        let msg = HotKeys.reservedMessage(c)
        XCTAssertTrue(msg.hasPrefix(c.display()), msg)   // "⌘C" (or the Hebrew-wrapped equivalent)
        XCTAssertTrue(msg.contains("⌃⌥⌘"), msg)
        XCTAssertEqual(msg, String(format: L.t("%@ is used by every app. Try ⌃⌥ or ⌃⌥⌘."), c.display()))
    }

    func testSystemShortcutLookupMatchesKeyAndModifiersExactly() {
        let e = [SystemHotKeys.Entry(keyCode: 49, modifiers: cmd), SystemHotKeys.Entry(keyCode: 20, modifiers: cmd | shf)]
        XCTAssertTrue(SystemHotKeys.isTaken(KeyCombo(keyCode: 49, modifiers: cmd), entries: e))      // ⌘Space
        XCTAssertTrue(SystemHotKeys.isTaken(KeyCombo(keyCode: 20, modifiers: cmd | shf), entries: e)) // ⌘⇧3
        XCTAssertFalse(SystemHotKeys.isTaken(KeyCombo(keyCode: 49, modifiers: cmd | opt), entries: e))
        XCTAssertFalse(SystemHotKeys.isTaken(KeyCombo(keyCode: 49, modifiers: cmd), entries: []))
    }

    // MARK: menu

    func testMenuShowsTheGlobalShortcutInsteadOfCommandN() {
        let g = KeyCombo(keyCode: 40, modifiers: ctl | opt)
        let ps = [profile("A"), profile("B", g), profile("C")]
        XCTAssertEqual(HotKeys.menuShortcut(at: 0, in: ps), .numbered(1))
        XCTAssertEqual(HotKeys.menuShortcut(at: 1, in: ps), .global(g))
        XCTAssertEqual(HotKeys.menuShortcut(at: 2, in: ps), .numbered(3))
    }

    func testMenuKeepsOnlyTheFirstNineNumbered() {
        let ps = (0..<11).map { profile("P\($0)") }
        XCTAssertEqual(HotKeys.menuShortcut(at: 8, in: ps), .numbered(9))
        XCTAssertNil(HotKeys.menuShortcut(at: 9, in: ps))
    }

    func testMenuDropsACommandNThatAnotherProfileOwnsGlobally() {
        let cmd2 = KeyCombo(keyCode: 19, modifiers: cmd)   // ⌘2
        let ps = [profile("A"), profile("B"), profile("C", cmd2)]
        XCTAssertEqual(HotKeys.menuShortcut(at: 2, in: ps), .global(cmd2))
        XCTAssertNil(HotKeys.menuShortcut(at: 1, in: ps))   // B would have been ⌘2
        XCTAssertEqual(HotKeys.menuShortcut(at: 0, in: ps), .numbered(1))
    }

    // MARK: strings

    func testEveryNewStringHasAHebrewTranslation() {
        for k in ["Shortcut", "Click to record", "Type shortcut…", "Clear shortcut",
                  "Click, then press the keys. Esc cancels. It needs ⌘, ⌥ or ⌃.", "Add ⌘, ⌥ or ⌃ to the shortcut.",
                  "Try ⌃⌥ or ⌃⌥⌘ plus a key.",
                  "This shortcut couldn't be turned on. Another app may be using it.", "Already used by “%@”. Pick another shortcut.",
                  "macOS already uses this shortcut, so it may not work.",
                  "%@ is used by every app. Try ⌃⌥ or ⌃⌥⌘.", "Profile not applied",
                  "The displays for “%@” aren't connected.",
                  "This desk", "Other desks", "%d displays", "Its displays are connected", "Its displays aren't connected",
                  "Profile", "Display",
                  "Draws a line through the middle of each display. Drag one until its line meets its neighbour's to line up their centres.",
                  "Drawn at real size. Drag a display (or use the arrow keys) to where it sits on your desk: macOS follows, so the cursor crosses between displays without a jump.",
                  "Arrow keys move the selected display 1 mm, Shift+arrow 10 mm, and macOS follows."] {
            XCTAssertNotNil(L.he[k], k)
        }
    }
}
