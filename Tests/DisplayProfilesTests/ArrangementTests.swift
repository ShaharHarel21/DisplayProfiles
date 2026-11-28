import XCTest
@testable import DisplayProfiles

final class ArrangementTests: XCTestCase {
    typealias Box = Arrangement.Box
    let main = Box(x: 0, y: 0, w: 1728, h: 1117)   // MacBook built-in
    let ext = Box(x: 2000, y: 0, w: 2560, h: 1440)  // 27" monitor

    func testDroppedOnTopOfAnotherLandsBesideIt() {
        // dragged right onto the MacBook: must not overlap it, must share an edge
        let b = Arrangement.place(1, x: 1000, y: 100, in: [main, ext], tolerance: 50)!
        XCTAssertFalse(Arrangement.overlaps(b, main))
        XCTAssertTrue(Arrangement.touches(b, main))
    }

    func testDroppedFarAwayStillAttaches() {
        let b = Arrangement.place(1, x: 9000, y: 7000, in: [main, ext], tolerance: 50)!
        XCTAssertTrue(Arrangement.touches(b, main))
    }

    func testEdgesLineUpWithinTolerance() {
        // right of the MacBook, 30 points below its top: the tops line up
        let b = Arrangement.place(1, x: 1728, y: 30, in: [main, ext], tolerance: 50)!
        XCTAssertEqual(b, Box(x: 1728, y: 0, w: 2560, h: 1440))
        // 30 points off the bottom edge: the bottoms line up
        let c = Arrangement.place(1, x: 1728, y: 1117 - 1440 + 30, in: [main, ext], tolerance: 50)!
        XCTAssertEqual(c.maxY, main.maxY)
    }

    func testOutsideToleranceItSlides() {
        let b = Arrangement.place(1, x: 1728, y: -400, in: [main, ext], tolerance: 50)!
        XCTAssertEqual(b, Box(x: 1728, y: -400, w: 2560, h: 1440))
    }

    func testCornerOnlyIsNotTouching() {
        XCTAssertFalse(Arrangement.touches(main, Box(x: 1728, y: 1117, w: 100, h: 100)))
    }

    func testPrefersSpotsThatKeepEveryDisplayConnected() {
        // left monitor, MacBook, right monitor in a row: moving the MacBook must keep the row joined
        let left = Box(x: -2560, y: 0, w: 2560, h: 1440), right = Box(x: 1728, y: 0, w: 2560, h: 1440)
        let all = [left, main, right]
        let b = Arrangement.place(1, x: 0, y: 2000, in: all, tolerance: 50)!
        var after = all; after[1] = b
        XCTAssertTrue(Arrangement.connected(after))
        XCTAssertFalse(after.indices.contains { j in j != 1 && Arrangement.overlaps(b, after[j]) })
    }

    func testSingleDisplayHasNowhereToGo() {
        XCTAssertNil(Arrangement.place(0, x: 50, y: 50, in: [main], tolerance: 50))
    }

    func testNudgeSlidesAlongTheSharedEdge() {
        let right = Box(x: 1728, y: 0, w: 2560, h: 1440)
        XCTAssertEqual(Arrangement.nudge(1, dx: 0, dy: -1, in: [main, right]), Box(x: 1728, y: -1, w: 2560, h: 1440))
    }

    func testNudgeRefusesOverlapAndGaps() {
        let right = Box(x: 1728, y: 0, w: 2560, h: 1440)
        XCTAssertNil(Arrangement.nudge(1, dx: -1, dy: 0, in: [main, right]))   // into the MacBook
        XCTAssertNil(Arrangement.nudge(1, dx: 1, dy: 0, in: [main, right]))    // a gap opens
    }

    func testAutoAlignSideBySideByEdge() {
        let right = Box(x: 1728, y: -500, w: 2560, h: 1440)
        XCTAssertEqual(Arrangement.autoAlign([main, right], root: 0, edge: .top)[1].y, 0)
        XCTAssertEqual(Arrangement.autoAlign([main, right], root: 0, edge: .bottom)[1].maxY, main.maxY)
        XCTAssertEqual(Arrangement.autoAlign([main, right], root: 0, edge: .center)[1].y, (1117 - 1440) / 2)
        XCTAssertEqual(Arrangement.autoAlign([main, right], root: 0, edge: .top)[1].x, 1728)   // keeps its side
    }

    func testAutoAlignCentresADisplayBelow() {
        let above = Box(x: 300, y: -1440, w: 2560, h: 1440)   // monitor above the MacBook, off centre
        let b = Arrangement.autoAlign([main, above], root: 0, edge: .top)[1]
        XCTAssertEqual(b, Box(x: (1728 - 2560) / 2, y: -1440, w: 2560, h: 1440))
    }

    func testAutoAlignNeverOverlaps() {
        // two monitors stacked on the MacBook's right: both want the MacBook's top
        let upper = Box(x: 1728, y: -900, w: 1600, h: 1000), lower = Box(x: 1728, y: 100, w: 1600, h: 1000)
        let out = Arrangement.autoAlign([main, upper, lower], root: 0, edge: .top)
        for i in out.indices { for j in out.indices where i < j { XCTAssertFalse(Arrangement.overlaps(out[i], out[j])) } }
        XCTAssertTrue(Arrangement.connected(out))
    }
}
