import SwiftUI
import AppKit

/// The editor's "Shortcut" control: a button that, once clicked, records the next key combo.
/// Esc cancels; a combo needs ⌘, ⌥ or ⌃ (otherwise `onHint` says so and it keeps listening).
/// A local event monitor sees the keys before the window's own shortcuts (⌘S, ⌘W...), so any combo can be typed.
struct ShortcutField: NSViewRepresentable {
    var combo: KeyCombo?
    var inactive: Bool = false   // registered shortcut was refused: still shown, just dimmed, no warning
    var onRecord: (KeyCombo) -> Void
    var onHint: (String?) -> Void

    static func title(for c: KeyCombo?) -> String { c?.display() ?? L.t("Click to record") }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSButton {
        let b = NSButton(title: "", target: context.coordinator, action: #selector(Coordinator.clicked))
        b.bezelStyle = .rounded
        b.userInterfaceLayoutDirection = .leftToRight   // ⌃⌥⇧⌘ + key read the same in Hebrew
        b.toolTip = L.t("Click, then press the keys. Esc cancels. It needs ⌘, ⌥ or ⌃.")
        b.setAccessibilityLabel(L.t("Shortcut"))
        context.coordinator.button = b
        return b
    }

    func updateNSView(_ b: NSButton, context: Context) {
        context.coordinator.parent = self
        if !context.coordinator.recording {
            b.title = Self.title(for: combo)
            b.contentTintColor = inactive ? .secondaryLabelColor : nil
            b.alphaValue = inactive ? 0.6 : 1
            b.toolTip = inactive
                ? L.t("This shortcut couldn't be turned on. Another app may be using it.")
                : L.t("Click, then press the keys. Esc cancels. It needs ⌘, ⌥ or ⌃.")
        }
    }

    static func dismantleNSView(_ b: NSButton, coordinator: Coordinator) { coordinator.stop() }

    final class Coordinator: NSObject {
        var parent: ShortcutField
        weak var button: NSButton?
        private(set) var recording = false
        private var monitor: Any?
        private var resignObserver: NSObjectProtocol?

        init(_ p: ShortcutField) { parent = p }

        @objc func clicked() { recording ? stop() : start() }

        func start() {
            recording = true
            button?.title = L.t("Type shortcut…")
            parent.onHint(L.t("Try ⌃⌥ or ⌃⌥⌘ plus a key."))
            HotKeyCenter.shared.setSuspended(true)   // so an existing shortcut is typed, not fired
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { [weak self] e in
                self?.handle(e) ?? e
            }
            resignObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification, object: button?.window, queue: .main) { [weak self] _ in self?.stop() }
        }

        func stop() {
            guard recording else { return }
            recording = false
            if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
            if let o = resignObserver { NotificationCenter.default.removeObserver(o); resignObserver = nil }
            HotKeyCenter.shared.setSuspended(false)
            button?.title = ShortcutField.title(for: parent.combo)
        }

        private func handle(_ e: NSEvent) -> NSEvent? {
            guard e.type == .keyDown else {
                // a click on the button itself is its action (it stops); a click anywhere else cancels
                if let b = button, e.window === b.window, b.bounds.contains(b.convert(e.locationInWindow, from: nil)) { return e }
                stop(); return e
            }
            if e.isARepeat { return nil }
            if e.keyCode == 53, KeyCombo.carbon(e.modifierFlags) == 0 { stop(); return nil }   // plain Esc cancels
            let c = KeyCombo(keyCode: Int(e.keyCode), flags: e.modifierFlags)
            if c.isValid { stop(); parent.onRecord(c) }   // stop first: hotkeys are back before the editor checks the combo
            else { parent.onHint(L.t("Add ⌘, ⌥ or ⌃ to the shortcut.")) }
            return nil
        }
    }
}
