import Foundation
import Combine
import CoreGraphics
import UserNotifications
import ServiceManagement
import AppKit

final class AppController: ObservableObject {
    static let shared = AppController()
    let store = ProfileStore()
    @Published var connected: [String] = DisplayManager.currentKeys()
    @Published var launchAtLogin = (SMAppService.mainApp.status == .enabled)
    /// After a manual apply, offer 15 seconds to revert (default on).
    @Published var askToKeep = KeepRevert.enabled
    private var debounce: DispatchWorkItem?
    private var attempted: String?   // "profileID|connected keys" already tried; prevents re-apply loops
    private var storeSub: AnyCancellable?
    private var screenObserver: NSObjectProtocol?
    private var hotKeySub: AnyCancellable?
    /// Profiles windows open now. While one is, nothing is applied automatically: Apply changes and Save move the
    /// screens, and auto-apply would answer that by switching to another profile.
    var editorsOpen = 0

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
        // closing or opening the lid changes the screens; catch it even when no reconfiguration callback comes
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            AppController.shared.displaysChanged()
        }
        // profiles' global shortcuts follow the list: added, changed and removed ones are re-registered on every change
        HotKeyCenter.shared.onPress = { AppController.shared.applyFromHotKey($0) }
        hotKeySub = store.$profiles.sink { HotKeyCenter.shared.sync($0) }   // also runs once now, for the saved profiles
        autoMatch()
    }

    /// A profile's global shortcut was pressed. Same rule as the menu: only a profile for the displays connected
    /// now applies; any other says so. It is a manual apply, so "Keep this layout?" follows (the panel never takes focus).
    func applyFromHotKey(_ id: UUID) {
        guard let p = store.profiles.first(where: { $0.id == id }) else { return }
        guard canApply(p) else { notify(L.t("Profile not applied"), L.t("The displays for “%@” aren't connected.", p.name)); return }
        apply(p, manual: true)
    }

    func displaysChanged() {
        connected = DisplayManager.currentKeys()
        debounce?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.autoMatch() }
        debounce = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: w)
    }

    /// The profile for the connected displays. Several profiles can share one set of displays
    /// (desk and presenting, say): the one already in place wins, then the last applied, then the first.
    func matching() -> Profile? {
        let cur = DisplayManager.currentKeys()
        let all = store.profiles.filter { $0.matchKeys == cur }
        return all.first(where: currentMatches) ?? all.first { $0.name == store.lastApplied } ?? all.first
    }

    /// True when exactly the profile's displays are connected now. Any other profile is for another setup
    /// (another desk, or the lid open while it is closed) and is not applied.
    func canApply(_ p: Profile) -> Bool { p.matchKeys == DisplayManager.currentKeys() }

    func autoMatch() {
        guard editorsOpen == 0 else { return }
        if let p = matching() {
            let sig = p.id.uuidString + "|" + connected.joined(separator: ",")
            if currentMatches(p) { store.lastApplied = p.name; attempted = nil; return }
            if attempted == sig { return }   // already tried (e.g. mode unavailable): do not loop
            attempted = sig
            apply(p)
        } else if !store.profiles.isEmpty {   // no nagging before the first profile exists
            notify(L.t("No matching profile"), L.t("Connected displays: %d. Save the current layout as a profile.", connected.count))
        }
    }

    /// `DisplayProfiles --self-check`: captures the current layout, checks that it reads back as a match
    /// and that every display's current mode can be found again. Run it on a real Mac after changes.
    func selfCheck() -> Bool {
        let cur = DisplayManager.captureCurrent()
        var ok = currentMatches(Profile(name: "self-check", displays: cur))
        print("layout round trip:", ok ? "ok" : "FAIL")
        for (id, key) in DisplayManager.keys() {
            guard let d = cur.first(where: { $0.key == key }) else { continue }
            let found = DisplayManager.pickMode(DisplayManager.allModes(for: id), for: d, liveSideways: d.isSideways) != nil
            print("\(d.name) [\(key)] \(d.width)x\(d.height)@\(Int(d.refresh)) px \(d.pixelWidth ?? 0)x\(d.pixelHeight ?? 0)",
                  "at \(d.x),\(d.y)", d.isMain ? "main" : "", found ? "mode ok" : "MODE NOT FOUND")
            ok = ok && found
        }
        return ok
    }

    func currentMatches(_ p: Profile) -> Bool {
        let cur = DisplayManager.captureCurrent()
        guard let m = cur.first(where: \.isMain), let pm = p.displays.first(where: \.isMain) else { return false }
        return p.displays.allSatisfy { d in
            guard let c = cur.first(where: { $0.key == d.key }) else { return false }
            return c.x - m.x == d.x - pm.x && c.y - m.y == d.y - pm.y &&
                   DisplayManager.sizeMatches(d, live: c) && c.mirrorOf == d.mirrorOf && DisplayManager.rotationIsCompatible(saved: d.rotation, live: c.degrees) &&
                   abs(c.refresh - d.refresh) < 1
        }
    }

    /// `manual` is an apply the user asked for (menu, profiles window): it is followed by "Keep this layout?".
    /// The plug-in auto-apply (`autoMatch`) leaves it false and never asks.
    func apply(_ p: Profile, manual: Bool = false) {
        // TEMP-DEBUG: find what applies a profile on a sidebar double-click; remove once found
        let trace = "\(Date()) apply \(p.name) manual=\(manual)\nevent: \(String(describing: NSApp.currentEvent))\n\(Thread.callStackSymbols.joined(separator: "\n"))\n\n"
        let log = "/private/tmp/claude-501/s/030983851894/scratchpad/apply.log"
        if !FileManager.default.fileExists(atPath: log) { FileManager.default.createFile(atPath: log, contents: nil) }
        if let h = FileHandle(forWritingAtPath: log) { h.seekToEndOfFile(); h.write(Data(trace.utf8)); h.closeFile() }
        guard canApply(p) else { return }
        // what to go back to: the layout and the active profile as they are right now
        let before = DisplayManager.captureCurrent(), prevApplied = store.lastApplied
        let changed = !currentMatches(p)
        let r = DisplayManager.apply(p)
        guard r.configured else { notify(L.t("Failed to apply profile"), p.name); return }
        // the layout is in place: this profile is the one in use even if a rotation was refused (or skipped
        // on Apple silicon), and the reconfiguration that follows must not try it again or switch back
        store.lastApplied = p.name
        attempted = p.id.uuidString + "|" + DisplayManager.currentKeys().joined(separator: ",")
        if r.rotated { notify(L.t("Profile applied"), p.name) }
        else { notify(L.t("Profile applied, but a screen couldn't be rotated"), p.name) }
        if KeepRevert.shouldAsk(manual: manual, enabled: askToKeep, changed: changed) {
            KeepPrompt.shared.show(profile: p.name) { [weak self] in
                self?.revert(to: before, lastApplied: prevApplied, from: p.name)
            }
        }
    }

    /// Puts the layout from before an apply back, rotation included (what "Revert" and the timeout do).
    private func revert(to before: [DisplayConfig], lastApplied: String?, from name: String) {
        // another display came or went meanwhile: the old layout no longer fits, leave things as they are
        guard KeepRevert.canRevert(snapshot: before.map(\.key), current: DisplayManager.currentKeys()) else { return }
        let r = DisplayManager.apply(Profile(name: "previous", displays: before))
        guard r.configured else {
            notify(L.t("Couldn't revert to the previous layout"), name); return
        }
        store.lastApplied = lastApplied
        // the reconfiguration this causes must not bring the profile just reverted (or any other) back by auto-apply
        if let m = matching() { attempted = m.id.uuidString + "|" + DisplayManager.currentKeys().joined(separator: ",") }
        // rotation can be refused on Intel, and is skipped on Apple silicon: same split as apply
        if r.rotated { notify(L.t("Reverted to previous layout"), name) }
        else { notify(L.t("Reverted, but a screen couldn't be rotated"), name) }
    }

    func setAskToKeep(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: KeepRevert.defaultsKey)
        askToKeep = on
        if !on { KeepPrompt.shared.keep() }   // turning it off with a prompt up: keep what is there
    }

    /// Saves the current layout under `name`: a profile of that name is updated, any other name is added.
    @discardableResult
    func saveCurrent(name: String) -> UUID {
        let d = DisplayManager.captureCurrent()
        if let i = store.profiles.firstIndex(where: { $0.name == name }) {
            store.profiles[i].displays = d
            return store.profiles[i].id
        }
        let p = Profile(name: name, displays: d)
        store.profiles.append(p)
        return p.id
    }

    /// A profile needs at least two connected displays: with one screen there is no arrangement to save.
    var canSaveLayout: Bool { DisplayManager.currentKeys().count > 1 }

    /// A new profile from the current layout, named "New profile", "New profile 2", ...
    /// Nil (after telling the user why) when only one display is connected.
    func newProfile() -> UUID? {
        guard Windows.requireSeveralDisplays() else { return nil }
        let base = L.t("New profile")
        var name = base, n = 2
        while store.profiles.contains(where: { $0.name == name }) { name = "\(base) \(n)"; n += 1 }
        return saveCurrent(name: name)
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
