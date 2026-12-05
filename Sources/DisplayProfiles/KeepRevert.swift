import SwiftUI
import AppKit
import CoreGraphics

/// The decisions behind "Keep this layout?", apart from any window so they can be tested.
enum KeepRevert {
    static let seconds = 15
    static let defaultsKey = "askToKeep"   // UserDefaults; on until "Don't show again"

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

    var isShowing: Bool { panel != nil }

    /// Shows the panel; `revert` runs on Revert or when the 15 seconds run out, never on Keep.
    func show(profile: String, revert: @escaping () -> Void) {
        keep()   // an earlier prompt nobody answered counts as kept
        onRevert = revert
        profileName = profile
        openedKeys = DisplayManager.currentKeys()
        countdown = KeepRevert.Countdown(); remaining = countdown.remaining
        let p = KeyablePanel(contentRect: NSRect(x: 0, y: 0, width: 380, height: 120),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isFloatingPanel = true; p.level = .statusBar   // above full-screen-less windows, below nothing the user needs
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let host = NSHostingView(rootView: KeepPromptView(model: self, profile: profile,
                                                          keep: { [weak self] in self?.keep() },
                                                          revert: { [weak self] in self?.revert() },
                                                          never: { AppController.shared.setAskToKeep(false) }))
        p.contentView = host
        p.setContentSize(host.fittingSize)   // as tall as its text needs (Hebrew, long names)
        panel = p
        // after the apply: the menu-bar screen now, not a screen remembered from before the layout changed
        placeOnMenuBarScreen()
        // shown without taking focus: a Return or Esc typed in another app must not answer it. A click on the
        // panel makes it key (non-activating), and then Return and Esc work; untouched, the countdown reverts.
        p.orderFrontRegardless()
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
        p.setFrameOrigin(NSPoint(x: f.midX - p.frame.width / 2, y: f.midY - p.frame.height / 2))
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
        if revert { r?() }
    }
}

/// A borderless panel can't be key by default; this one becomes key when clicked, so Return and Esc work then.
private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private struct KeepPromptView: View {
    @ObservedObject var model: KeepPrompt
    let profile: String
    let keep: () -> Void
    let revert: () -> Void
    let never: () -> Void   // keeps this layout and stops asking
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: Theme.spacing) {
            CountdownRing(remaining: model.remaining, total: KeepRevert.seconds)
                .frame(width: 40, height: 40)
                .animation(reduceMotion ? nil : .linear(duration: 1), value: model.remaining)
            VStack(alignment: .leading, spacing: 4) {
                Text(L.t("Keep this layout?")).font(.headline)
                Text(L.t("“%@” was applied. Reverting in %d s.", profile, model.remaining))
                    .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button(L.t("Don't show again"), action: never)
                    Spacer()
                    Button(L.t("Revert"), action: revert).keyboardShortcut(.cancelAction)
                    Button(L.t("Keep"), action: keep).keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(Theme.button)
                }
                .padding(.top, Theme.tightSpacing)
            }
        }
        .padding(14)
        .frame(width: 380)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.corner + 2))
        .overlay(RoundedRectangle(cornerRadius: Theme.corner + 2).strokeBorder(Color(nsColor: .separatorColor)))
        .tint(Theme.accent)
        .environment(\.layoutDirection, L.direction)
    }
}

/// The seconds left, inside a blue ring that empties as they run out.
private struct CountdownRing: View {
    var remaining: Int
    var total: Int

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.12), lineWidth: 3.5)
            Circle()
                .trim(from: 0, to: total > 0 ? CGFloat(remaining) / CGFloat(total) : 0)
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(verbatim: "\(remaining)").font(.callout.bold()).monospacedDigit()
        }
        .accessibilityHidden(true)   // the sentence beside it reads the same seconds
    }
}
