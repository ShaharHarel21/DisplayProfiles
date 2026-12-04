import Foundation

/// The real-size desk drawing.
///
/// macOS places screens in points, and a point is a different real size on each screen (0.2 mm on a MacBook,
/// 0.24 mm on a 27" 4K). So a layout that lines up in points can make the cursor jump up or down at a bezel.
/// In the editor the displays are drawn at their real size (`mmWidth` × `mmHeight`) where they sit on the desk
/// (`deskX`, `deskY`); `arrange` sets the macOS arrangement from that drawing, so the cursor crosses each edge at
/// the same real height as on the desk.
enum Desk {
    struct Rect: Equatable {
        var x: Double, y: Double, w: Double, h: Double
        var maxX: Double { x + w }
        var maxY: Double { y + h }
        var midX: Double { x + w / 2 }
        var midY: Double { y + h / 2 }
    }

    /// Millimetres per point, across and down; nil when the real size is unknown.
    static func scale(_ d: DisplayConfig) -> (x: Double, y: Double)? {
        guard let mw = d.mmWidth, let mh = d.mmHeight, mw > 0, mh > 0, d.width > 0, d.height > 0 else { return nil }
        return (mw / Double(d.width), mh / Double(d.height))
    }

    /// True when every display that isn't mirroring another has a real size, and there are two or more.
    static func usable(_ ds: [DisplayConfig]) -> Bool {
        let free = ds.filter { $0.mirrorOf == nil }
        return free.count > 1 && free.allSatisfy { scale($0) != nil }
    }

    static func pointRect(_ d: DisplayConfig) -> Rect {
        Rect(x: Double(d.x), y: Double(d.y), w: Double(d.width), h: Double(d.height))
    }

    static func deskRect(_ d: DisplayConfig) -> Rect? {
        guard let x = d.deskX, let y = d.deskY, let w = d.mmWidth, let h = d.mmHeight else { return nil }
        return Rect(x: x, y: y, w: w, h: h)
    }

    /// A desk rectangle in tenths of a millimetre, so the editor's snapping rules (`Arrangement`) work on it.
    static func box(_ r: Rect) -> Arrangement.Box {
        Arrangement.Box(x: Int((r.x * 10).rounded()), y: Int((r.y * 10).rounded()), w: Int((r.w * 10).rounded()), h: Int((r.h * 10).rounded()))
    }

    /// `b` beside `a` (true) or above or below it (false), and how far apart they are (negative: overlapping).
    static func relation(_ a: Rect, _ b: Rect) -> (side: Bool, gap: Double) {
        let gx = abs(a.midX - b.midX) - (a.w + b.w) / 2, gy = abs(a.midY - b.midY) - (a.h + b.h) / 2
        return (gx >= gy, max(gx, gy))
    }

    /// Placing order from the hub: each display hangs off the placed display nearest to it.
    static func tree(_ rects: [Rect], hub: Int) -> [(child: Int, parent: Int)] {
        var placed = [hub], left = rects.indices.filter { $0 != hub }, out: [(child: Int, parent: Int)] = []
        while !left.isEmpty {
            var best = (child: left[0], parent: hub, gap: Double.infinity)
            for c in left { for p in placed {
                let g = relation(rects[p], rects[c]).gap
                if g < best.gap { best = (c, p, g) }
            } }
            out.append((best.child, best.parent)); placed.append(best.child); left.removeAll { $0 == best.child }
        }
        return out
    }

    /// Where the cursor crosses from one display to the other along one axis: on the hub's line when it runs
    /// through both, else halfway along the stretch they share.
    static func crossing(_ line: Double, _ a0: Double, _ a1: Double, _ b0: Double, _ b1: Double) -> Double {
        let lo = max(a0, b0), hi = min(a1, b1)
        return lo < line && line < hi ? line : (lo + hi) / 2
    }

    private static func hub(_ boxes: [Arrangement.Box], _ free: [DisplayConfig]) -> Int {
        Arrangement.guide(boxes, main: free.firstIndex(where: \.isMain) ?? 0).hub
    }

    /// Fills `deskX`/`deskY` from the macOS arrangement, placing the displays where the cursor would cross every
    /// edge without a jump along the guide line: the starting desk drawing for a profile that has none yet.
    /// Unchanged when a real size is missing.
    static func placeFromPoints(_ ds: [DisplayConfig]) -> [DisplayConfig] {
        guard usable(ds) else { return ds }
        let idx = ds.indices.filter { ds[$0].mirrorOf == nil }
        let free = idx.map { ds[$0] }, pts = free.map(pointRect)
        let h = hub(free.map { Arrangement.Box(x: $0.x, y: $0.y, w: $0.width, h: $0.height) }, free)
        var desk: [Int: Rect] = [h: Rect(x: 0, y: 0, w: free[h].mmWidth!, h: free[h].mmHeight!)]
        for (c, p) in tree(pts, hub: h) {
            let P = pts[p], C = pts[c], dp = desk[p]!, sp = scale(free[p])!, sc = scale(free[c])!
            let w = free[c].mmWidth!, hh = free[c].mmHeight!
            if relation(P, C).side {
                let yc = crossing(pts[h].midY, P.y, P.maxY, C.y, C.maxY)
                let y = dp.y + (yc - P.y) * sp.y - (yc - C.y) * sc.y
                desk[c] = Rect(x: C.midX >= P.midX ? dp.maxX : dp.x - w, y: y, w: w, h: hh)
            } else {
                let xc = crossing(pts[h].midX, P.x, P.maxX, C.x, C.maxX)
                let x = dp.x + (xc - P.x) * sp.x - (xc - C.x) * sc.x
                desk[c] = Rect(x: x, y: C.midY >= P.midY ? dp.maxY : dp.y - hh, w: w, h: hh)
            }
        }
        var out = ds
        for (i, j) in idx.enumerated() { out[j].deskX = desk[i]!.x; out[j].deskY = desk[i]!.y }
        return out
    }

    /// Sets each display's macOS points from the desk drawing: `through` (the display being dragged, else the middle
    /// one) keeps its points, and every other display is put beside, above or below the one it hangs off so the cursor
    /// crosses their shared edge at the same real height along the line through `through`'s middle (or the same real
    /// position, above and below). Always a valid macOS layout: displays touch and never overlap.
    /// Unchanged when a real size or a desk place is missing.
    static func arrange(_ ds: [DisplayConfig], through: String? = nil) -> [DisplayConfig] {
        let idx = ds.indices.filter { ds[$0].mirrorOf == nil }
        guard usable(ds), idx.allSatisfy({ ds[$0].deskX != nil && ds[$0].deskY != nil }) else { return ds }
        let free = idx.map { ds[$0] }, rs = free.compactMap(deskRect)
        let h = through.flatMap { k in free.firstIndex { $0.key == k } } ?? hub(rs.map(box), free)
        var pts: [Int: Rect] = [h: pointRect(free[h])]
        for (c, p) in tree(rs, hub: h) {
            let P = rs[p], C = rs[c], pp = pts[p]!, sp = scale(free[p])!, sc = scale(free[c])!
            let w = Double(free[c].width), hh = Double(free[c].height)
            if relation(P, C).side {
                let mm = crossing(rs[h].midY, P.y, P.maxY, C.y, C.maxY)
                let y = pp.y + (mm - P.y) / sp.y - (mm - C.y) / sc.y
                pts[c] = Rect(x: C.midX >= P.midX ? pp.maxX : pp.x - w, y: min(max(y, pp.y - hh + 1), pp.maxY - 1), w: w, h: hh)
            } else {
                let mm = crossing(rs[h].midX, P.x, P.maxX, C.x, C.maxX)
                let x = pp.x + (mm - P.x) / sp.x - (mm - C.x) / sc.x
                pts[c] = Rect(x: min(max(x, pp.x - w + 1), pp.maxX - 1), y: C.midY >= P.midY ? pp.maxY : pp.y - hh, w: w, h: hh)
            }
        }
        var boxes = free.indices.map { i in
            Arrangement.Box(x: Int(pts[i]!.x.rounded()), y: Int(pts[i]!.y.rounded()), w: free[i].width, h: free[i].height)
        }
        // a display that hangs off another can still land on a third: move it to the nearest free spot
        for (c, _) in tree(rs, hub: h) where boxes.indices.contains(where: { $0 != c && Arrangement.overlaps(boxes[c], boxes[$0]) }) {
            if let b = Arrangement.place(c, x: boxes[c].x, y: boxes[c].y, in: boxes, tolerance: 0) { boxes[c] = b }
        }
        var out = ds
        for (i, j) in idx.enumerated() { out[j].x = boxes[i].x; out[j].y = boxes[i].y }
        return out
    }
}
