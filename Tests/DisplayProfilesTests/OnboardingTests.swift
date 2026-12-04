import XCTest
@testable import DisplayProfiles

final class OnboardingTests: XCTestCase {
    func testShowsOnlyBeforeAProfileExistsAndBeforeTheyFinish() {
        XCTAssertTrue(Onboarding.shouldShow(completed: false, profileCount: 0))
        XCTAssertFalse(Onboarding.shouldShow(completed: true, profileCount: 0))    // saved, or left with two displays
        XCTAssertFalse(Onboarding.shouldShow(completed: false, profileCount: 1))   // a profile already exists
        XCTAssertFalse(Onboarding.shouldShow(completed: true, profileCount: 2))
    }

    func testLeavingWithFewerThanTwoDisplaysComesBack() {
        XCTAssertFalse(Onboarding.finishesOnLeave(displayCount: 0))
        XCTAssertFalse(Onboarding.finishesOnLeave(displayCount: 1))
        XCTAssertTrue(Onboarding.finishesOnLeave(displayCount: 2))
        XCTAssertTrue(Onboarding.finishesOnLeave(displayCount: 3))
    }

    func testEveryNewStringHasAHebrewTranslation() {
        for k in ["Each desk remembers its layout.",
                  "Next time these screens connect, they go back.",
                  "Next time these displays connect, this layout comes back.",
                  "Continue", "Not now", "Done", "Saved.",
                  "Plug in another display. This window stays open.",
                  "Step %d of %d"] {
            XCTAssertNotNil(L.he[k], k)
        }
    }
}
