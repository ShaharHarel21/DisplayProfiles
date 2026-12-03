import SwiftUI
import AppKit
import CoreGraphics

/// The decisions behind "Keep this layout?", apart from any window so they can be tested.
enum KeepRevert {
    static let seconds = 15
    static let defaultsKey = "askToKeep"   // UserDefaults; on unless the user turned it off

    static var enabled: Bool { (UserDefaults.standard.object(forKey: defaultsKey) as? Bool) ?? true }

    /// Ask only after an apply the user did by hand (menu, profiles window), and only when it moved something:
    /// the plug-in auto-apply stays quiet so docking never nags, and re-applying the layout in place needs no undo.
    static func shouldAsk(manual: Bool, enabled: Bool, changed: Bool) -> Bool { manual && enabled && changed }

    /// The old layout can only be put back on the same displays: if one was plugged or unplugged meanwhile,
    /// applying it would skip that display and half-apply the rest.
    static func canRevert(snapshot: [String], current: [String]) -> Bool { snapshot.sorted() == current.sorted() }

    /// True when a display was plugged or unplugged (the key set changed). An apply only moves and rotates
    /// screens, so it leaves the keys alone and is not treated as a plug-in change.
    static func keysChanged(from opened: [String], to current: [String]) -> Bool {
        !canRevert(snapshot: opened, current: current)
    }

    /// The countdown, one tick a second. Returns true on the tick that reaches zero: time to revert.
    struct Countdown: Equatable {
        private(set) var remaining: Int
        init(seconds: Int = KeepRevert.seconds) { remaining = max(0, seconds) }
        var expired: Bool { remaining == 0 }
        mutating func tick() -> Bool {
            guard remaining > 0 else { return false }   // already over: it reverted once, never twice
            remaining -= 1
            return remaining == 0
        }
    }
}

/// The floating "Keep this layout?" panel. One at a time; an answer (or the clock) ends it exactly once.
final class KeepPrompt: ObservableObject {
    static let shared = KeepPrompt()
    @Published private(set) var remaining = KeepRevert.seconds
    private var countdown = KeepRevert.Countdown()
    private var timer: Timer?
    private var panel: NSPanel?
    private var onRevert: (() -> Void)?
    private var openedKeys: [String] = []
    private var profileName = ""
    private var screenObserver: NSObjectProtocol?
    private var previousApp: NSRunningApplication?

    var isShowing: Bool { panel != nil }

    /// Shows the panel; `revert` runs on Revert or when the 15 seconds run out, never on Keep.
    func show(profile: String, revert: @escaping () -> Void) {
        keep()   // an earlier prompt nobody answered counts as kept
        onRevert = revert
        profileName = profile
        openedKeys = DisplayManager.currentKeys()
        countdown = KeepRevert.Countdown(); remaining = countdown.remaining
        let p = KeyablePanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 128),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isFloatingPanel = true; p.level = .statusBar   // above full-screen-less windows, below nothing the user needs
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = NSHostingView(rootView: KeepPromptView(model: self, profile: profile,
                                                                keep: { [weak self] in self?.keep() },
                                                                revert: { [weak self] in self?.revert() }))
        panel = p
        // after the apply: the menu-bar screen now, not a screen remembered from before the layout changed
        placeOnMenuBarScreen()
        // Return and Esc must reach the panel even when another app is frontmost
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front?.isEqual(NSRunningApplication.current) == false ? front : nil
        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)   // .common: keeps counting while a menu is open
        timer = t
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.screensChanged()
        }
    }

    /// The display that has the menu bar after the new layout is in place (the current main display),
    /// never a stale screen from before the apply, so the panel cannot land off-screen.
    static func menuBarScreen() -> NSScreen? {
        let main = CGMainDisplayID()
        return NSScreen.screens.first(where: {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == main
        }) ?? NSScreen.screens.first
    }

    private func placeOnMenuBarScreen() {
        guard let p = panel, let s = Self.menuBarScreen() else { return }
        let f = s.visibleFrame
        // just under the menu bar, on the trailing side of that screen
        p.setFrameOrigin(NSPoint(x: f.maxX - p.frame.width - 12, y: f.maxY - p.frame.height - 8))
    }

    private func screensChanged() {
        guard panel != nil else { return }
        // a plug or unplug changes the key set; the apply's own reconfiguration does not
        if KeepRevert.keysChanged(from: openedKeys, to: DisplayManager.currentKeys()) {
            keep()
            AppController.shared.notify(L.t("Displays changed, keeping this layout"), profileName)
        } else {
            placeOnMenuBarScreen()
        }
    }

    private func tick() {
        let over = countdown.tick()
        remaining = countdown.remaining
        if over { revert() }
    }

    func keep() { finish(revert: false) }
    func revert() { finish(revert: true) }

    private func finish(revert: Bool) {
        timer?.invalidate(); timer = nil
        if let o = screenObserver { NotificationCenter.default.removeObserver(o); screenObserver = nil }
        panel?.orderOut(nil); panel = nil
        let r = onRevert; onRevert = nil   // taken first: a second answer finds nothing to run
        let app = previousApp; previousApp = nil
        if revert { r?() }
        // give the app that was in front before the prompt its focus back
        app?.activate(options: [.activateIgnoringOtherApps])
    }
}

/// A borderless panel can't be key by default, and a non-key panel gets no Return or Esc.
private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private struct KeepPromptView: View {
    @ObservedObject var model: KeepPrompt
    let profile: String
    let keep: () -> Void
    let revert: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L.t("Keep this layout?")).font(.headline)
            Text(L.t("“%@” was applied. Reverting in %d s.", profile, model.remaining))
                .font(.callout).foregroundStyle(.secondary).monospacedDigit()
            ProgressView(value: Double(model.remaining), total: Double(KeepRevert.seconds))
            HStack {
                Button(L.t("Revert"), action: revert).keyboardShortcut(.cancelAction)
                Spacer()
                Button(L.t("Keep"), action: keep).keyboardShortcut(.defaultAction)
            }
        }
        .padding(14)
        .frame(width: 300)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.separator))
        .environment(\.layoutDirection, L.direction)
    }
}
