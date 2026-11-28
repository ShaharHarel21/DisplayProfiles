import AppKit

/// "Align with guide lines": a line across the middle of every edge the selected display shares with a
/// neighbour (horizontal for side by side, vertical for stacked), fixed to the neighbour, while the arrow keys
/// nudge the selected display a point at a time (Shift: 10), applied live. When each line runs straight across
/// the bezel, the screens line up physically and the pointer crosses without a jump.
/// Return keeps the new position in the profile, Esc puts the screens back as they were.
final class AlignmentHelper {
    private static var current: AlignmentHelper?

    private var profile: Profile
    private let key: String
    private let before: [DisplayConfig]
    private let done: (Profile?) -> Void
    private var windows: [CGDirectDisplayID: GuideWindow] = [:]
    /// One guide per neighbour: its key, whether the line is horizontal, and the line's distance from the
    /// neighbour's top (horizontal) or left edge (vertical), in points. Fixed for the whole session.
    private var guides: [(key: String, horizontal: Bool, offset: CGFloat)] = []
    private var keyMonitor: Any?
    private var screenObserver: NSObjectProtocol?

    /// True when every display of `p` is connected now, so its layout can be shown on the real screens.
    static func canAlign(_ p: Profile) -> Bool {
        p.displays.count > 1 && Set(p.matchKeys) == Set(DisplayManager.currentKeys())
    }

    static func start(_ p: Profile, moving key: String, done: @escaping (Profile?) -> Void) {
        current?.finish(keep: false)
        let h = AlignmentHelper(p, key, done)
        current = h
        h.begin()
    }

    private init(_ p: Profile, _ key: String, _ done: @escaping (Profile?) -> Void) {
        profile = p; self.key = key; self.done = done
        before = DisplayManager.captureCurrent()
        let box = { (d: DisplayConfig) in Arrangement.Box(x: d.x, y: d.y, w: d.width, h: d.height) }
        guard let m = p.displays.first(where: { $0.key == key }).map(box) else { return }
        for n in p.displays where n.key != key && n.mirrorOf == nil && Arrangement.touches(m, box(n)) {
            let b = box(n)
            if m.maxX == b.x || b.maxX == m.x {      // side by side: middle of the shared height
                guides.append((n.key, true, CGFloat(max(m.y, b.y) + min(m.maxY, b.maxY)) / 2 - CGFloat(b.y)))
            } else {                                  // stacked: middle of the shared width
                guides.append((n.key, false, CGFloat(max(m.x, b.x) + min(m.maxX, b.maxX)) / 2 - CGFloat(b.x)))
            }
        }
    }

    private func begin() {
        DisplayManager.applyOrigins(profile.displays)
        rebuildWindows()
        // a reconfiguration moves the screens: put each guide window back over its screen
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.rebuildWindows()
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            (self?.handle(e) ?? false) ? nil : e
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    private var movingID: CGDirectDisplayID? { DisplayManager.keys().first { $0.1 == key }?.0 }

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
        let name = profile.displays.first { $0.key == key }?.name ?? ""
        for (id, w) in windows {
            w.guide.isMoving = id == movingID
            w.guide.card = id == movingID ? L.t("Moving %@", name) : nil
        }
        (movingID.flatMap { windows[$0] } ?? windows.values.first)?.makeKey()
        redraw()
    }

    /// Places each guide on its neighbour's screen as it is now (screen coordinates: y grows upward).
    private func redraw() {
        let ids = Dictionary(DisplayManager.keys().map { ($0.1, $0.0) }, uniquingKeysWith: { a, _ in a })
        var h: [CGFloat] = [], v: [CGFloat] = []
        for g in guides {
            guard let id = ids[g.key], let f = NSScreen.screens.first(where: { Self.screenID($0) == id })?.frame else { continue }
            if g.horizontal { h.append(f.maxY - g.offset) } else { v.append(f.minX + g.offset) }
        }
        for w in windows.values { w.guide.horizontal = h; w.guide.vertical = v; w.guide.needsDisplay = true }
    }

    /// Arrow keys nudge (only along a shared edge), Return keeps, Esc cancels. Other keys pass through.
    private func handle(_ e: NSEvent) -> Bool {
        let step = e.modifierFlags.contains(.shift) ? 10 : 1
        switch e.keyCode {
        case 126: nudge(0, -step)            // up: CG y grows downward
        case 125: nudge(0, step)
        case 123: nudge(-step, 0)
        case 124: nudge(step, 0)
        case 36, 76: finish(keep: true)
        case 53: finish(keep: false)
        default: return false
        }
        return true
    }

    private func nudge(_ dx: Int, _ dy: Int) {
        let free = profile.displays.filter { $0.mirrorOf == nil }
        guard let i = free.firstIndex(where: { $0.key == key }) else { return }
        let boxes = free.map { Arrangement.Box(x: $0.x, y: $0.y, w: $0.width, h: $0.height) }
        guard let b = Arrangement.nudge(i, dx: dx, dy: dy, in: boxes),
              let j = profile.displays.firstIndex(where: { $0.key == key }) else { NSSound.beep(); return }
        profile.displays[j].x = b.x
        profile.displays[j].y = b.y
        DisplayManager.applyOrigins(profile.displays)
    }

    private func finish(keep: Bool) {
        if let m = keyMonitor { NSEvent.removeMonitor(m) }
        if let o = screenObserver { NotificationCenter.default.removeObserver(o) }
        windows.values.forEach { $0.close() }
        windows = [:]
        if !keep { DisplayManager.applyOrigins(before) }
        AlignmentHelper.current = nil
        done(keep ? profile : nil)
    }
}

/// A clear, click-through window over one screen that draws the guide lines.
private final class GuideWindow: NSWindow {
    let guide = GuideView()
    init() {
        super.init(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false; backgroundColor = .clear; hasShadow = false
        level = .screenSaver; ignoresMouseEvents = true; isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        contentView = guide
    }
    override var canBecomeKey: Bool { true }   // borderless windows refuse key status by default
}

private final class GuideView: NSView {
    var horizontal: [CGFloat] = []      // guide positions, global screen coordinates
    var vertical: [CGFloat] = []
    var isMoving = false
    var card: String?

    override func draw(_ dirtyRect: NSRect) {
        guard let frame = window?.frame else { return }
        if isMoving {   // a frame round the display the arrow keys move
            NSColor.systemGreen.withAlphaComponent(0.8).setStroke()
            let edge = NSBezierPath(rect: bounds.insetBy(dx: 3, dy: 3)); edge.lineWidth = 6; edge.stroke()
        }
        // a 1 pt line with a dark halo, readable on any wallpaper
        for (color, width) in [(NSColor.black.withAlphaComponent(0.6), 3.0), (NSColor.systemGreen, 1.0)] {
            color.setStroke()
            for gy in horizontal {
                let y = gy - frame.minY, l = NSBezierPath(); l.lineWidth = width
                l.move(to: NSPoint(x: 0, y: y)); l.line(to: NSPoint(x: bounds.width, y: y)); l.stroke()
            }
            for gx in vertical {
                let x = gx - frame.minX, l = NSBezierPath(); l.lineWidth = width
                l.move(to: NSPoint(x: x, y: 0)); l.line(to: NSPoint(x: x, y: bounds.height)); l.stroke()
            }
        }
        guard let card else { return }
        let text = card + "\n" + L.t("Arrow keys move it 1 pt, Shift 10 pt. Return keeps, Esc cancels.") + "\n"
            + L.t("Nudge until the green line runs straight across the seam.")
        let para = NSMutableParagraphStyle(); para.alignment = .center; para.lineSpacing = 4
        let s = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 15, weight: .medium), .foregroundColor: NSColor.white, .paragraphStyle: para])
        let size = s.boundingRect(with: NSSize(width: 560, height: 200), options: .usesLineFragmentOrigin).size
        let box = NSRect(x: (bounds.width - size.width) / 2 - 20, y: 60, width: size.width + 40, height: size.height + 28)
        NSColor.black.withAlphaComponent(0.78).setFill()
        NSBezierPath(roundedRect: box, xRadius: 12, yRadius: 12).fill()
        s.draw(with: box.insetBy(dx: 20, dy: 14), options: .usesLineFragmentOrigin)
    }
}
