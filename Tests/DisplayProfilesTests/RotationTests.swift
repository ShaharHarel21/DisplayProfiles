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
        XCTAssertFalse(p.displays[0].isSideways)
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

    // MARK: portrait size is used as landscape when rotation is not applied

    func portrait(_ key: String = "ext", rotation: Int, pixelsSwapped: Bool = true) -> DisplayConfig {
        // width/height as rotate() stored them: the screen as it sits on the desk
        var d = display(key, rotation: rotation, x: 1728, width: 1440, height: 2560)
        if !pixelsSwapped {
            d.pixelWidth = 2560
            d.pixelHeight = 1440
        }
        return d
    }

    func landscape(_ key: String = "ext", rotation: Int? = 0) -> DisplayConfig {
        display(key, rotation: rotation, x: 1728, width: 2560, height: 1440)
    }

    func testModeSizeSwapsPortraitNinetyWhenRotationIsOff() {
        let d = portrait(rotation: 90)
        let s = DisplayManager.modeSize(of: d)
        XCTAssertEqual(s.width, 2560)
        XCTAssertEqual(s.height, 1440)
        XCTAssertEqual(d.width, 1440)    // stored profile is not rewritten
        XCTAssertEqual(d.height, 2560)
        XCTAssertEqual(d.rotation, 90)
    }

    func testModeSizeSwapsPortraitTwoSeventyWhenRotationIsOff() {
        let d = portrait(rotation: 270)
        let s = DisplayManager.modeSize(of: d)
        XCTAssertEqual(s.width, 2560)
        XCTAssertEqual(s.height, 1440)
        XCTAssertEqual(d.rotation, 270)
    }

    func testLayoutSizeSwapsPortraitWhenRotationIsOffAndMatchesLandscapeLive() {
        let saved = portrait(rotation: 90)
        let live = landscape()
        XCTAssertEqual(DisplayManager.layoutSize(of: saved, canRotate: false).width, 2560)
        XCTAssertEqual(DisplayManager.layoutSize(of: saved, canRotate: false).height, 1440)
        XCTAssertTrue(DisplayManager.sizeMatches(saved, live: live, canRotate: false))
        // pixels stored unrotated (as captureCurrent writes them) also match
        XCTAssertTrue(DisplayManager.sizeMatches(portrait(rotation: 90, pixelsSwapped: false), live: live, canRotate: false))
        XCTAssertEqual(saved.width, 1440)
        XCTAssertEqual(saved.height, 2560)
        XCTAssertEqual(saved.rotation, 90)
    }

    func testZeroAndOneEightyKeepSizeWhenRotationIsOff() {
        for r in [0, 180] {
            let d = landscape(rotation: r)
            XCTAssertEqual(DisplayManager.modeSize(of: d).width, 2560)
            XCTAssertEqual(DisplayManager.modeSize(of: d).height, 1440)
            XCTAssertEqual(DisplayManager.layoutSize(of: d, canRotate: false).width, 2560)
            XCTAssertEqual(DisplayManager.layoutSize(of: d, canRotate: false).height, 1440)
            XCTAssertTrue(DisplayManager.sizeMatches(d, live: landscape(), canRotate: false))
        }
    }

    func testRotationOnPathKeepsPortraitLayoutAndUnrotatedMode() {
        let saved = portrait(rotation: 90)
        // Intel apply still picks the unrotated (landscape) mode, then turns the screen
        XCTAssertEqual(DisplayManager.modeSize(of: saved).width, 2560)
        XCTAssertEqual(DisplayManager.modeSize(of: saved).height, 1440)
        // after rotation the live bounds are portrait, so auto-match uses the stored size as-is
        XCTAssertEqual(DisplayManager.layoutSize(of: saved, canRotate: true).width, 1440)
        XCTAssertEqual(DisplayManager.layoutSize(of: saved, canRotate: true).height, 2560)
        XCTAssertTrue(DisplayManager.sizeMatches(saved, live: portrait(rotation: 90), canRotate: true))
        XCTAssertFalse(DisplayManager.sizeMatches(saved, live: landscape(), canRotate: true))
        XCTAssertEqual(saved.width, 1440)
        XCTAssertEqual(saved.height, 2560)
    }
}

final class StandingMonitorTests: XCTestCase {
    /// A monitor the user stood on its side in System Settings (rotation 90, portrait points), saved like that.
    func standing() -> DisplayConfig {
        DisplayConfig(key: "dell", name: "Dell", x: -1440, y: -560, width: 1440, height: 2560, refresh: 60, isMain: false,
                      mirrorOf: nil, pixelWidth: 2880, pixelHeight: 5120, rotation: 90)
    }

    func testAStandingMonitorMatchesItselfWhenThisMacDoesNotTurnScreens() {
        let d = standing()
        XCTAssertEqual(DisplayManager.layoutSize(of: d, liveSideways: true, canRotate: false).width, 1440)
        XCTAssertEqual(DisplayManager.layoutSize(of: d, liveSideways: true, canRotate: false).height, 2560)
        XCTAssertTrue(DisplayManager.sizeMatches(d, live: d, canRotate: false))
    }

    func testAPortraitProfileStillMatchesALandscapeScreen() {
        // the 1.7.1 case: saved portrait in 1.7.0, the screen now stays landscape
        var live = standing()
        live.width = 2560; live.height = 1440; live.pixelWidth = 5120; live.pixelHeight = 2880; live.rotation = 0
        XCTAssertTrue(DisplayManager.sizeMatches(standing(), live: live, canRotate: false))
    }

    func testAStandingMonitorDoesNotMatchTheOtherOrientationOfTheSameSizes() {
        var live = standing()
        live.rotation = 0   // portrait points but not turned: some other screen shape
        XCTAssertFalse(DisplayManager.sizeMatches(standing(), live: live, canRotate: false))
    }
}
