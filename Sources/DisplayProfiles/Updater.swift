import AppKit

/// "Check for updates…": asks GitHub for the latest release and, when it is newer than this copy, offers its DMG.
/// Only the release's tag is read; nothing about this Mac is sent.
enum Updater {
    static let latestAPI = URL(string: "https://api.github.com/repos/ShaharHarel21/DisplayProfiles/releases/latest")!
    static let download = URL(string: "https://github.com/ShaharHarel21/DisplayProfiles/releases/latest/download/DisplayProfiles.dmg")!
    static let notes = URL(string: "https://github.com/ShaharHarel21/DisplayProfiles/releases/latest")!

    /// This copy's version, from the app bundle ("0" when run with swift run, so any release reads as newer).
    static var current: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    /// True when `a` is a later version than `b`, number by number ("1.10.0" is later than "1.9.2"); a leading v is ignored.
    static func isNewer(_ a: String, than b: String) -> Bool {
        let parts = { (s: String) in s.trimmingCharacters(in: CharacterSet(charactersIn: "vV")).split(separator: ".").map { Int($0) ?? 0 } }
        let (x, y) = (parts(a), parts(b))
        for i in 0..<max(x.count, y.count) {
            let (p, q) = (i < x.count ? x[i] : 0, i < y.count ? y[i] : 0)
            if p != q { return p > q }
        }
        return false
    }

    static func check() {
        var req = URLRequest(url: latestAPI, timeoutInterval: 15)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: req) { data, _, _ in
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
            let tag = json?["tag_name"] as? String
            DispatchQueue.main.async { show(latest: tag) }
        }.resume()
    }

    private static func show(latest: String?) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        guard let latest else {
            a.messageText = L.t("Couldn't check for updates")
            a.informativeText = L.t("Check your internet connection and try again.")
            a.runModal()
            return
        }
        let version = latest.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        if isNewer(version, than: current) {
            a.messageText = L.t("DisplayProfiles %@ is available", version)
            a.informativeText = L.t("You have %@. Download the new version and drag it into Applications to replace this one.", current)
            a.addButton(withTitle: L.t("Download"))
            a.addButton(withTitle: L.t("Release notes"))
            a.addButton(withTitle: L.t("Later"))
            switch a.runModal() {
            case .alertFirstButtonReturn: NSWorkspace.shared.open(download)
            case .alertSecondButtonReturn: NSWorkspace.shared.open(notes)
            default: break
            }
        } else {
            a.messageText = L.t("You're up to date")
            a.informativeText = L.t("DisplayProfiles %@ is the latest version.", current)
            a.runModal()
        }
    }
}
