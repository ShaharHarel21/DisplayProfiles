import AppKit

/// Guide lines on the real screens, driven by the profile editor. While they are on, every change in the editor
/// moves the real screens at once (for this login session) and the line follows: one green line across the
/// middle of the longest edge the selected display shares (horizontal for side by side, vertical for stacked),
/// drawn on those two screens only and fixed to the one not being edited, so on the edited display it shows how
/// far it moved. When the line runs straight across the bezel, the screens line up physically. Saving keeps the layout; stopping without saving
/// puts the screens back as they were.
final class GuidePreview {
    private static var current: GuidePreview?

    private var before: [DisplayConfig]
    private var applied: [DisplayConfig] = []
    private var profile: Profile
    private var selected: String?
    private var windows: [CGDirectDisplayID: GuideWindow] = [:]
    private var screenObserver: NSObjectProtocol?
    /// The one guide: the pair of displays it crosses, the one it is fixed to, whether the line is horizontal,
    /// and its distance from that display's top (horizontal) or left edge (vertical).
    private var guide: (pair: [String], anchor: String, horizontal: Bool, offset: Int)?

    /// True when every display of `p` is connected now, so its layout can be shown on the real screens.
    static func canShow(_ p: Profile) -> Bool {
        p.displays.count > 1 && Set(p.matchKeys) == Set(DisplayManager.currentKeys())
    }

    static var isOn: Bool { current != nil }

    static func start(_ p: Profile, selected: String?) {
        current?.stop(keep: false)
        let g = GuidePreview(p)
        current = g
        g.update(p, selected: selected)
    }

    /// Shows `p` on the real screens and moves the lines to match. Call it on every edit.
    static func update(_ p: Profile, selected: String?) { current?.update(p, selected: selected) }

    /// The shown layout was saved: stopping later keeps it.
    static func saved() { current?.before = DisplayManager.captureCurrent() }

    static func stop() { current?.stop(keep: false) }

    private init(_ p: Profile) {
        profile = p
        before = DisplayManager.captureCurrent()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.rebuildWindows()   // a reconfiguration moves the screens: put each window back over its screen
        }
        rebuildWindows()
    }

    private func update(_ p: Profile, selected: String?) {
        profile = p; self.selected = selected
        if p.displays != applied { DisplayManager.applyOrigins(p.displays); applied = p.displays }
        updateGuides()
        rebuildWindows()
    }

    /// Picks the longest edge the selected display shares (any display's, with none selected) and keeps the
    /// line where it is while it stays on that edge.
    private func updateGuides() {
        let free = profile.displays.filter { $0.mirrorOf == nil }
        let box = { (d: DisplayConfig) in Arrangement.Box(x: d.x, y: d.y, w: d.width, h: d.height) }
        var best: (pair: [String], anchor: String, horizontal: Bool, lo: Int, hi: Int)?
        for (i, a) in free.enumerated() {
            for b in free[(i + 1)...] where Arrangement.touches(box(a), box(b)) {
                if let k = selected, a.key != k, b.key != k { continue }
                let (pa, pb) = (box(a), box(b))
                let horizontal = pa.maxX == pb.x || pb.maxX == pa.x
                let anchor = b.key == selected ? a : b      // fixed to the display that is not being edited
                let pAnchor = box(anchor)
                // the shared stretch of edge, measured from the anchor's top or left
                let lo = horizontal ? max(pa.y, pb.y) - pAnchor.y : max(pa.x, pb.x) - pAnchor.x
                let hi = horizontal ? min(pa.maxY, pb.maxY) - pAnchor.y : min(pa.maxX, pb.maxX) - pAnchor.x
                if best == nil || hi - lo > best!.hi - best!.lo { best = ([a.key, b.key], anchor.key, horizontal, lo, hi) }
            }
        }
        guard let b = best else { guide = nil; return }
        if let g = guide, g.pair == b.pair, g.anchor == b.anchor, g.horizontal == b.horizontal, g.offset > b.lo, g.offset < b.hi {
            return                                          // still on the shared edge: the line stays still
        }
        guide = (b.pair, b.anchor, b.horizontal, (b.lo + b.hi) / 2)
    }

    private static func screenID(_ s: NSScreen) -> CGDirectDisplayID? {
        (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    private func rebuildWindows() {
        var seen = Set<CGDirectDisplayID>()
        for screen in NSScreen.screens {
            guard let id = Self.screenID(screen) else { continue }
            seen.insert(id)
            let w = windows[id] ?? GuideWindow()
            w.setFrame(screen.frame, display: true)
            w.orderFrontRegardless()
            windows[id] = w
        }
        for (id, w) in windows where !seen.contains(id) { w.close(); windows[id] = nil }
        // place each line on its anchor's screen as it is now (screen coordinates: y grows upward)
        let ids = Dictionary(DisplayManager.keys().map { ($0.1, $0.0) }, uniquingKeysWith: { a, _ in a })
        let frame = { (key: String) in ids[key].flatMap { id in NSScreen.screens.first { Self.screenID($0) == id }?.frame } }
        var line: (horizontal: Bool, at: CGFloat)?
        if let g = guide, let f = frame(g.anchor) {
            line = (g.horizontal, g.horizontal ? f.maxY - CGFloat(g.offset) : f.minX + CGFloat(g.offset))
        }
        let onPair = Set((guide?.pair ?? []).compactMap { ids[$0] })   // drawn on the two screens it crosses
        let selectedID = selected.flatMap { ids[$0] }
        for (id, w) in windows {
            w.guide.line = onPair.contains(id) ? line : nil
            w.guide.isSelected = id == selectedID
            w.guide.needsDisplay = true
        }
    }

    private func stop(keep: Bool) {
        if let o = screenObserver { NotificationCenter.default.removeObserver(o) }
        windows.values.forEach { $0.close() }
        windows = [:]
        if !keep { DisplayManager.applyOrigins(before) }
        GuidePreview.current = nil
    }
}

/// A clear, click-through window over one screen that draws the guide lines. It never takes the keyboard,
/// so the editor keeps it.
private final class GuideWindow: NSWindow {
    let guide = GuideView()
    init() {
        super.init(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false; backgroundColor = .clear; hasShadow = false
        level = .screenSaver; ignoresMouseEvents = true; isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        contentView = guide
    }
}

private final class GuideView: NSView {
    var line: (horizontal: Bool, at: CGFloat)?   // global screen coordinates
    var isSelected = false

    override func draw(_ dirtyRect: NSRect) {
        guard let frame = window?.frame else { return }
        if isSelected {   // a frame round the display being edited
            NSColor.systemGreen.withAlphaComponent(0.8).setStroke()
            let edge = NSBezierPath(rect: bounds.insetBy(dx: 3, dy: 3)); edge.lineWidth = 6; edge.stroke()
        }
        guard let line else { return }
        let l = NSBezierPath()
        if line.horizontal {
            let y = line.at - frame.minY
            l.move(to: NSPoint(x: 0, y: y)); l.line(to: NSPoint(x: bounds.width, y: y))
        } else {
            let x = line.at - frame.minX
            l.move(to: NSPoint(x: x, y: 0)); l.line(to: NSPoint(x: x, y: bounds.height))
        }
        for (color, width) in [(NSColor.black.withAlphaComponent(0.6), 3.0), (NSColor.systemGreen, 1.0)] {
            color.setStroke(); l.lineWidth = width; l.stroke()   // a dark halo, readable on any wallpaper
        }
    }
}
