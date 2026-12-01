import XCTest
@testable import DisplayProfiles

final class RotationTests: XCTestCase {
    func testProfilesSavedBeforeRotationLoadAsUpright() throws {
        let json = #"[{"id":"7C1B2E8A-0F6E-4C8B-9B53-0C4A1D2E3F40","name":"Office","displays":[{"key":"builtin","name":"Built-in","x":0,"y":0,"width":1728,"height":1117,"refresh":120,"isMain":true}]}]"#
        let ps = try JSONDecoder().decode([Profile].self, from: Data(json.utf8))
        XCTAssertNil(ps[0].displays[0].rotation)
        XCTAssertEqual(ps[0].displays[0].degrees, 0)
        XCTAssertFalse(ps[0].displays[0].isSideways)
    }

    func testRotationRoundTrips() throws {
        let d = DisplayConfig(key: "1-2-3", name: "Dell", x: 1728, y: 0, width: 1440, height: 2560, refresh: 60,
                              isMain: false, mirrorOf: nil, rotation: 90)
        let back = try JSONDecoder().decode(DisplayConfig.self, from: JSONEncoder().encode(d))
        XCTAssertEqual(back, d)
        XCTAssertTrue(back.isSideways)
        XCTAssertFalse(DisplayConfig(key: "k", name: "n", x: 0, y: 0, width: 1, height: 1, refresh: 60,
                                     isMain: true, mirrorOf: nil, rotation: 180).isSideways)
    }
}
