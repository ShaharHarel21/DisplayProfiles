import SwiftUI
import AppKit

@main
struct DisplayProfilesApp: App {
    @StateObject private var app = AppController.shared

    init() {
        if CommandLine.arguments.contains("--self-check") { exit(AppController.shared.selfCheck() ? 0 : 1) }
        NSApplication.shared.setActivationPolicy(.accessory)
        AppController.shared.start()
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
            // a submenu, so a long list of profiles folds away; it opens on hover like any macOS submenu
            Menu(L.t("Profiles")) {
                ForEach(Array(app.store.profiles.enumerated()), id: \.element.id) { i, p in
                    // a profile for other displays (another desk, or the lid open while it is closed) is greyed out
                    let b = Button {
                        app.apply(p, manual: true)
                    } label: {
                        if p.id == match?.id { Label(p.name, systemImage: "checkmark") } else { Text(p.name) }
                    }
                    .disabled(p.matchKeys != cur)
                    // the profile's global shortcut on the right of its row, else Cmd-1...9 for the first nine
                    switch HotKeys.menuShortcut(at: i, in: app.store.profiles) {
                    case .global(let c): if let k = c.keyEquivalent { b.keyboardShortcut(k, modifiers: c.eventModifiers) } else { b }
                    case .numbered(let n): b.keyboardShortcut(KeyEquivalent(Character("\(n)")))
                    case nil: b
                    }
                }
            }
            .disabled(app.store.profiles.isEmpty)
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
            Toggle(L.t("Ask to keep new layouts"), isOn: Binding(get: { app.askToKeep }, set: { app.setAskToKeep($0) }))
            Divider()
            Button(L.t("Check for updates…")) { Updater.check() }
            Button(L.t("Quit")) { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            Image(nsImage: Icon.menuBar).accessibilityLabel(L.t("Display Profiles"))
        }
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
    private static func tile(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: [CGFloat]) -> CGPath {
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
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 620),
                         styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        w.title = L.t("Display Profiles"); w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: ManagerView().environmentObject(AppController.shared))
        w.center(); held.append(w)
        // closing the window may not make SwiftUI call onDisappear: stop the guide lines here too,
        // so unsaved changes on the real screens go back
        AppController.shared.editorsOpen += 1
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
            GuidePreview.stop()
            AppController.shared.editorsOpen -= 1
        }
        NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
    }
}

struct ManagerView: View {
    @EnvironmentObject var app: AppController
    @State private var sel: UUID?
    @State private var confirmDelete = false
    @State private var pendingDelete: (id: UUID, name: String)?   // fixed when the alert opens, so its title survives sel clearing
    var body: some View {
        NavigationSplitView {
            List(selection: $sel) {
                ForEach(app.store.profiles) { p in
                    Label(p.name, systemImage: "rectangle.on.rectangle").tag(p.id)
                        .contextMenu {
                            Button(L.t("Delete"), role: .destructive) {
                                pendingDelete = (p.id, p.name)
                                confirmDelete = true
                            }
                        }
                }
            }
            .frame(minWidth: 200)
            .safeAreaInset(edge: .bottom) {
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
        } detail: {
            if let p = app.store.profiles.first(where: { $0.id == sel }) {
                EditorView(profile: p).id(p.id)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "display.2").font(.system(size: 40)).foregroundStyle(.secondary)
                    Text(L.t("Select a profile")).font(.headline)
                    Text(L.t("Select a profile to edit its layout, or save the current one from the menu bar."))
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button { if let id = app.newProfile() { sel = id } } label: { Label(L.t("New profile"), systemImage: "plus") }
                        .disabled(!app.canSaveLayout)
                        .padding(.top, 4)
                    if !app.canSaveLayout {
                        Text(L.t("Connect a second display to save")).font(.caption).foregroundStyle(.secondary)
                    }
                }.padding().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .environment(\.layoutDirection, L.direction)
        .alert(L.t("Delete “%@”?", pendingDelete?.name ?? ""), isPresented: $confirmDelete) {
            Button(L.t("Delete"), role: .destructive) {
                if let id = pendingDelete?.id { app.store.profiles.removeAll { $0.id == id }; if sel == id { sel = nil } }
            }
            Button(L.t("Cancel"), role: .cancel) {}
        }
        // no menu bar in an accessory app, so window shortcuts live on zero-size buttons (not .hidden(): those get no keys)
        .background {
            Group {
                ForEach(Array(app.store.profiles.prefix(9).enumerated()), id: \.element.id) { i, p in
                    Button("") { sel = p.id }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                }
                Button("") { NSApp.keyWindow?.performClose(nil) }.keyboardShortcut("w")
            }
            .focusable(false)
            .frame(width: 0, height: 0).opacity(0).accessibilityHidden(true)
        }
    }
}
