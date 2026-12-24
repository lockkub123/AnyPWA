import Foundation

enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case system
    case th
    case en

    var id: String { rawValue }

    var resolvedCode: String {
        switch self {
        case .th:
            return "th"
        case .en:
            return "en"
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return preferred.hasPrefix("th") ? "th" : "en"
        }
    }

    var displayName: String {
        switch self {
        case .system:
            return resolvedCode == "th" ? "ตามระบบ" : "System"
        case .th:
            return "ไทย"
        case .en:
            return "English"
        }
    }
}

enum L10n {
    static func t(_ th: String, _ en: String, lang: AppLanguage) -> String {
        lang.resolvedCode == "th" ? th : en
    }

    static func t(_ th: String, _ en: String, isThai: Bool) -> String {
        isThai ? th : en
    }
}
