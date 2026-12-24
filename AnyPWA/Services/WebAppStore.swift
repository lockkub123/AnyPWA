import Foundation
import Observation
import WebKit

@MainActor
@Observable
final class WebAppStore {
    private static let lastOpenedKey = "anypwa.lastOpenedAppID"

    var apps: [WebAppItem] = []

    var lastOpenedAppID: UUID? {
        get {
            guard let raw = UserDefaults.standard.string(forKey: Self.lastOpenedKey) else { return nil }
            return UUID(uuidString: raw)
        }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue.uuidString, forKey: Self.lastOpenedKey)
            } else {
                UserDefaults.standard.removeObject(forKey: Self.lastOpenedKey)
            }
        }
    }

    static var storageURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("AnyPWA", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("webapps.json")
    }

    init() {
        load()
    }

    static func loadPersistedApps() -> [WebAppItem] {
        let url = storageURL
        guard let data = try? Data(contentsOf: url) else {
            return [.defaultYouTubeMusic]
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([WebAppItem].self, from: data), !decoded.isEmpty {
            return decoded
        }
        if let legacy = try? JSONDecoder().decode([WebAppItem].self, from: data), !legacy.isEmpty {
            return legacy
        }
        return [.defaultYouTubeMusic]
    }

    func load() {
        let url = Self.storageURL
        if FileManager.default.fileExists(atPath: url.path),
           let data = try? Data(contentsOf: url) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let decoded = try? decoder.decode([WebAppItem].self, from: data) {
                self.apps = decoded
                return
            }
            if let legacy = try? JSONDecoder().decode([WebAppItem].self, from: data) {
                self.apps = legacy
                return
            }
        }
        // Seed YouTube Music pre-configured out of the box on first launch
        self.apps = [.defaultYouTubeMusic]
        save()
    }

    func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(apps) {
            try? data.write(to: Self.storageURL, options: [.atomic])
        }
    }

    func app(with id: UUID) -> WebAppItem? {
        apps.first(where: { $0.id == id })
    }

    func add(_ item: WebAppItem) {
        apps.append(item)
        save()
    }

    func update(_ item: WebAppItem) {
        guard let idx = apps.firstIndex(where: { $0.id == item.id }) else { return }
        apps[idx] = item
        save()
    }

    func markOpened(_ id: UUID) {
        lastOpenedAppID = id
        guard let idx = apps.firstIndex(where: { $0.id == id }) else { return }
        apps[idx].lastOpenedAt = Date()
        save()
    }

    func duplicate(_ item: WebAppItem) {
        var copy = item
        copy.id = UUID()
        copy.name = "\(item.name) (2)"
        copy.createdAt = Date()
        copy.lastOpenedAt = nil
        apps.append(copy)
        save()
    }

    func delete(_ item: WebAppItem) {
        apps.removeAll(where: { $0.id == item.id })
        if lastOpenedAppID == item.id {
            lastOpenedAppID = apps.first?.id
        }
        save()
        if item.isolatedSession {
            Task {
                await removeDataStore(for: item.id)
            }
        }
    }

    func move(from source: IndexSet, to destination: Int) {
        apps.move(fromOffsets: source, toOffset: destination)
        save()
    }

    func clearWebsiteData(for item: WebAppItem) async {
        let store: WKWebsiteDataStore = item.isolatedSession
            ? WKWebsiteDataStore(forIdentifier: item.id)
            : .default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records = await store.dataRecords(ofTypes: types)
        if !records.isEmpty {
            await store.removeData(ofTypes: types, for: records)
        }
        await store.removeData(ofTypes: types, modifiedSince: .distantPast)
    }

    func clearAllWebsiteData() async {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        await WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: .distantPast)
        for item in apps where item.isolatedSession {
            await clearWebsiteData(for: item)
        }
    }

    private func removeDataStore(for id: UUID) async {
        do {
            try await WKWebsiteDataStore.remove(forIdentifier: id)
        } catch {
            // Store may not have been created yet; safe to ignore
        }
    }

    func exportBackupJSON() -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try? encoder.encode(apps)
    }

    func importBackupJSON(_ data: Data, replace: Bool = false) -> Int {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let imported = try? decoder.decode([WebAppItem].self, from: data) else {
            return 0
        }
        if replace {
            apps = imported
        } else {
            let existingIDs = Set(apps.map(\.id))
            for item in imported where !existingIDs.contains(item.id) {
                apps.append(item)
            }
        }
        save()
        return imported.count
    }
}
