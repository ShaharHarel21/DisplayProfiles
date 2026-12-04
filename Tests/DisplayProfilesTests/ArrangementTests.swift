import XCTest
@testable import DisplayProfiles

final class ArrangementTests: XCTestCase {
    typealias Box = Arrangement.Box
    typealias Segment = Arrangement.Segment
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

    func testSlideStopsAtObstacle() {
        let left = Box(x: 0, y: 0, w: 100, h: 100)
        let a = Box(x: 100, y: 0, w: 100, h: 100)
        // c sits 4 pt below a's bottom, and a only touches `left` while its top is above left's bottom
        let c = Box(x: 100, y: 104, w: 100, h: 100)
        XCTAssertEqual(Arrangement.slide(1, dx: 0, dy: 1, steps: 10, in: [left, a, c]), Box(x: 100, y: 4, w: 100, h: 100))
        // d touches a right now, so the first step down is blocked
        let d = Box(x: 100, y: 100, w: 100, h: 100)
        XCTAssertNil(Arrangement.slide(1, dx: 0, dy: 1, steps: 10, in: [left, a, d]))
        // free: all 10 steps
        XCTAssertEqual(Arrangement.slide(1, dx: 0, dy: 1, steps: 10, in: [left, a]), Box(x: 100, y: 10, w: 100, h: 100))
    }

    func testNudgeRefusesOverlapAndGaps() {
        let right = Box(x: 1728, y: 0, w: 2560, h: 1440)
        XCTAssertNil(Arrangement.nudge(1, dx: -1, dy: 0, in: [main, right]))   // into the MacBook
        XCTAssertNil(Arrangement.nudge(1, dx: 1, dy: 0, in: [main, right]))    // a gap opens
    }

    func testGuideTurnsAtTheMiddleDisplay() {
        // portrait monitor on the left, 27" in the middle, MacBook under the middle one
        let left = Box(x: -1440, y: -700, w: 1440, h: 2560), mid = Box(x: 0, y: 0, w: 2560, h: 1440)
        let mac = Box(x: 416, y: 1440, w: 1728, h: 1117)
        let g = Arrangement.guide([left, mid, mac], main: 2)
        XCTAssertEqual(g.hub, 1)                                                       // the middle one
        XCTAssertEqual(g.segments[0], Segment(x1: -1440, y1: 720, x2: 2560, y2: 720))  // across left and middle
        XCTAssertEqual(g.segments[1], Segment(x1: 1280, y1: 720, x2: 1280, y2: 2557))  // down through the MacBook
    }

    func testGuideJoinsANeighbourOffTheMiddleLine() {
        let mid = Box(x: 0, y: 0, w: 2560, h: 1440), low = Box(x: 2560, y: 1000, w: 1000, h: 800)
        let g = Arrangement.guide([mid, low], main: 0)
        XCTAssertEqual(g.segments[0], Segment(x1: 0, y1: 720, x2: 2560, y2: 720))
        XCTAssertTrue(g.segments.contains(Segment(x1: 3560, y1: 1220, x2: 1280, y2: 1220)))  // through the shared edge
        XCTAssertTrue(g.segments.contains(Segment(x1: 1280, y1: 720, x2: 1280, y2: 1220)))   // joined to the centre
    }

    func testMiddleLinesGoThroughEachDisplaysOwnMiddle() {
        let tall = Arrangement.Box(x: 0, y: 0, w: 100, h: 300), wide = Arrangement.Box(x: 100, y: 50, w: 200, h: 100)
        let lines = Arrangement.middleLines([tall, wide])
        XCTAssertEqual(lines, [Arrangement.Segment(x1: 0, y1: 150, x2: 100, y2: 150),
                               Arrangement.Segment(x1: 100, y1: 100, x2: 300, y2: 100)])
    }

    func testMiddleLinesMeetWhenCentresLineUp() {
        let tall = Arrangement.Box(x: 0, y: 0, w: 100, h: 300), wide = Arrangement.Box(x: 100, y: 100, w: 200, h: 100)
        let lines = Arrangement.middleLines([tall, wide])
        XCTAssertEqual(lines[0].y1, lines[1].y1)
    }

    func testMiddleLinesGoDownForDisplaysAboveAndBelow() {
        let top = Arrangement.Box(x: 0, y: 0, w: 200, h: 100), below = Arrangement.Box(x: 50, y: 100, w: 100, h: 80)
        XCTAssertEqual(Arrangement.middleLines([top, below]), [Arrangement.Segment(x1: 100, y1: 0, x2: 100, y2: 100),
                                                              Arrangement.Segment(x1: 100, y1: 100, x2: 100, y2: 180)])
        // a gap within the slack still counts as touching; a single display gets no line
        XCTAssertEqual(Arrangement.middleLines([top, Arrangement.Box(x: 50, y: 102, w: 100, h: 80)], slack: 2).count, 2)
        XCTAssertTrue(Arrangement.middleLines([top]).isEmpty)
    }
}
