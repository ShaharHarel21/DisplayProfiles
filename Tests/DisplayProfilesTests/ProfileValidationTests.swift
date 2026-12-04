import XCTest
@testable import DisplayProfiles

final class ProfileValidationTests: XCTestCase {
    private func display(_ key: String, x: Int = 0, width: Int = 1920) -> DisplayConfig {
        DisplayConfig(key: key, name: key, x: x, y: 0, width: width, height: 1080, refresh: 60, isMain: x == 0, mirrorOf: nil)
    }

    func testRejectsARefreshRateTheEditorCannotShow() {
        for bad in [1e300, -1, Double.infinity, Double.nan] {
            var d = display("a"); d.refresh = bad
            XCTAssertFalse(Profile(name: "refresh", displays: [d]).isValid, "\(bad)")
        }
    }

    func testAcceptsAnOrdinaryProfile() {
        XCTAssertTrue(Profile(name: "ok", displays: [display("a"), display("b", x: -1920)]).isValid)
    }

    func testRejectsValuesThatWouldCrashApply() {
        XCTAssertFalse(Profile(name: "twice", displays: [display("a"), display("a", x: 1920)]).isValid)
        XCTAssertFalse(Profile(name: "far", displays: [display("a"), display("b", x: Int.max)]).isValid)
        XCTAssertFalse(Profile(name: "low", displays: [display("a"), display("b", x: Int.min)]).isValid)
        XCTAssertFalse(Profile(name: "wide", displays: [display("a", width: Int.max)]).isValid)
    }
}
