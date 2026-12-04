import AppKit

/// Guide lines on the real screens, driven by the profile editor. While they are on, every change in the editor
/// moves the real screens at once (for this login session) and the guide follows. The guide centres on the middle
/// display (the one touching the most others): a horizontal line crosses its middle and the displays beside it, and
/// a vertical line runs from its middle through each display above or below (a MacBook under a monitor, say), so
/// one connected line reaches every neighbour. Where it runs straight across a bezel, those screens line up
/// physically. Saving keeps the layout; stopping without saving puts the screens back as they were.
final class GuidePreview {
    private static var current: GuidePreview?

    private var before: [DisplayConfig]
    private var applied: [DisplayConfig] = []
    private var profile: Profile
    private var selected: String?
    private var windows: [CGDirectDisplayID: GuideWindow] = [:]
    private var screenObserver: NSObjectProtocol?
    /// The middle display (its key and box) and the guide's pieces, in the profile's coordinates.
    private var hub: (key: String, box: Arrangement.Box)?
    private var segments: [Arrangement.Segment] = []

    /// True when every display of `p` is connected now, so its layout can be shown on the real screens.
    static func canShow(_ p: Profile) -> Bool {
        p.displays.count > 1 && Set(p.matchKeys) == Set(DisplayManager.currentKeys())
    }

    /// True when every display of `p` has the rotation it has now, or this Mac does not turn screens
    /// (Apple silicon: the guide still works, and saved rotation is left untouched). The guide moves
    /// screens but does not turn them, so on Intel it is only shown for a layout whose rotations are already in place.
    static func rotationsMatch(_ p: Profile) -> Bool {
        let live = Dictionary(DisplayManager.keys().map { ($0.1, DisplayManager.rotation(of: $0.0)) }, uniquingKeysWith: { a, _ in a })
        return p.displays.allSatisfy { d in live[d.key].map { DisplayManager.rotationIsCompatible(saved: d.rotation, live: $0) } ?? true }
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

    private func updateGuides() {
        let free = profile.displays.filter { $0.mirrorOf == nil }
        let boxes = free.map { Arrangement.Box(x: $0.x, y: $0.y, w: $0.width, h: $0.height) }
        guard !boxes.isEmpty else { hub = nil; segments = []; return }
        let g = Arrangement.guide(boxes, main: free.firstIndex(where: \.isMain) ?? 0)
        hub = (free[g.hub].key, boxes[g.hub])
        segments = g.segments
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
        // place the guide from the middle display's screen as it is now (screen coordinates: y grows upward)
        let ids = Dictionary(DisplayManager.keys().map { ($0.1, $0.0) }, uniquingKeysWith: { a, _ in a })
        var lines: [(NSPoint, NSPoint)] = []
        if let h = hub, let id = ids[h.key], let f = NSScreen.screens.first(where: { Self.screenID($0) == id })?.frame {
            let pt = { (x: Int, y: Int) in NSPoint(x: f.minX + CGFloat(x - h.box.x), y: f.maxY - CGFloat(y - h.box.y)) }
            lines = segments.map { (pt($0.x1, $0.y1), pt($0.x2, $0.y2)) }
        }
        let selectedID = selected.flatMap { ids[$0] }
        for (id, w) in windows {
            w.guide.lines = lines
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
    var lines: [(NSPoint, NSPoint)] = []      // global screen coordinates
    var isSelected = false

    override func draw(_ dirtyRect: NSRect) {
        guard let frame = window?.frame else { return }
        if isSelected {   // a frame round the display being edited
            NSColor.systemGreen.withAlphaComponent(0.8).setStroke()
            let edge = NSBezierPath(rect: bounds.insetBy(dx: 3, dy: 3)); edge.lineWidth = 6; edge.stroke()
        }
        let l = NSBezierPath()
        for (a, b) in lines {   // each window draws the part of the guide on its screen
            l.move(to: NSPoint(x: a.x - frame.minX, y: a.y - frame.minY))
            l.line(to: NSPoint(x: b.x - frame.minX, y: b.y - frame.minY))
        }
        l.lineCapStyle = .square
        for (color, width) in [(NSColor.black.withAlphaComponent(0.6), 3.0), (NSColor.systemGreen, 1.0)] {
            color.setStroke(); l.lineWidth = width; l.stroke()   // a dark halo, readable on any wallpaper
        }
    }
}
