import Foundation
import Observation
import SwiftUI

enum ControlStyle: String, CaseIterable, Codable, Identifiable {
    case floatingPill
    case gestureOnly

    var id: String { rawValue }

    func title(lang: AppLanguage) -> String {
        switch self {
        case .floatingPill:
            return L10n.t("ปุ่มจิ๋วลอยขอบจอ", "Floating Edge Pill", lang: lang)
        case .gestureOnly:
            return L10n.t("ซ่อนหมด (แตะ 3 นิ้วเปิดเมนู)", "Hidden (3-Finger Tap Menu)", lang: lang)
        }
    }

    func subtitle(lang: AppLanguage) -> String {
        switch self {
        case .floatingPill:
            return L10n.t(
                "ลากขึ้น-ลงและชิดซ้าย/ขวาได้ จางลงอัตโนมัติไม่เกะกะ",
                "Draggable edge dot that fades quietly when idle",
                lang: lang
            )
        case .gestureOnly:
            return L10n.t(
                "เต็มจอ 100% ไร้ปุ่มและแบนเนอร์ แตะ 3 นิ้วพร้อมกันเพื่อเปิดเมนู",
                "100% pure fullscreen with zero UI; tap with 3 fingers for menu",
                lang: lang
            )
        }
    }
}

enum AppAppearance: String, CaseIterable, Codable, Identifiable {
    case system
    case dark
    case light

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }

    func title(lang: AppLanguage) -> String {
        switch self {
        case .system: return L10n.t("ตามระบบ", "System", lang: lang)
        case .dark: return L10n.t("โหมดมืด", "Dark", lang: lang)
        case .light: return L10n.t("โหมดสว่าง", "Light", lang: lang)
        }
    }
}

@MainActor
@Observable
final class AppSettings {
    private enum Keys {
        static let language = "anypwa.settings.language"
        static let appearance = "anypwa.settings.appearance"
        static let controlStyle = "anypwa.settings.controlStyle"
        static let autoOpenLastApp = "anypwa.settings.autoOpenLastApp"
        static let pillOpacity = "anypwa.settings.pillOpacity"
        static let pillOnRightEdge = "anypwa.settings.pillOnRightEdge"
        static let pillYRatio = "anypwa.settings.pillYRatio"
        static let autoUpdateFiltersOnLaunch = "anypwa.settings.autoUpdateFiltersOnLaunch"
        static let totalBlockedCount = "anypwa.stats.totalBlockedCount"
    }

    private let defaults: UserDefaults

    var language: AppLanguage {
        didSet { defaults.set(language.rawValue, forKey: Keys.language) }
    }

    var appearance: AppAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) }
    }

    var controlStyle: ControlStyle {
        didSet { defaults.set(controlStyle.rawValue, forKey: Keys.controlStyle) }
    }

    var autoOpenLastApp: Bool {
        didSet { defaults.set(autoOpenLastApp, forKey: Keys.autoOpenLastApp) }
    }

    var pillOpacity: Double {
        didSet { defaults.set(pillOpacity, forKey: Keys.pillOpacity) }
    }

    var pillOnRightEdge: Bool {
        didSet { defaults.set(pillOnRightEdge, forKey: Keys.pillOnRightEdge) }
    }

    var pillYRatio: Double {
        didSet { defaults.set(pillYRatio, forKey: Keys.pillYRatio) }
    }

    var autoUpdateFiltersOnLaunch: Bool {
        didSet { defaults.set(autoUpdateFiltersOnLaunch, forKey: Keys.autoUpdateFiltersOnLaunch) }
    }

    var totalBlockedCount: Int {
        didSet { defaults.set(totalBlockedCount, forKey: Keys.totalBlockedCount) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.language = AppLanguage(rawValue: defaults.string(forKey: Keys.language) ?? "") ?? .system
        self.appearance = AppAppearance(rawValue: defaults.string(forKey: Keys.appearance) ?? "") ?? .dark
        self.controlStyle = ControlStyle(rawValue: defaults.string(forKey: Keys.controlStyle) ?? "") ?? .floatingPill
        self.autoOpenLastApp = defaults.object(forKey: Keys.autoOpenLastApp) as? Bool ?? false
        let storedOpacity = defaults.object(forKey: Keys.pillOpacity) as? Double ?? 0.52
        self.pillOpacity = max(0.18, min(1.0, storedOpacity))
        self.pillOnRightEdge = defaults.object(forKey: Keys.pillOnRightEdge) as? Bool ?? true
        let storedY = defaults.object(forKey: Keys.pillYRatio) as? Double ?? 0.72
        self.pillYRatio = max(0.12, min(0.88, storedY))
        self.autoUpdateFiltersOnLaunch = defaults.object(forKey: Keys.autoUpdateFiltersOnLaunch) as? Bool ?? true
        self.totalBlockedCount = defaults.integer(forKey: Keys.totalBlockedCount)
    }

    func incrementBlocked(by count: Int = 1) {
        guard count > 0 else { return }
        totalBlockedCount += count
    }

    func resetBlockedCount() {
        totalBlockedCount = 0
    }
}
