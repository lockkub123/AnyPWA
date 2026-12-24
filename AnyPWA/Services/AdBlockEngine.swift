import Foundation
import Observation
import WebKit

@MainActor
@Observable
final class AdBlockEngine {
    static let shared = AdBlockEngine()

    private static let customRulesID = "anypwa-custom-domain-rules"
    private static let parserVersionKey = "anypwa.filters.parserVersion"
    private static let currentParserVersion = 2

    var filterLists: [AdBlockFilterList] = []
    var customBlockedDomains: [String] = []
    var customWhitelistedDomains: [String] = []
    var isUpdating = false
    var statusMessage: String?
    var rulesVersion: Int = 0

    private var compiledCache: [String: WKContentRuleList] = [:]
    private let cacheDir: URL
    private let metadataURL: URL
    private let customBlockedURL: URL
    private let customWhitelistURL: URL

    var totalActiveRuleCount: Int {
        filterLists.filter(\.isEnabled).reduce(0) { $0 + $1.ruleCount }
            + customBlockedDomains.count
            + customWhitelistedDomains.count
    }

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let root = base.appendingPathComponent("AnyPWA", isDirectory: true)
        self.cacheDir = root.appendingPathComponent("Filters", isDirectory: true)
        self.metadataURL = root.appendingPathComponent("filters-metadata.json")
        self.customBlockedURL = root.appendingPathComponent("custom-blocked.json")
        self.customWhitelistURL = root.appendingPathComponent("custom-whitelist.json")
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        loadState()
    }

    private func loadState() {
        if let data = try? Data(contentsOf: metadataURL),
           let decoded = try? JSONDecoder().decode([AdBlockFilterList].self, from: data),
           !decoded.isEmpty {
            // Merge any new default lists if missing
            var merged = decoded
            let existingIDs = Set(decoded.map(\.id))
            for def in AdBlockFilterList.defaults where !existingIDs.contains(def.id) {
                merged.append(def)
            }
            self.filterLists = merged
        } else {
            self.filterLists = AdBlockFilterList.defaults
        }

        if let data = try? Data(contentsOf: customBlockedURL),
           let arr = try? JSONDecoder().decode([String].self, from: data) {
            self.customBlockedDomains = arr
        }
        if let data = try? Data(contentsOf: customWhitelistURL),
           let arr = try? JSONDecoder().decode([String].self, from: data) {
            self.customWhitelistedDomains = arr
        }
    }

    private func saveState() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(filterLists) {
            try? data.write(to: metadataURL, options: [.atomic])
        }
        if let data = try? encoder.encode(customBlockedDomains) {
            try? data.write(to: customBlockedURL, options: [.atomic])
        }
        if let data = try? encoder.encode(customWhitelistedDomains) {
            try? data.write(to: customWhitelistURL, options: [.atomic])
        }
    }

    func prepareLocalRules() async {
        await invalidateStaleFilterCacheIfNeeded()
        await compileBuiltInRules()
        await loadCachedRemoteRules()
        await compileCustomDomainRules()
    }

    private func invalidateStaleFilterCacheIfNeeded() async {
        let savedVersion = UserDefaults.standard.integer(forKey: Self.parserVersionKey)
        guard savedVersion < Self.currentParserVersion else { return }

        for i in filterLists.indices where !filterLists[i].isBuiltIn {
            let id = filterLists[i].id
            compiledCache.removeValue(forKey: id)
            try? FileManager.default.removeItem(at: cacheFileURL(for: id))
            await removeRuleList(identifier: id)
            filterLists[i].lastUpdated = nil
            filterLists[i].ruleCount = 0
        }
        saveState()
        UserDefaults.standard.set(Self.currentParserVersion, forKey: Self.parserVersionKey)
    }

    func refreshRemoteListsIfStale() async {
        let shouldRefresh = filterLists.contains { list in
            guard !list.isBuiltIn && list.isEnabled else { return false }
            guard let last = list.lastUpdated else { return true }
            return Date().timeIntervalSince(last) > 60 * 60 * 24
        }
        if shouldRefresh {
            await updateAllEnabledLists()
        }
    }

    func prepareOnLaunch(autoUpdateRemote: Bool) async {
        await prepareLocalRules()
        if autoUpdateRemote {
            await refreshRemoteListsIfStale()
        }
    }

    func activeRuleLists() async -> [WKContentRuleList] {
        var result: [WKContentRuleList] = []

        for list in filterLists where list.isEnabled {
            if let cached = compiledCache[list.id] {
                result.append(cached)
            } else if let lookedUp = await lookupRuleList(identifier: list.id) {
                compiledCache[list.id] = lookedUp
                result.append(lookedUp)
            } else if list.isBuiltIn {
                await compileBuiltInRules()
                if let built = compiledCache[list.id] {
                    result.append(built)
                }
            }
        }

        if !customBlockedDomains.isEmpty || !customWhitelistedDomains.isEmpty {
            if let custom = compiledCache[Self.customRulesID] {
                result.append(custom)
            } else {
                await compileCustomDomainRules()
                if let custom = compiledCache[Self.customRulesID] {
                    result.append(custom)
                }
            }
        }

        return result
    }

    func toggleList(id: String, enabled: Bool) async {
        guard let idx = filterLists.firstIndex(where: { $0.id == id }) else { return }
        filterLists[idx].isEnabled = enabled
        saveState()
        if enabled {
            if filterLists[idx].isBuiltIn {
                await compileBuiltInRules()
            } else if compiledCache[id] == nil {
                if !(await compileFromDiskCache(for: id)) {
                    await downloadAndCompile(listID: id)
                }
            }
        }
    }

    func addCustomList(name: String, urlString: String) async -> Bool {
        let trimmedURL = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let _ = URL(string: trimmedURL),
              trimmedURL.lowercased().hasPrefix("http") else {
            return false
        }
        let id = "custom-\(UUID().uuidString.prefix(8).lowercased())"
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (URL(string: trimmedURL)?.host ?? "Custom List")
            : name.trimmingCharacters(in: .whitespacesAndNewlines)
        let newItem = AdBlockFilterList(
            id: id,
            nameTh: cleanName,
            nameEn: cleanName,
            descriptionTh: trimmedURL,
            descriptionEn: trimmedURL,
            urlString: trimmedURL,
            isBuiltIn: false,
            isEnabled: true,
            ruleCount: 0,
            lastUpdated: nil,
            isCustom: true
        )
        filterLists.append(newItem)
        saveState()
        return await downloadAndCompile(listID: id)
    }

    func deleteCustomList(id: String) {
        guard let idx = filterLists.firstIndex(where: { $0.id == id && $0.isCustom }) else { return }
        filterLists.remove(at: idx)
        compiledCache.removeValue(forKey: id)
        try? FileManager.default.removeItem(at: cacheFileURL(for: id))
        WKContentRuleListStore.default().removeContentRuleList(forIdentifier: id) { _ in }
        saveState()
    }

    func updateAllEnabledLists() async {
        guard !isUpdating else { return }
        isUpdating = true
        statusMessage = nil
        defer { isUpdating = false }

        await compileBuiltInRules()

        let targets = filterLists.filter { !$0.isBuiltIn && $0.isEnabled }.map(\.id)
        var succeeded = 0
        for id in targets {
            if await downloadAndCompile(listID: id) {
                succeeded += 1
            }
        }
        statusMessage = "\(succeeded)/\(targets.count)"
        saveState()
    }

    func addBlockedDomain(_ raw: String) async -> Bool {
        guard let clean = FilterListParser.sanitizeDomain(raw) else { return false }
        guard !customBlockedDomains.contains(clean) else { return true }
        customBlockedDomains.append(clean)
        customBlockedDomains.sort()
        saveState()
        await compileCustomDomainRules()
        return true
    }

    func removeBlockedDomain(_ domain: String) async {
        customBlockedDomains.removeAll(where: { $0 == domain })
        saveState()
        await compileCustomDomainRules()
    }

    func addWhitelistedDomain(_ raw: String) async -> Bool {
        guard let clean = FilterListParser.sanitizeDomain(raw) else { return false }
        guard !customWhitelistedDomains.contains(clean) else { return true }
        customWhitelistedDomains.append(clean)
        customWhitelistedDomains.sort()
        saveState()
        await compileCustomDomainRules()
        return true
    }

    func removeWhitelistedDomain(_ domain: String) async {
        customWhitelistedDomains.removeAll(where: { $0 == domain })
        saveState()
        await compileCustomDomainRules()
    }

    // MARK: - Compilation Helpers

    private func compileBuiltInRules() async {
        let id = AdBlockFilterList.builtInID
        guard let url = Bundle.main.url(forResource: "BuiltInAdBlockRules", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let jsonText = String(data: data, encoding: .utf8) else {
            return
        }
        let count = (try? JSONSerialization.jsonObject(with: data) as? [[String: Any]])?.count ?? 0
        if let compiled = await compile(identifier: id, encodedRules: jsonText) {
            compiledCache[id] = compiled
            rulesVersion += 1
            if let idx = filterLists.firstIndex(where: { $0.id == id }) {
                filterLists[idx].ruleCount = count
                filterLists[idx].lastUpdated = filterLists[idx].lastUpdated ?? Date()
                saveState()
            }
        }
    }

    private func loadCachedRemoteRules() async {
        for list in filterLists where !list.isBuiltIn && list.isEnabled {
            if let existing = await lookupRuleList(identifier: list.id) {
                compiledCache[list.id] = existing
            } else {
                _ = await compileFromDiskCache(for: list.id)
            }
        }
    }

    private func compileFromDiskCache(for id: String) async -> Bool {
        let file = cacheFileURL(for: id)
        guard let data = try? Data(contentsOf: file),
              let jsonText = String(data: data, encoding: .utf8),
              let compiled = await compile(identifier: id, encodedRules: jsonText) else {
            return false
        }
        compiledCache[id] = compiled
        return true
    }

    @discardableResult
    private func downloadAndCompile(listID: String) async -> Bool {
        guard let idx = filterLists.firstIndex(where: { $0.id == listID }),
              let url = URL(string: filterLists[idx].urlString) else {
            return false
        }

        var request = URLRequest(url: url, timeoutInterval: 25)
        request.setValue("AnyPWA-iOS/1.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let rawText = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                return false
            }

            // Offload heavy filter list parsing to a background thread to keep UI smooth
            let parsed = await Task.detached(priority: .userInitiated) {
                FilterListParser.convertToWebKitJSON(rawText)
            }.value

            guard let parsed,
                  let encodedJSON = String(data: parsed.data, encoding: .utf8) else {
                return false
            }

            try? parsed.data.write(to: cacheFileURL(for: listID), options: [.atomic])
            if let compiled = await compile(identifier: listID, encodedRules: encodedJSON) {
                compiledCache[listID] = compiled
                rulesVersion += 1
                if let freshIdx = filterLists.firstIndex(where: { $0.id == listID }) {
                    filterLists[freshIdx].ruleCount = parsed.ruleCount
                    filterLists[freshIdx].lastUpdated = Date()
                    saveState()
                }
                return true
            }
            return false
        } catch {
            return false
        }
    }

    private func compileCustomDomainRules() async {
        guard let data = FilterListParser.buildCustomRulesJSON(
            blockedDomains: customBlockedDomains,
            whitelistedDomains: customWhitelistedDomains
        ), let jsonText = String(data: data, encoding: .utf8) else {
            compiledCache.removeValue(forKey: Self.customRulesID)
            WKContentRuleListStore.default().removeContentRuleList(forIdentifier: Self.customRulesID) { _ in }
            return
        }
        if let compiled = await compile(identifier: Self.customRulesID, encodedRules: jsonText) {
            compiledCache[Self.customRulesID] = compiled
            rulesVersion += 1
        }
    }

    private func cacheFileURL(for id: String) -> URL {
        cacheDir.appendingPathComponent("\(id).json")
    }

    private func removeRuleList(identifier: String) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            WKContentRuleListStore.default().removeContentRuleList(forIdentifier: identifier) { _ in
                continuation.resume()
            }
        }
    }

    private func lookupRuleList(identifier: String) async -> WKContentRuleList? {
        await withCheckedContinuation { continuation in
            WKContentRuleListStore.default().lookUpContentRuleList(forIdentifier: identifier) { list, _ in
                continuation.resume(returning: list)
            }
        }
    }

    private func compile(identifier: String, encodedRules: String) async -> WKContentRuleList? {
        await withCheckedContinuation { continuation in
            WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: identifier,
                encodedContentRuleList: encodedRules
            ) { list, _ in
                continuation.resume(returning: list)
            }
        }
    }
}
