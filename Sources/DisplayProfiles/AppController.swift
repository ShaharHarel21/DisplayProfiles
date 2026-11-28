import Foundation
import Combine
import CoreGraphics
import UserNotifications
import ServiceManagement

final class AppController: ObservableObject {
    static let shared = AppController()
    let store = ProfileStore()
    @Published var connected: [String] = DisplayManager.currentKeys()
    @Published var launchAtLogin = (SMAppService.mainApp.status == .enabled)
    private var debounce: DispatchWorkItem?
    private var attempted: String?   // "profileID|connected keys" already tried; prevents re-apply loops
    private var storeSub: AnyCancellable?

    init() {
        storeSub = store.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.objectWillChange.send() }
        }
    }

    func start() {
        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
        }
        CGDisplayRegisterReconfigurationCallback({ _, flags, _ in
            if flags.contains(.beginConfigurationFlag) { return }
            DispatchQueue.main.async { AppController.shared.displaysChanged() }
        }, nil)
        autoMatch()
    }

    func displaysChanged() {
        connected = DisplayManager.currentKeys()
        debounce?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.autoMatch() }
        debounce = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: w)
    }

    func matching() -> Profile? {
        let cur = DisplayManager.currentKeys()
        return store.profiles.first { $0.matchKeys == cur }
    }

    func autoMatch() {
        guard store.autoApply else { return }
        if let p = matching() {
            let sig = p.id.uuidString + "|" + connected.joined(separator: ",")
            if currentMatches(p) { store.lastApplied = p.name; attempted = nil; return }
            if attempted == sig { return }   // already tried (e.g. mode unavailable): do not loop
            attempted = sig
            apply(p)
        } else { notify(L.t("No matching profile"), L.t("Connected displays: %d. Save the current layout as a profile.", connected.count)) }
    }

    func currentMatches(_ p: Profile) -> Bool {
        let cur = DisplayManager.captureCurrent()
        guard let m = cur.first(where: \.isMain), let pm = p.displays.first(where: \.isMain) else { return false }
        return p.displays.allSatisfy { d in
            guard let c = cur.first(where: { $0.key == d.key }) else { return false }
            return c.x - m.x == d.x - pm.x && c.y - m.y == d.y - pm.y &&
                   c.width == d.width && c.height == d.height && c.mirrorOf == d.mirrorOf
        }
    }

    func apply(_ p: Profile) {
        let ok = DisplayManager.apply(p)
        if ok { store.lastApplied = p.name; notify(L.t("Profile applied"), p.name) }
        else { notify(L.t("Failed to apply profile"), p.name) }
    }

    func saveCurrent(name: String) {
        let d = DisplayManager.captureCurrent()
        let keys = d.map(\.key).sorted()
        if let i = store.profiles.firstIndex(where: { $0.matchKeys == keys }) {
            store.profiles[i].displays = d; store.profiles[i].name = name
        } else { store.profiles.append(Profile(name: name, displays: d)) }
    }

    func setLaunchAtLogin(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch {}
        launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    func notify(_ title: String, _ body: String) {
        guard Bundle.main.bundleIdentifier != nil else { print(title, body); return }
        let c = UNMutableNotificationContent(); c.title = title; c.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }
}
