import Foundation

/// The arrangement rules of System Settings → Displays: displays never overlap, a moved display always
/// shares part of an edge with another, and an edge that comes close to another's edge or centre lines up.
enum Arrangement {
    struct Box: Equatable {
        var x: Int, y: Int, w: Int, h: Int
        var maxX: Int { x + w }
        var maxY: Int { y + h }
    }

    static func overlaps(_ a: Box, _ b: Box) -> Bool {
        a.x < b.maxX && b.x < a.maxX && a.y < b.maxY && b.y < a.maxY
    }

    /// The boxes share a length of edge; meeting at a corner only does not count.
    static func touches(_ a: Box, _ b: Box) -> Bool {
        let side = (a.maxX == b.x || b.maxX == a.x) && min(a.maxY, b.maxY) > max(a.y, b.y)
        let topBottom = (a.maxY == b.y || b.maxY == a.y) && min(a.maxX, b.maxX) > max(a.x, b.x)
        return side || topBottom
    }

    /// Every box can be reached from the first through shared edges.
    static func connected(_ boxes: [Box]) -> Bool {
        guard !boxes.isEmpty else { return true }
        var seen: Set<Int> = [0], todo = [0]
        while let i = todo.popLast() {
            for j in boxes.indices where !seen.contains(j) && touches(boxes[i], boxes[j]) {
                seen.insert(j); todo.append(j)
            }
        }
        return seen.count == boxes.count
    }

    /// Where box `i` lands when dragged so its top-left is at (`x`, `y`): the nearest spot that touches
    /// another box and overlaps none, preferring spots that keep every box connected. Within `tolerance`
    /// of another box's top, bottom, left, right or centre, the edge lines up with it.
    /// Nil when there is nothing to attach to (a single display).
    static func place(_ i: Int, x px: Int, y py: Int, in boxes: [Box], tolerance: Int) -> Box? {
        let (w, h) = (boxes[i].w, boxes[i].h)
        var spots: [Box] = []
        for (j, o) in boxes.enumerated() where j != i {
            // beside o, sliding up and down with at least 1 point of shared edge
            let y = snap(clamp(py, o.y - h + 1, o.maxY - 1), to: [o.y, o.maxY - h, o.y + (o.h - h) / 2], tolerance)
            spots.append(Box(x: o.maxX, y: y, w: w, h: h))
            spots.append(Box(x: o.x - w, y: y, w: w, h: h))
            // above or below o, sliding left and right
            let x = snap(clamp(px, o.x - w + 1, o.maxX - 1), to: [o.x, o.maxX - w, o.x + (o.w - w) / 2], tolerance)
            spots.append(Box(x: x, y: o.maxY, w: w, h: h))
            spots.append(Box(x: x, y: o.y - h, w: w, h: h))
        }
        let free = spots.filter { s in !boxes.indices.contains { $0 != i && overlaps(s, boxes[$0]) } }
        let joined = free.filter { s in var all = boxes; all[i] = s; return connected(all) }
        let distance = { (b: Box) in (b.x - px) * (b.x - px) + (b.y - py) * (b.y - py) }
        return (joined.isEmpty ? free : joined).min { distance($0) < distance($1) }
    }

    /// Box `i` moved by (`dx`, `dy`), if it then overlaps nothing and still shares an edge with another
    /// box; nil otherwise. The alignment guide uses it, so a nudge only slides a display along an edge.
    static func nudge(_ i: Int, dx: Int, dy: Int, in boxes: [Box]) -> Box? {
        var b = boxes[i]; b.x += dx; b.y += dy
        let others = boxes.indices.filter { $0 != i }
        guard !others.contains(where: { overlaps(b, boxes[$0]) }),
              others.contains(where: { touches(b, boxes[$0]) }) else { return nil }
        return b
    }

    /// Box `i` moved by (`dx`, `dy`) once per step, up to `steps` times, stopping before the first step that
    /// `nudge` refuses; nil when even the first step is refused.
    static func slide(_ i: Int, dx: Int, dy: Int, steps: Int, in boxes: [Box]) -> Box? {
        var all = boxes, moved: Box?
        for _ in 0..<max(steps, 0) {
            guard let b = nudge(i, dx: dx, dy: dy, in: all) else { break }
            all[i] = b; moved = b
        }
        return moved
    }

    /// A straight piece of guide line, in the same coordinates as the boxes.
    struct Segment: Equatable { var x1: Int, y1: Int, x2: Int, y2: Int }

    /// The guide for a layout: it centres on the hub (the box touching the most others; on a tie `main`, then
    /// the larger). A horizontal line crosses the hub's middle and runs on through the boxes beside it; a
    /// vertical line runs from the hub's middle through each box above or below it. A neighbour that does not
    /// reach the hub's middle line gets its line through the middle of the edge they share, joined to the centre.
    static func guide(_ boxes: [Box], main: Int) -> (hub: Int, segments: [Segment]) {
        guard !boxes.isEmpty else { return (0, []) }
        let degree = boxes.indices.map { i in boxes.indices.filter { $0 != i && touches(boxes[i], boxes[$0]) }.count }
        let hub = boxes.indices.max { a, b in
            (degree[a], a == main ? 1 : 0, boxes[a].w * boxes[a].h) < (degree[b], b == main ? 1 : 0, boxes[b].w * boxes[b].h)
        }!
        let h = boxes[hub], cx = h.x + h.w / 2, cy = h.y + h.h / 2
        var left = h.x, right = h.maxX, out: [Segment] = []
        for (i, n) in boxes.enumerated() where i != hub && touches(h, n) {
            if n.maxX == h.x || h.maxX == n.x {                      // beside the hub
                let lo = max(n.y, h.y), hi = min(n.maxY, h.maxY)
                let far = n.maxX == h.x ? n.x : n.maxX
                if lo < cy && cy < hi {
                    left = min(left, far); right = max(right, far)
                } else {                                              // off the middle line: its own, joined
                    let y = (lo + hi) / 2
                    out.append(Segment(x1: far, y1: y, x2: cx, y2: y))
                    out.append(Segment(x1: cx, y1: cy, x2: cx, y2: y))
                }
            } else {                                                  // above or below the hub
                let lo = max(n.x, h.x), hi = min(n.maxX, h.maxX)
                let x = lo < cx && cx < hi ? cx : (lo + hi) / 2
                out.append(Segment(x1: x, y1: cy, x2: x, y2: n.maxY == h.y ? n.y : n.maxY))
            }
        }
        out.insert(Segment(x1: left, y1: cy, x2: right, y2: cy), at: 0)
        return (hub, out)
    }

    /// A line through the middle of each box: across it when another box sits beside it, down it when one sits above
    /// or below. Where two boxes' lines meet at their shared edge, their centres line up. `slack`: how far apart two
    /// edges may be and still count as touching.
    static func middleLines(_ boxes: [Box], slack: Int = 0) -> [Segment] {
        var out: [Segment] = []
        for (i, b) in boxes.enumerated() {
            let others = boxes.indices.filter { $0 != i }.map { boxes[$0] }
            let beside = others.contains { o in
                (abs(o.x - b.maxX) <= slack || abs(b.x - o.maxX) <= slack) && min(o.maxY, b.maxY) > max(o.y, b.y)
            }
            let stacked = others.contains { o in
                (abs(o.y - b.maxY) <= slack || abs(b.y - o.maxY) <= slack) && min(o.maxX, b.maxX) > max(o.x, b.x)
            }
            if beside { out.append(Segment(x1: b.x, y1: b.y + b.h / 2, x2: b.maxX, y2: b.y + b.h / 2)) }
            if stacked { out.append(Segment(x1: b.x + b.w / 2, y1: b.y, x2: b.x + b.w / 2, y2: b.maxY)) }
        }
        return out
    }

    private static func clamp(_ v: Int, _ lo: Int, _ hi: Int) -> Int { min(max(v, lo), hi) }

    private static func snap(_ v: Int, to targets: [Int], _ tolerance: Int) -> Int {
        targets.filter { abs($0 - v) <= tolerance }.min { abs($0 - v) < abs($1 - v) } ?? v
    }
}
