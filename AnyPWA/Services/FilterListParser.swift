import Foundation

enum FilterListParser {
    static let maxRulesPerList = 45_000

    private static let unsupportedCosmeticTokens = [
        ":has(", ":-abp-", ":xpath", ":style(", ":upward(", ":remove(",
        ":matches-css", ":contains(", ":has-text(", "#?#", "#$#", "#@#"
    ]

    /// Converts ABP / AdGuard / Hosts filter list text into WebKit Content Blocker JSON.
    static func convertToWebKitJSON(_ text: String) -> (data: Data, ruleCount: Int)? {
        var rules: [[String: Any]] = []
        rules.reserveCapacity(min(8_000, maxRulesPerList))
        var seen = Set<String>()

        let lines = text.split(whereSeparator: \.isNewline)
        for rawLine in lines {
            if rules.count >= maxRulesPerList { break }
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("!") || line.hasPrefix("[") || line.hasPrefix("# ") {
                continue
            }

            // Skip AdGuard scriptlets, extended CSS, and $path-scoped rules unsupported by WebKit
            if line.contains("#%#") || line.contains("#@$#") || line.contains("#$?") ||
                line.contains("#@#") || line.contains("#?#") || line.contains("#$#") ||
                line.hasPrefix("[$") {
                continue
            }

            // Cosmetic rule: ##selector or domain1,domain2##selector
            if let hashRange = line.range(of: "##") {
                let domainPart = String(line[..<hashRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                let selector = String(line[hashRange.upperBound...]).trimmingCharacters(in: .whitespaces)
                guard !selector.isEmpty, selector.count <= 200, isASCII(selector) else { continue }
                if selector.contains("{") || selector.contains("}") { continue }
                if unsupportedCosmeticTokens.contains(where: { selector.contains($0) }) { continue }

                var trigger: [String: Any] = ["url-filter": ".*"]
                if !domainPart.isEmpty {
                    let parsed = parseCosmeticDomains(domainPart)
                    if !parsed.include.isEmpty {
                        trigger["if-domain"] = parsed.include
                    } else if !parsed.exclude.isEmpty {
                        trigger["unless-domain"] = parsed.exclude
                    } else {
                        // CRITICAL: Never leak a domain-scoped cosmetic rule as a global rule!
                        continue
                    }
                }
                let key = "css|\(domainPart)|\(selector)"
                if seen.insert(key).inserted {
                    rules.append([
                        "trigger": trigger,
                        "action": ["type": "css-display-none", "selector": selector],
                    ])
                }
                continue
            }

            // Exception rule: @@||domain.com^
            var isException = false
            var work = line
            if work.hasPrefix("@@") {
                isException = true
                work = String(work.dropFirst(2))
            }

            // Hosts file syntax: 0.0.0.0 example.com or 127.0.0.1 example.com
            if work.hasPrefix("0.0.0.0 ") || work.hasPrefix("127.0.0.1 ") {
                let parts = work.split(whereSeparator: \.isWhitespace)
                if parts.count >= 2 {
                    let domain = sanitizeDomain(String(parts[1]))
                    if let domain, let pattern = domainBlockRegex(domain) {
                        let key = "blk|\(pattern)"
                        if seen.insert(key).inserted {
                            rules.append([
                                "trigger": ["url-filter": pattern],
                                "action": ["type": "block"],
                            ])
                        }
                    }
                }
                continue
            }

            // Split options after `$`
            var filterBody = work
            var optionsPart = ""
            if let dollarIdx = work.lastIndex(of: "$") {
                filterBody = String(work[..<dollarIdx])
                optionsPart = String(work[work.index(after: dollarIdx)...])
            }

            // Skip unsupported scriptlet/redirect/badfilter modifiers
            if !optionsPart.isEmpty {
                let lowerOpt = optionsPart.lowercased()
                if lowerOpt.contains("redirect") || lowerOpt.contains("csp=") ||
                    lowerOpt.contains("removeparam") || lowerOpt.contains("badfilter") ||
                    lowerOpt.contains("replace=") || lowerOpt.contains("rewrite=") ||
                    lowerOpt.contains("elemhide") || lowerOpt.contains("generichide") ||
                    lowerOpt.contains("popup") {
                    continue
                }
            }

            // Pure domain anchor: ||example.com^ or ||example.com/path
            guard let urlFilter = buildURLFilter(from: filterBody), isASCII(urlFilter) else {
                continue
            }

            var trigger: [String: Any] = ["url-filter": urlFilter]
            if !optionsPart.isEmpty {
                guard applyOptions(optionsPart, to: &trigger) else { continue }
            }

            let actionType = isException ? "ignore-previous-rules" : "block"
            let key = "\(actionType)|\(urlFilter)|\(optionsPart)"
            if seen.insert(key).inserted {
                rules.append([
                    "trigger": trigger,
                    "action": ["type": actionType],
                ])
            }
        }

        // Ensure valid non-empty rule array
        if rules.isEmpty {
            return nil
        }

        guard let data = try? JSONSerialization.data(withJSONObject: rules, options: []) else {
            return nil
        }
        return (data, rules.count)
    }

    static func buildCustomRulesJSON(blockedDomains: [String], whitelistedDomains: [String]) -> Data? {
        var rules: [[String: Any]] = []

        for raw in blockedDomains {
            guard let domain = sanitizeDomain(raw), let pattern = domainBlockRegex(domain) else { continue }
            rules.append([
                "trigger": ["url-filter": pattern],
                "action": ["type": "block"],
            ])
        }

        for raw in whitelistedDomains {
            guard let domain = sanitizeDomain(raw) else { continue }
            rules.append([
                "trigger": [
                    "url-filter": ".*",
                    "if-domain": ["*\(domain)"],
                ],
                "action": ["type": "ignore-previous-rules"],
            ])
        }

        guard !rules.isEmpty else { return nil }
        return try? JSONSerialization.data(withJSONObject: rules, options: [])
    }

    static func sanitizeDomain(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.isEmpty || s.contains("#") { return nil }
        if s.hasPrefix("http://") { s = String(s.dropFirst(7)) }
        if s.hasPrefix("https://") { s = String(s.dropFirst(8)) }
        if s.hasPrefix("*.") { s = String(s.dropFirst(2)) }
        if s.hasPrefix("*") { s = String(s.dropFirst(1)) }
        if let slash = s.firstIndex(of: "/") { s = String(s[..<slash]) }
        if let colon = s.firstIndex(of: ":") { s = String(s[..<colon]) }
        if s.hasPrefix("www.") { s = String(s.dropFirst(4)) }
        guard s.contains("."), s.count >= 4, s.count <= 200, isASCII(s) else { return nil }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789.-")
        guard s.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        guard s != "localhost", !s.hasPrefix("."), !s.hasSuffix(".") else { return nil }
        return s
    }

    private static func domainBlockRegex(_ domain: String) -> String? {
        let escaped = domain.replacingOccurrences(of: ".", with: "\\.")
        return "^https?://([a-z0-9-]+\\.)*\(escaped)([/:?#]|$)"
    }

    private static func buildURLFilter(from body: String) -> String? {
        var s = body.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty, s.count <= 220, isASCII(s) else { return nil }
        // Skip raw regex filters /.../; WebKit regex syntax differs from JS regex
        if s.hasPrefix("/") && s.hasSuffix("/") && s.count > 2 { return nil }

        if s.hasPrefix("||") {
            let rest = String(s.dropFirst(2))
            if rest.hasSuffix("^"), let domain = sanitizeDomain(String(rest.dropLast())) {
                return domainBlockRegex(domain)
            }
            // Domain + path form
            if let sepIdx = rest.firstIndex(where: { $0 == "/" || $0 == "^" || $0 == "?" }) {
                let domPart = String(rest[..<sepIdx])
                guard let cleanDom = sanitizeDomain(domPart) else { return nil }
                let tail = String(rest[sepIdx...])
                let escapedDom = cleanDom.replacingOccurrences(of: ".", with: "\\.")
                let escapedTail = escapeWildcardPattern(tail)
                return "^https?://([a-z0-9-]+\\.)*\(escapedDom)\(escapedTail)"
            }
            if let cleanDom = sanitizeDomain(rest) {
                return domainBlockRegex(cleanDom)
            }
            return nil
        }

        // Ignore overly generic short patterns
        guard s.count >= 8 else { return nil }
        s = escapeWildcardPattern(s)
        guard isASCII(s), !s.isEmpty else { return nil }
        return s
    }

    private static func escapeWildcardPattern(_ input: String) -> String {
        var out = ""
        out.reserveCapacity(input.count + 16)
        for ch in input {
            switch ch {
            case ".", "+", "?", "(", ")", "[", "]", "{", "}", "\\", "$":
                out.append("\\")
                out.append(ch)
            case "*":
                out.append(".*")
            case "^":
                out.append("([/:?#]|$)")
            case "|":
                break
            default:
                out.append(ch)
            }
        }
        return out
    }

    private static func parseCosmeticDomains(_ raw: String) -> (include: [String], exclude: [String]) {
        var inc: [String] = []
        var exc: [String] = []
        for token in raw.split(separator: ",") {
            let t = token.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("~") {
                if let d = sanitizeDomain(String(t.dropFirst())) {
                    exc.append("*\(d)")
                }
            } else if let d = sanitizeDomain(t) {
                inc.append("*\(d)")
            }
        }
        return (inc, exc)
    }

    private static func applyOptions(_ rawOptions: String, to trigger: inout [String: Any]) -> Bool {
        var resourceTypes: [String] = []
        var ifDomains: [String] = []
        var unlessDomains: [String] = []
        var hadDomainOption = false
        var thirdParty: Bool? = nil

        for part in rawOptions.split(separator: ",") {
            let opt = part.trimmingCharacters(in: .whitespaces).lowercased()
            switch opt {
            case "third-party", "3p":
                thirdParty = true
            case "~third-party", "first-party", "1p":
                thirdParty = false
            case "script":
                resourceTypes.append("script")
            case "image":
                resourceTypes.append("image")
            case "stylesheet", "css":
                resourceTypes.append("style-sheet")
            case "xmlhttprequest", "xhr":
                resourceTypes.append("raw")
            case "subdocument", "frame":
                resourceTypes.append("document")
            case "font":
                resourceTypes.append("font")
            case "media":
                resourceTypes.append("media")
            default:
                if opt.hasPrefix("domain=") {
                    hadDomainOption = true
                    let doms = opt.dropFirst(7).split(separator: "|")
                    for d in doms {
                        let ds = String(d)
                        if ds.hasPrefix("~"), let clean = sanitizeDomain(String(ds.dropFirst())) {
                            unlessDomains.append("*\(clean)")
                        } else if let clean = sanitizeDomain(ds) {
                            ifDomains.append("*\(clean)")
                        }
                    }
                }
            }
        }

        // Never leak a domain-scoped network rule as a global block if its domain(s) couldn't be parsed
        if hadDomainOption && ifDomains.isEmpty && unlessDomains.isEmpty {
            return false
        }

        if let tp = thirdParty {
            trigger["load-type"] = [tp ? "third-party" : "first-party"]
        }
        if !resourceTypes.isEmpty {
            trigger["resource-type"] = Array(Set(resourceTypes))
        }
        if !ifDomains.isEmpty {
            trigger["if-domain"] = Array(Set(ifDomains))
        } else if !unlessDomains.isEmpty {
            trigger["unless-domain"] = Array(Set(unlessDomains))
        }
        return true
    }

    private static func isASCII(_ s: String) -> Bool {
        s.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value <= 0x7E }
    }
}
