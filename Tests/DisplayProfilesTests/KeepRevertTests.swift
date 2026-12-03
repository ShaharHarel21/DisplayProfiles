import XCTest
@testable import DisplayProfiles

final class KeepRevertTests: XCTestCase {
    func testAsksOnlyAfterAManualApplyThatChangedSomething() {
        XCTAssertTrue(KeepRevert.shouldAsk(manual: true, enabled: true, changed: true))
        XCTAssertFalse(KeepRevert.shouldAsk(manual: false, enabled: true, changed: true))   // plug-in auto-apply
        XCTAssertFalse(KeepRevert.shouldAsk(manual: true, enabled: false, changed: true))   // setting off
        XCTAssertFalse(KeepRevert.shouldAsk(manual: true, enabled: true, changed: false))   // already in place
    }

    func testCountdownRunsFifteenSecondsAndExpiresOnce() {
        var c = KeepRevert.Countdown()
        XCTAssertEqual(c.remaining, 15)
        for _ in 1..<15 { XCTAssertFalse(c.tick()) }
        XCTAssertEqual(c.remaining, 1)
        XCTAssertFalse(c.expired)
        XCTAssertTrue(c.tick())            // the 15th tick is the one that reverts
        XCTAssertTrue(c.expired)
        XCTAssertFalse(c.tick())           // never a second revert
        XCTAssertEqual(c.remaining, 0)
    }

    func testCountdownNeverGoesNegative() {
        var c = KeepRevert.Countdown(seconds: -3)
        XCTAssertTrue(c.expired)
        XCTAssertFalse(c.tick())
    }

    func testRevertOnlyWhenTheSameDisplaysAreConnected() {
        XCTAssertTrue(KeepRevert.canRevert(snapshot: ["b", "a"], current: ["a", "b"]))
        XCTAssertFalse(KeepRevert.canRevert(snapshot: ["a", "b"], current: ["a"]))           // one unplugged
        XCTAssertFalse(KeepRevert.canRevert(snapshot: ["a", "b"], current: ["a", "b", "c"])) // one plugged in
    }

    func testKeysChangedOnlyWhenADisplayIsPluggedOrUnplugged() {
        // same set in another order, or the apply's own reconfiguration: not a plug-in change
        XCTAssertFalse(KeepRevert.keysChanged(from: ["b", "a"], to: ["a", "b"]))
        XCTAssertFalse(KeepRevert.keysChanged(from: ["a"], to: ["a"]))
        XCTAssertTrue(KeepRevert.keysChanged(from: ["a", "b"], to: ["a"]))           // unplugged
        XCTAssertTrue(KeepRevert.keysChanged(from: ["a", "b"], to: ["a", "b", "c"])) // plugged in
    }

    func testAskToKeepDefaultsOnAndFollowsTheSetting() {
        let d = UserDefaults.standard, old = d.object(forKey: KeepRevert.defaultsKey)
        defer { if let old { d.set(old, forKey: KeepRevert.defaultsKey) } else { d.removeObject(forKey: KeepRevert.defaultsKey) } }
        d.removeObject(forKey: KeepRevert.defaultsKey)
        XCTAssertTrue(KeepRevert.enabled)
        d.set(false, forKey: KeepRevert.defaultsKey)
        XCTAssertFalse(KeepRevert.enabled)
    }

    func testEveryNewStringHasAHebrewTranslation() {
        for k in ["Ask to keep new layouts", "Keep this layout?", "“%@” was applied. Reverting in %d s.", "Keep", "Revert",
                  "Reverted to previous layout", "Couldn't revert to the previous layout",
                  "Reverted, but a screen couldn't be rotated", "Displays changed, keeping this layout"] {
            XCTAssertNotNil(L.he[k], k)
        }
    }
}
