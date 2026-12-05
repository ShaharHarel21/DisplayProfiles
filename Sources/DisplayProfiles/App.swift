import SwiftUI
import AppKit

@main
struct DisplayProfilesApp: App {
    @StateObject private var app = AppController.shared

    init() {
        if CommandLine.arguments.contains("--self-check") { exit(AppController.shared.selfCheck() ? 0 : 1) }
        NSApplication.shared.setActivationPolicy(.accessory)
        AppController.shared.start()
        // App.init runs before the app has finished launching, so the welcome window waits for that.
        NotificationCenter.default.addObserver(
            forName: NSApplication.didFinishLaunchingNotification, object: nil, queue: .main) { _ in
            Windows.openOnboardingIfNeeded()
        }
    }

    var body: some Scene {
        MenuBarExtra {
            let match = app.matching()
            let cur = DisplayManager.currentKeys()
            Text(L.t("Connected displays: %d", cur.count))
            // only while that profile's displays are the ones connected (not after the lid closes, say)
            if let l = app.store.lastApplied, app.store.profiles.contains(where: { $0.name == l && $0.matchKeys == cur }) {
                Text(L.t("Active: %@", l))
            }
            Divider()
            // the profiles for this desk sit right in the menu, one click away, each beside a drawing of its layout
            // (solid: the one in place); other desks' profiles fold into a submenu, greyed out
            let desk = AppController.byDesk(app.store.profiles, connected: cur)
            let ordered = desk.here + desk.away
            ForEach(Array(desk.here.enumerated()), id: \.element.id) { i, p in
                profileItem(p, at: i, in: ordered, active: p.id == match?.id)
            }
            if !desk.away.isEmpty {
                Menu(L.t("Other desks")) {
                    ForEach(Array(desk.away.enumerated()), id: \.element.id) { i, p in
                        profileItem(p, at: desk.here.count + i, in: ordered, active: false).disabled(true)
                    }
                }
            }
            if app.store.profiles.isEmpty {
                Text(L.t("No profiles yet"))
                Text(L.t("Connect your displays, arrange them in System Settings, then save the layout."))
            } else if match == nil {
                Label(L.t("No profile matches this setup"), systemImage: "exclamationmark.triangle")
            }
            Divider()
            // greyed out up front with one display, so the two-display rule shows before a click, not after
            Button { Windows.promptSave() } label: { Label(L.t("Save current layout as profile…"), systemImage: "plus.rectangle.on.rectangle") }
                .keyboardShortcut("s")
                .disabled(!app.canSaveLayout)
            if !app.canSaveLayout { Text(L.t("Connect a second display to save")) }
            Button { Windows.openManager() } label: { Label(L.t("Edit profiles…"), systemImage: "slider.horizontal.3") }.keyboardShortcut("e")
            Divider()
            Toggle(L.t("Launch at login"), isOn: Binding(get: { app.launchAtLogin }, set: { app.setLaunchAtLogin($0) }))
            Divider()
            Button(L.t("Check for updates…")) { Updater.check() }
            Button(L.t("Quit")) { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            Image(nsImage: Icon.menuBar).accessibilityLabel(L.t("Display Profiles"))
        }
    }

    /// A profile's menu row: its layout, its name, and its global shortcut on the right, else ⌘1…9 by position in `ordered`.
    @ViewBuilder
    func profileItem(_ p: Profile, at i: Int, in ordered: [Profile], active: Bool) -> some View {
        let b = Button { app.apply(p, manual: true) } label: {
            Label { Text(p.name) } icon: { Image(nsImage: LayoutGlyph.menuImage(p.displays, filled: active)) }
        }
        switch HotKeys.menuShortcut(at: i, in: ordered) {
        case .global(let c): if let k = c.keyEquivalent { b.keyboardShortcut(k, modifiers: c.eventModifiers) } else { b }
        case .numbered(let n): b.keyboardShortcut(KeyEquivalent(Character("\(n)")))
        case nil: b
        }
    }
}

extension AppController {
    /// Profiles for the displays connected now (`here`), then those for other desks (`away`), each in saved
    /// order. The menu and the profiles window list them this way, and ⌘1…9 count in this order.
    static func byDesk(_ profiles: [Profile], connected: [String]) -> (here: [Profile], away: [Profile]) {
        let cur = connected.sorted()
        return (profiles.filter { $0.matchKeys == cur }, profiles.filter { $0.matchKeys != cur })
    }
}

enum Icon {
    /// The logo's small-size cut (brand/symbol-small.svg: a D tiled from three screens) as a template image,
    /// 16 pt tall in an 18 pt square, so the menu bar tints it.
    static let menuBar: NSImage = {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let s: CGFloat = 16 / 208                       // the mark is 208 tall on its 256 grid
            ctx.translateBy(x: 9 - 128 * s, y: 9 - 128 * s)  // centre the grid's middle on the image's
            ctx.scaleBy(x: s, y: s)
            for p in [tile(36, 24, 56, 208, [14, 14, 14, 14]),
                      tile(112, 24, 108, 94, [14, 80, 14, 14]),
                      tile(112, 138, 108, 94, [14, 14, 80, 14])] { ctx.addPath(p) }
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.fillPath()
            return true
        }
        img.isTemplate = true
        return img
    }()

    /// A rectangle with its own radius per corner (top-left, top-right, bottom-right, bottom-left), y down.
    static func tile(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: [CGFloat]) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: x + r[0], y: y))
        p.addArc(tangent1End: CGPoint(x: x + w, y: y), tangent2End: CGPoint(x: x + w, y: y + h), radius: r[1])
        p.addArc(tangent1End: CGPoint(x: x + w, y: y + h), tangent2End: CGPoint(x: x, y: y + h), radius: r[2])
        p.addArc(tangent1End: CGPoint(x: x, y: y + h), tangent2End: CGPoint(x: x, y: y), radius: r[3])
        p.addArc(tangent1End: CGPoint(x: x, y: y), tangent2End: CGPoint(x: x + w, y: y), radius: r[0])
        p.closeSubpath()
        return p
    }
}

enum Windows {
    static var held: [NSWindow] = []
    /// The welcome window, while it is open. `held` keeps it alive; this finds it to close.
    static var onboarding: NSWindow?
    /// True when two or more displays are connected. Otherwise explains in a dialog that a profile needs more than one.
    static func requireSeveralDisplays() -> Bool {
        if AppController.shared.canSaveLayout { return true }
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.alertStyle = .informational
        a.messageText = L.t("More than one display is needed")
        a.informativeText = L.t("Connect another display to save a profile. A profile stores how two or more displays are arranged.")
        a.addButton(withTitle: L.t("OK"))
        a.runModal()
        return false
    }
    static func promptSave() {
        guard requireSeveralDisplays() else { return }
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert(); a.messageText = L.t("Profile name")
        let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24)); f.stringValue = L.t("Office")
        if L.isHebrew { f.alignment = .right; f.baseWritingDirection = .rightToLeft }
        a.accessoryView = f; a.addButton(withTitle: L.t("Save")); a.addButton(withTitle: L.t("Cancel"))
        a.window.initialFirstResponder = f
        if a.runModal() == .alertFirstButtonReturn, !f.stringValue.isEmpty {
            AppController.shared.saveCurrent(name: f.stringValue)
        }
    }
    static func openManager() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 860, height: 660),
                         styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        w.title = L.t("Display Profiles"); w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: ManagerView().environmentObject(AppController.shared))
        w.center(); held.append(w)
        // counted on open and on close (not onAppear/onDisappear, which closing the window may skip)
        AppController.shared.editorsOpen += 1
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
            AppController.shared.editorsOpen -= 1
        }
        NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
    }

    /// The first-open window, once, and only when no profile exists yet. See `Onboarding`.
    static func openOnboardingIfNeeded() {
        guard onboarding == nil else { return }
        guard Onboarding.shouldShow(completed: Onboarding.isCompleted(), profileCount: AppController.shared.store.profiles.count) else { return }
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 540),
                         styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = L.t("Display Profiles")
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.titlebarSeparatorStyle = .none
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.backgroundColor = .windowBackgroundColor
        w.collectionBehavior = [.moveToActiveSpace]
        w.contentView = NSHostingView(rootView: OnboardingView().environmentObject(AppController.shared))
        w.center()
        held.append(w)
        onboarding = w
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak w] _ in
            Onboarding.noteClosed(displayCount: DisplayManager.currentKeys().count)
            guard let w else { return }
            held.removeAll { $0 === w }
            if onboarding === w { onboarding = nil }
        }
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    static func closeOnboarding() { onboarding?.close() }
}

struct ManagerView: View {
    @EnvironmentObject var app: AppController
    @State private var sel: UUID?
    @State private var confirmDelete = false
    @State private var pendingDelete: (id: UUID, name: String)?   // fixed when the alert opens, so its title survives sel clearing
    // split into parts: as one expression the body takes the Swift compiler on CI too long to type-check
    var body: some View {
        NavigationSplitView { sidebar } detail: { detail }
            .tint(Theme.accent)
            .environment(\.layoutDirection, L.direction)
            .alert(L.t("Delete “%@”?", pendingDelete?.name ?? ""), isPresented: $confirmDelete) {
                Button(L.t("Delete"), role: .destructive) {
                    if let id = pendingDelete?.id { app.store.profiles.removeAll { $0.id == id }; if sel == id { sel = nil } }
                }
                Button(L.t("Cancel"), role: .cancel) {}
            }
            // no menu bar in an accessory app, so window shortcuts live on zero-size buttons (not .hidden(): those get no keys)
            .background { shortcuts }
    }

    /// This desk's profiles first, then other desks', each row with a drawing of its layout.
    var sidebar: some View {
        let desk = AppController.byDesk(app.store.profiles, connected: app.connected)
        let active = app.matching()?.id
        return List(selection: $sel) {
            if !desk.here.isEmpty {
                Section(L.t("This desk")) { ForEach(desk.here) { row($0, inPlace: $0.id == active) } }
            }
            if !desk.away.isEmpty {
                Section(L.t("Other desks")) { ForEach(desk.away) { row($0, inPlace: false) } }
            }
        }
        .frame(minWidth: 230)
        .safeAreaInset(edge: .bottom) { sidebarButtons }
    }

    var sidebarButtons: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !app.canSaveLayout {
                Text(L.t("Connect a second display to save")).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button { if let id = app.newProfile() { sel = id } } label: { Label(L.t("New profile"), systemImage: "plus") }
                    .keyboardShortcut("n")
                    .disabled(!app.canSaveLayout)
                    .help(app.canSaveLayout ? L.t("Adds a profile from the current layout") + " \u{2066}(⌘N)\u{2069}"
                                            : L.t("Connect a second display to save"))
                Spacer()
                Button {
                    // while a text field is being edited, ⌘⌫ keeps its text meaning
                    if let tv = NSApp.keyWindow?.firstResponder as? NSTextView { tv.deleteToBeginningOfLine(nil); return }
                    if let p = app.store.profiles.first(where: { $0.id == sel }) { pendingDelete = (p.id, p.name); confirmDelete = true }
                } label: { Image(systemName: "minus") }
                    .keyboardShortcut(.delete, modifiers: .command)
                    .disabled(sel == nil).help(L.t("Delete") + " \u{2066}(⌘⌫)\u{2069}")
            }
        }
        .buttonStyle(.borderless).padding(8)
    }

    @ViewBuilder
    var detail: some View {
        if let p = app.store.profiles.first(where: { $0.id == sel }) {
            EditorView(profile: p).id(p.id)
        } else {
            // the displays connected now, drawn as they sit, invite the next step
            VStack(spacing: Theme.spacing) {
                LayoutThumbnail(displays: DisplayManager.captureCurrent(), active: true)
                    .frame(width: 160, height: 96)
                Text(L.t("Select a profile")).font(.title3.bold())
                Text(L.t("Select a profile to edit its layout, or save the current one from the menu bar."))
                    .foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 320)
                Button { if let id = app.newProfile() { sel = id } } label: { Label(L.t("New profile"), systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.button)
                    .disabled(!app.canSaveLayout)
                if !app.canSaveLayout {
                    Text(L.t("Connect a second display to save")).foregroundStyle(.secondary)
                }
            }.padding().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// ⌘1…9 in the order the list shows (this desk, then other desks), and ⌘W.
    var shortcuts: some View {
        let desk = AppController.byDesk(app.store.profiles, connected: app.connected)
        return Group {
            ForEach(Array((desk.here + desk.away).prefix(9).enumerated()), id: \.element.id) { i, p in
                Button("") { sel = p.id }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
            }
            Button("") { NSApp.keyWindow?.performClose(nil) }.keyboardShortcut("w")
        }
        .focusable(false)
        .frame(width: 0, height: 0).opacity(0).accessibilityHidden(true)
    }

    /// A sidebar row: the layout drawn to scale (blue when it is the one selected), the name, how many
    /// displays it holds with its shortcut, and a checkmark on the one in place.
    func row(_ p: Profile, inPlace: Bool) -> some View {
        HStack(spacing: Theme.spacing - 2) {
            LayoutThumbnail(displays: p.displays, active: p.id == sel).frame(width: 44, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.name).lineLimit(1)
                Text(L.t("%d displays", p.displays.count) + (p.shortcut.map { "  \u{2066}\($0.display())\u{2069}" } ?? ""))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            if inPlace {
                Spacer()
                Image(systemName: "checkmark").foregroundStyle(.secondary)
                    .accessibilityLabel(L.t("Active: %@", p.name))
            }
        }
        .padding(.vertical, 3)
        .tag(p.id)
        .contextMenu {
            Button(L.t("Delete"), role: .destructive) {
                pendingDelete = (p.id, p.name)
                confirmDelete = true
            }
        }
    }
}
