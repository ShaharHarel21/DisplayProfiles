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

    enum Edge { case top, center, bottom }

    /// Lines every box up with the neighbour it hangs off, walking out from box `root` (the main display):
    /// boxes side by side line up by `edge`; boxes above or below are centred. Each keeps the side it was on.
    /// A box that would then overlap one already placed moves to the nearest free spot.
    static func autoAlign(_ boxes: [Box], root: Int, edge: Edge) -> [Box] {
        guard boxes.indices.contains(root) else { return boxes }
        var out = boxes, placed = [root], todo = [root]
        while !todo.isEmpty {
            let p = todo.removeFirst()
            for n in boxes.indices where !placed.contains(n) && touches(boxes[p], boxes[n]) {
                let (a, b) = (boxes[p], boxes[n]), parent = out[p]
                var t = out[n]
                if a.maxX == b.x || b.maxX == a.x {          // side by side
                    t.x = a.maxX == b.x ? parent.maxX : parent.x - b.w
                    switch edge {
                    case .top: t.y = parent.y
                    case .center: t.y = parent.y + (parent.h - b.h) / 2
                    case .bottom: t.y = parent.maxY - b.h
                    }
                } else {                                      // above or below
                    t.y = a.maxY == b.y ? parent.maxY : parent.y - b.h
                    t.x = parent.x + (parent.w - b.w) / 2
                }
                let others = placed.map { out[$0] }
                if others.contains(where: { overlaps(t, $0) }), let free = place(others.count, x: t.x, y: t.y,
                                                                               in: others + [t], tolerance: 0) {
                    t = free
                }
                out[n] = t
                placed.append(n); todo.append(n)
            }
        }
        return out
    }

    private static func clamp(_ v: Int, _ lo: Int, _ hi: Int) -> Int { min(max(v, lo), hi) }

    private static func snap(_ v: Int, to targets: [Int], _ tolerance: Int) -> Int {
        targets.filter { abs($0 - v) <= tolerance }.min { abs($0 - v) < abs($1 - v) } ?? v
    }
}
