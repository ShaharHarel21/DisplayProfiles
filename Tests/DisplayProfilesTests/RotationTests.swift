import XCTest
@testable import DisplayProfiles

final class RotationTests: XCTestCase {
    func display(_ key: String, rotation: Int?, x: Int = 0, y: Int = 0, width: Int = 2560, height: Int = 1440) -> DisplayConfig {
        DisplayConfig(key: key, name: key, x: x, y: y, width: width, height: height,
                      refresh: 60, isMain: key == "builtin", mirrorOf: nil,
                      pixelWidth: width, pixelHeight: height, rotation: rotation)
    }

    func profile(_ rotation: Int?) -> Profile {
        Profile(name: "Desk", displays: [display("builtin", rotation: 0), display("ext", rotation: rotation, x: 1728)])
    }

    // MARK: apply skips rotation when this Mac does not turn screens

    func testRotationsToApplyIsEmptyWhenRotationIsOff() {
        let p = profile(90)
        XCTAssertTrue(DisplayManager.rotationsToApply(in: p, canRotate: false).isEmpty)
    }

    func testRotationsToApplyIncludesSavedValuesWhenRotationIsOn() {
        let p = profile(90)
        let got = DisplayManager.rotationsToApply(in: p, canRotate: true)
        XCTAssertEqual(got.map(\.key), ["builtin", "ext"])
        XCTAssertEqual(got.map(\.degrees), [0, 90])
    }

    func testRotationsToApplyLeavesOldProfilesAlone() {
        // a profile saved before rotation was recorded has nil: apply must not call setRotation for it
        let p = profile(nil)
        let got = DisplayManager.rotationsToApply(in: p, canRotate: true)
        XCTAssertEqual(got.map(\.key), ["builtin"])
        XCTAssertEqual(got.map(\.degrees), [0])
        XCTAssertFalse(got.contains { $0.key == "ext" })
    }

    func testThisMacSkipsRotationOnAppleSilicon() {
        let p = profile(90)
        #if arch(arm64)
        XCTAssertFalse(DisplayManager.canRotateDisplays)
        XCTAssertTrue(DisplayManager.rotationsToApply(in: p).isEmpty)
        #else
        if DisplayManager.canRotateDisplays {
            XCTAssertEqual(DisplayManager.rotationsToApply(in: p).map(\.degrees), [0, 90])
        } else {
            // Intel slice running under Rosetta on Apple silicon
            XCTAssertTrue(DisplayManager.rotationsToApply(in: p).isEmpty)
        }
        #endif
    }

    // MARK: saved rotation is not a mismatch when it isn't applied

    func testRotationIsCompatibleWhenThisMacDoesNotTurnScreens() {
        XCTAssertTrue(DisplayManager.rotationIsCompatible(saved: 90, live: 0, canRotate: false))
        XCTAssertTrue(DisplayManager.rotationIsCompatible(saved: 90, live: 90, canRotate: false))
        XCTAssertTrue(DisplayManager.rotationIsCompatible(saved: nil, live: 180, canRotate: false))
    }

    func testRotationIsCompatibleOnIntelOnlyWhenItMatchesOrWasNeverSaved() {
        XCTAssertTrue(DisplayManager.rotationIsCompatible(saved: 90, live: 90, canRotate: true))
        XCTAssertTrue(DisplayManager.rotationIsCompatible(saved: nil, live: 180, canRotate: true))
        XCTAssertFalse(DisplayManager.rotationIsCompatible(saved: 90, live: 0, canRotate: true))
    }

    // MARK: Codable round-trip and edit/save keep a stored rotation

    func testProfileRoundTripsRotation() throws {
        let p = profile(90)
        let back = try JSONDecoder().decode(Profile.self, from: try JSONEncoder().encode(p))
        XCTAssertEqual(back.displays.first { $0.key == "ext" }?.rotation, 90)
        XCTAssertEqual(back.displays.first { $0.key == "builtin" }?.rotation, 0)
    }

    func testOldProfilesWithoutRotationStillDecodeAsNil() throws {
        let json = """
        {"id":"7C9E6679-7425-40DE-944B-E07FC1F90AE7","name":"Office",
         "displays":[{"key":"ext","name":"Dell","x":1728,"y":0,"width":2560,"height":1440,
                      "refresh":60,"isMain":false}]}
        """
        let p = try JSONDecoder().decode(Profile.self, from: Data(json.utf8))
        XCTAssertNil(p.displays[0].rotation)
    }

    func testEditingAndReencodingAProfileKeepsStoredRotation() throws {
        var p = try JSONDecoder().decode(Profile.self, from: try JSONEncoder().encode(profile(90)))
        p.name = "Home"
        if let i = p.displays.firstIndex(where: { $0.key == "ext" }) {
            p.displays[i].x = 1800
            p.displays[i].y = 100
        }
        let back = try JSONDecoder().decode(Profile.self, from: try JSONEncoder().encode(p))
        XCTAssertEqual(back.name, "Home")
        XCTAssertEqual(back.displays.first { $0.key == "ext" }?.rotation, 90)
        XCTAssertEqual(back.displays.first { $0.key == "ext" }?.x, 1800)
    }
}
