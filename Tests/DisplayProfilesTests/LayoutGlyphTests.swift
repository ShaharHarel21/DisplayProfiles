import XCTest
@testable import DisplayProfiles

final class LayoutGlyphTests: XCTestCase {
    func display(_ key: String, x: Int, y: Int = 0, w: Int, h: Int, main: Bool = false, mirrorOf: String? = nil) -> DisplayConfig {
        DisplayConfig(key: key, name: key, x: x, y: y, width: w, height: h, refresh: 60, isMain: main, mirrorOf: mirrorOf)
    }

    func testTilesKeepProportionsAndFitCentred() {
        // two 1920×1080 side by side: 3840×1080, fit into 100×100 → 100 wide, centred vertically
        let t = LayoutGlyph.tiles([display("a", x: 0, w: 1920, h: 1080, main: true), display("b", x: 1920, w: 1920, h: 1080)],
                                  in: CGSize(width: 100, height: 100), gap: 0)
        XCTAssertEqual(t.count, 2)
        XCTAssertEqual(t[0].rect.width, 50, accuracy: 0.001)
        XCTAssertEqual(t[0].rect.height, 28.125, accuracy: 0.001)
        XCTAssertEqual(t[0].rect.minY, (100 - 28.125) / 2, accuracy: 0.001)
        XCTAssertEqual(t[1].rect.minX, 50, accuracy: 0.001)
        XCTAssertTrue(t[0].isMain)
        XCTAssertFalse(t[1].isMain)
    }

    func testNegativeOriginsAreShiftedIntoView() {
        // a display left of and above the main one has negative coordinates
        let t = LayoutGlyph.tiles([display("main", x: 0, w: 100, h: 100, main: true), display("left", x: -100, y: -50, w: 100, h: 100)],
                                  in: CGSize(width: 200, height: 150), gap: 0)
        XCTAssertEqual(t[1].rect.minX, 0, accuracy: 0.001)
        XCTAssertEqual(t[1].rect.minY, 0, accuracy: 0.001)
        XCTAssertEqual(t[0].rect.minX, 100, accuracy: 0.001)
    }

    func testGapSeparatesTouchingScreens() {
        let t = LayoutGlyph.tiles([display("a", x: 0, w: 100, h: 100), display("b", x: 100, w: 100, h: 100)],
                                  in: CGSize(width: 200, height: 100), gap: 2)
        XCTAssertEqual(t[1].rect.minX - t[0].rect.maxX, 2, accuracy: 0.001)
    }

    func testMirroredDisplaysAreLeftOutAndEmptyInputDrawsNothing() {
        let t = LayoutGlyph.tiles([display("a", x: 0, w: 100, h: 100), display("b", x: 0, w: 100, h: 100, mirrorOf: "a")],
                                  in: CGSize(width: 50, height: 50))
        XCTAssertEqual(t.count, 1)
        XCTAssertTrue(LayoutGlyph.tiles([], in: CGSize(width: 50, height: 50)).isEmpty)
        XCTAssertTrue(LayoutGlyph.tiles([display("a", x: 0, w: 100, h: 100)], in: .zero).isEmpty)
    }
}

final class ByDeskTests: XCTestCase {
    func profile(_ name: String, _ keys: [String]) -> Profile {
        Profile(name: name, displays: keys.map { DisplayConfig(key: $0, name: $0, x: 0, y: 0, width: 1, height: 1, refresh: 60, isMain: false, mirrorOf: nil) })
    }

    func testThisDeskFirstThenOtherDesksEachInSavedOrder() {
        let ps = [profile("home", ["b", "builtin"]), profile("office", ["a", "builtin"]), profile("home2", ["builtin", "b"])]
        let d = AppController.byDesk(ps, connected: ["builtin", "b"])   // order of the connected keys doesn't matter
        XCTAssertEqual(d.here.map(\.name), ["home", "home2"])
        XCTAssertEqual(d.away.map(\.name), ["office"])
    }
}
