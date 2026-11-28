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
            Text(L.t("Connected displays: %d", app.connected.count))
            if let l = app.store.lastApplied { Text(L.t("Active: %@", l)) }
            Divider()
            // a submenu, so a long list of profiles folds away; it opens on hover like any macOS submenu
            Menu(L.t("Profiles")) {
                ForEach(app.store.profiles) { p in
                    Button {
                        app.apply(p)
                    } label: {
                        if p.id == match?.id { Label(p.name, systemImage: "checkmark") } else { Text(p.name) }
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
            Button { Windows.promptSave() } label: { Label(L.t("Save current layout as profile…"), systemImage: "plus.rectangle.on.rectangle") }
            Button { Windows.openManager() } label: { Label(L.t("Edit profiles…"), systemImage: "slider.horizontal.3") }
            Divider()
            Toggle(L.t("Apply automatically"), isOn: Binding(get: { app.store.autoApply }, set: { app.store.autoApply = $0 }))
            Toggle(L.t("Launch at login"), isOn: Binding(get: { app.launchAtLogin }, set: { app.setLaunchAtLogin($0) }))
            Divider()
            Button(L.t("Quit")) { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            Image(nsImage: Icon.menuBar).accessibilityLabel(L.t("Display Profiles"))
        }
    }
}

enum Icon {
    /// The website's mark, three stacked bars, as an 18 pt template image so the menu bar tints it.
    static let menuBar: NSImage = {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { r in
            let s = r.width / 24
            NSColor.black.setFill()
            for (x, y, w) in [(2.0, 2.5, 20.0), (2.0, 9.25, 14.0), (2.0, 16.0, 8.0)] {
                NSBezierPath(roundedRect: NSRect(x: x * s, y: y * s, width: w * s, height: 5.5 * s),
                             xRadius: 2.75 * s, yRadius: 2.75 * s).fill()
            }
            return true
        }
        img.isTemplate = true
        return img
    }()
}

enum Windows {
    static var held: [NSWindow] = []
    static func promptSave() {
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
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
            GuidePreview.stop()
        }
        NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
    }
}

struct ManagerView: View {
    @EnvironmentObject var app: AppController
    @State private var sel: UUID?
    var body: some View {
        NavigationSplitView {
            List(selection: $sel) {
                ForEach(app.store.profiles) { p in
                    Label(p.name, systemImage: "rectangle.on.rectangle").tag(p.id)
                        .contextMenu {
                            Button(L.t("Delete"), role: .destructive) { app.store.profiles.removeAll { $0.id == p.id } }
                        }
                }
                .onDelete { app.store.profiles.remove(atOffsets: $0) }
            }
            .frame(minWidth: 200)
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Button { sel = app.newProfile() } label: { Label(L.t("New profile"), systemImage: "plus") }
                        .help(L.t("Adds a profile from the current layout"))
                    Spacer()
                    Button { app.store.profiles.removeAll { $0.id == sel }; sel = nil } label: { Image(systemName: "minus") }
                        .disabled(sel == nil).help(L.t("Delete"))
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
                    Button { sel = app.newProfile() } label: { Label(L.t("New profile"), systemImage: "plus") }
                        .padding(.top, 4)
                }.padding().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .environment(\.layoutDirection, L.direction)
    }
}
