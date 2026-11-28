import Foundation

final class ProfileStore: ObservableObject {
    @Published var profiles: [Profile] = [] { didSet { save() } }
    @Published var autoApply = true { didSet { UserDefaults.standard.set(autoApply, forKey: "autoApply") } }
    @Published var lastApplied: String?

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
        if let d = try? Data(contentsOf: url),
           let p = try? JSONDecoder().decode([Profile].self, from: d) { profiles = p }
    }

    private func save() {
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let d = try? enc.encode(profiles) { try? d.write(to: url, options: .atomic) }
    }
}
