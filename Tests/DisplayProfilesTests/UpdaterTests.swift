import XCTest
@testable import DisplayProfiles

final class UpdaterTests: XCTestCase {
    func testComparesVersionsNumberByNumber() {
        XCTAssertTrue(Updater.isNewer("1.3.0", than: "1.2.0"))
        XCTAssertTrue(Updater.isNewer("v1.10.0", than: "1.9.2"))     // 10 > 9, not "1" < "9"
        XCTAssertTrue(Updater.isNewer("1.2.1", than: "1.2"))
        XCTAssertFalse(Updater.isNewer("1.2.0", than: "1.2"))        // equal
        XCTAssertFalse(Updater.isNewer("v1.2.0", than: "1.2.0"))
        XCTAssertFalse(Updater.isNewer("1.1.1", than: "1.2.0"))
    }
}
