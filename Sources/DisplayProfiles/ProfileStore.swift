import Foundation

final class ProfileStore: ObservableObject {
    @Published var profiles: [Profile] = [] { didSet { save() } }
    @Published var autoApply = true { didSet { UserDefaults.standard.set(autoApply, forKey: "autoApply") } }
    @Published var lastApplied: String?

    private var preservationRequired = false

    private let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DisplayProfiles", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("profiles.json")
    }()

    init() {
        if UserDefaults.standard.object(forKey: "autoApply") != nil {
            autoApply = UserDefaults.standard.bool(forKey: "autoApply")
        }
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            let d = try Data(contentsOf: url)
            profiles = try JSONDecoder().decode([Profile].self, from: d)
        } catch {
            // The file exists but is unreadable or corrupt: keep a copy before any later save overwrites it.
            NSLog("DisplayProfiles: failed to load profiles.json: \(error)")
            preservationRequired = !backupDamagedFile()
        }
    }

    /// Copies the unreadable profiles.json to profiles.json.bak (timestamped if one already exists).
    private func backupDamagedFile() -> Bool {
        let fm = FileManager.default
        var dest = url.appendingPathExtension("bak")
        if fm.fileExists(atPath: dest.path) {
            let stamp = Int(Date().timeIntervalSince1970)
            dest = url.deletingLastPathComponent().appendingPathComponent("profiles.json.\(stamp).bak")
        }
        do {
            try fm.copyItem(at: url, to: dest)
            NSLog("DisplayProfiles: backed up damaged profiles.json to \(dest.lastPathComponent)")
            return true
        } catch {
            NSLog("DisplayProfiles: could not back up profiles.json: \(error)")
            return false
        }
    }

    private func save() {
        if preservationRequired {
            guard backupDamagedFile() else { return }
            preservationRequired = false
        }

        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let d = try enc.encode(profiles)
            try d.write(to: url, options: .atomic)
        } catch {
            NSLog("DisplayProfiles: failed to save profiles.json: \(error)")
        }
    }
}
