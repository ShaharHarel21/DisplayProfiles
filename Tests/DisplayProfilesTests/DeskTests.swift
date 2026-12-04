import XCTest
@testable import DisplayProfiles

final class DeskTests: XCTestCase {
    func d(_ key: String, _ x: Int, _ y: Int, _ w: Int, _ h: Int, mm: (Double, Double)?, main: Bool = false) -> DisplayConfig {
        DisplayConfig(key: key, name: key, x: x, y: y, width: w, height: h, refresh: 60, isMain: main, mirrorOf: nil,
                      mmWidth: mm?.0, mmHeight: mm?.1)
    }

    /// A real desk: 27" 4K in the middle (main), a 27" 4K standing in portrait on the left, a MacBook on the right.
    var desk: [DisplayConfig] {
        [d("main", 0, 0, 2560, 1440, mm: (599, 340), main: true),
         d("portrait", -1440, -560, 1440, 2560, mm: (340, 599)),
         d("macbook", 2560, 469, 1728, 1117, mm: (344, 222))]
    }

    /// Real height on the desk (mm) of the cursor at point height `y` on display `d`.
    func mm(_ y: Double, on d: DisplayConfig) -> Double { d.deskY! + (y - Double(d.y)) * Desk.scale(d)!.y }

    func testTheDrawingGivesTheSameMacOSLayoutBack() {
        let p = Desk.placeFromPoints(desk)
        XCTAssertEqual(Desk.arrange(p).map { [$0.x, $0.y] }, desk.map { [$0.x, $0.y] })
    }

    func testSideBySideDisplaysTouchOnTheDesk() {
        let p = Desk.placeFromPoints(desk)
        XCTAssertEqual(p[2].deskX!, p[0].deskX! + 599, accuracy: 0.001)
        XCTAssertEqual(p[1].deskX!, p[0].deskX! - 340, accuracy: 0.001)
    }

    func testCentresLinedUpOnTheDrawingAreLinedUpForTheCursor() {
        // the user drags each side display until its middle line meets the main display's: centres level on the desk
        var p = Desk.placeFromPoints(desk)
        let mainMid = p[0].deskY! + 340 / 2
        p[1].deskY = mainMid - 599 / 2
        p[2].deskY = mainMid - 222 / 2
        for (key, i) in [("portrait", 1), ("macbook", 2)] {
            let a = Desk.arrange(p, through: key)
            // the cursor leaving the main display at its middle arrives at the other display's middle
            let mid = Double(a[0].y) + 720
            XCTAssertEqual(mm(mid, on: a[i]), mm(mid, on: a[0]), accuracy: 0.3, key)
            XCTAssertEqual(Double(a[i].y) + Double(a[i].height) / 2, mid, accuracy: 1, "\(key): centres level in macOS")
        }
    }

    func testAfterADragTheCursorCrossesAtTheDraggedDisplaysMiddleWithoutAJump() {
        for (key, i) in [("portrait", 1), ("macbook", 2)] {
            for dy in [-120.0, -40, 25, 90] {
                var p = Desk.placeFromPoints(desk)
                p[i].deskY! += dy
                let a = Desk.arrange(p, through: key)
                let mid = Double(a[i].y) + Double(a[i].height) / 2   // the dragged display's middle, in points
                if mid > Double(a[0].y) && mid < Double(a[0].y + a[0].height) {
                    XCTAssertEqual(mm(mid, on: a[i]), mm(mid, on: a[0]), accuracy: 0.3, "\(key) \(dy)")
                }
                XCTAssertEqual(a[i].x, desk[i].x, "\(key) \(dy): still beside the main display")
            }
        }
    }

    func testArrangeAlwaysLeavesAValidLayout() {
        for dy in stride(from: -900.0, through: 900.0, by: 75) {
            var p = Desk.placeFromPoints(desk)
            p[2].deskY! += dy
            p[1].deskY! -= dy
            for through in [nil, "portrait", "macbook"] {
                let boxes = Desk.arrange(p, through: through).map { Arrangement.Box(x: $0.x, y: $0.y, w: $0.width, h: $0.height) }
                XCTAssertTrue(Arrangement.connected(boxes), "dy \(dy)")
                for i in boxes.indices { for j in boxes.indices where i < j {
                    XCTAssertFalse(Arrangement.overlaps(boxes[i], boxes[j]), "dy \(dy)")
                } }
            }
        }
    }

    func testDisplaysAboveAndBelowAreArrangedToo() {
        // a MacBook under a monitor, shifted right on the desk: macOS follows, still touching below it
        var p = Desk.placeFromPoints([d("mon", 0, 0, 2560, 1440, mm: (599, 340), main: true),
                                      d("mac", 400, 1440, 1728, 1117, mm: (344, 222))])
        XCTAssertEqual(p[1].deskY!, 340, accuracy: 0.001)
        p[1].deskX! += 50
        let a = Desk.arrange(p, through: "mac")
        XCTAssertEqual(a[1].y - a[0].y, 1440, "still right below it")
        XCTAssertGreaterThan(a[1].x - a[0].x, 400, "and further right, as on the desk")
    }

    func testWithoutRealSizesNothingChanges() {
        var ds = desk
        ds[2].mmWidth = nil
        XCTAssertFalse(Desk.usable(ds))
        XCTAssertEqual(Desk.placeFromPoints(ds), ds)
        XCTAssertEqual(Desk.arrange(ds), ds)
    }

    func testProfilesFromBeforeTwoPointOhDecodeWithoutRealSizes() throws {
        let json = """
        {"id":"7C9E6679-7425-40DE-944B-E07FC1F90AE7","name":"Office",
         "displays":[{"key":"ext","name":"Dell","x":0,"y":0,"width":2560,"height":1440,"refresh":60,"isMain":true}]}
        """
        let p = try JSONDecoder().decode(Profile.self, from: Data(json.utf8))
        XCTAssertNil(p.displays[0].mmWidth)
        XCTAssertNil(p.displays[0].deskX)
    }
}
