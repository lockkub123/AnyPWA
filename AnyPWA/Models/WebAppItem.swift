import Foundation
import WebKit

enum UserAgentMode: String, CaseIterable, Codable, Identifiable {
    case ytmOptimized
    case mobileSafari
    case desktopSafari
    case ipadSafari

    var id: String { rawValue }

    var userAgentString: String {
        switch self {
        case .ytmOptimized, .desktopSafari:
            return "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15"
        case .mobileSafari:
            return "Mozilla/5.0 (iPhone; CPU iPhone OS 18_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Mobile/15E148 Safari/604.1"
        case .ipadSafari:
            return "Mozilla/5.0 (iPad; CPU OS 18_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Mobile/15E148 Safari/604.1"
        }
    }

    var preferredContentMode: WKWebpagePreferences.ContentMode {
        switch self {
        case .ytmOptimized, .mobileSafari:
            return .mobile
        case .desktopSafari:
            return .desktop
        case .ipadSafari:
            return .recommended
        }
    }

    func title(lang: AppLanguage) -> String {
        switch self {
        case .ytmOptimized:
            return L10n.t("YouTube Music แนะนำ", "YouTube Music Optimized", lang: lang)
        case .mobileSafari:
            return L10n.t("มือถือ (iPhone Safari)", "Mobile (iPhone Safari)", lang: lang)
        case .desktopSafari:
            return L10n.t("เดสก์ท็อป (Mac Safari)", "Desktop (Mac Safari)", lang: lang)
        case .ipadSafari:
            return L10n.t("แท็บเล็ต (iPad Safari)", "Tablet (iPad Safari)", lang: lang)
        }
    }

    func subtitle(lang: AppLanguage) -> String {
        switch self {
        case .ytmOptimized:
            return L10n.t(
                "ป้องกันหน้าเด้งไปแอปอื่น + ล็อกอิน Google ได้ + เล่นเบื้องหลังเสถียร",
                "Prevents 'Open App' lockouts + Google login works + stable background audio",
                lang: lang
            )
        case .mobileSafari:
            return L10n.t("หน้าตาเว็บมือถือปกติ", "Standard mobile web layout", lang: lang)
        case .desktopSafari:
            return L10n.t("แสดงหน้าเว็บเต็มแบบคอมพิวเตอร์", "Full desktop site layout", lang: lang)
        case .ipadSafari:
            return L10n.t("หน้าตาเว็บแบบ iPad", "iPad web layout", lang: lang)
        }
    }
}

struct WebAppItem: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var name: String
    var urlString: String
    var iconSymbol: String
    var customIconData: Data?
    var themeColorHex: String
    var userAgentMode: UserAgentMode
    var adBlockEnabled: Bool
    var youtubeAdBlockEnabled: Bool
    var sponsorBlockEnabled: Bool
    var backgroundAudioEnabled: Bool
    var audioOnlyMode: Bool
    var hideBannersEnabled: Bool
    var hideCookieBannersEnabled: Bool
    var isolatedSession: Bool
    var zoomScale: Double
    var createdAt: Date
    var lastOpenedAt: Date?

    init(
        id: UUID = UUID(),
        name: String,
        urlString: String,
        iconSymbol: String = "globe",
        customIconData: Data? = nil,
        themeColorHex: String = "#FF2D55",
        userAgentMode: UserAgentMode = .mobileSafari,
        adBlockEnabled: Bool = true,
        youtubeAdBlockEnabled: Bool = true,
        sponsorBlockEnabled: Bool = true,
        backgroundAudioEnabled: Bool = true,
        audioOnlyMode: Bool = false,
        hideBannersEnabled: Bool = true,
        hideCookieBannersEnabled: Bool = true,
        isolatedSession: Bool = true,
        zoomScale: Double = 1.0,
        createdAt: Date = Date(),
        lastOpenedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.urlString = urlString
        self.iconSymbol = iconSymbol
        self.customIconData = customIconData
        self.themeColorHex = themeColorHex
        self.userAgentMode = userAgentMode
        self.adBlockEnabled = adBlockEnabled
        self.youtubeAdBlockEnabled = youtubeAdBlockEnabled
        self.sponsorBlockEnabled = sponsorBlockEnabled
        self.backgroundAudioEnabled = backgroundAudioEnabled
        self.audioOnlyMode = audioOnlyMode
        self.hideBannersEnabled = hideBannersEnabled
        self.hideCookieBannersEnabled = hideCookieBannersEnabled
        self.isolatedSession = isolatedSession
        self.zoomScale = zoomScale
        self.createdAt = createdAt
        self.lastOpenedAt = lastOpenedAt
    }

    var normalizedURL: URL? {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://") {
            return URL(string: trimmed)
        }
        return URL(string: "https://\(trimmed)")
    }

    var displayHost: String {
        guard let host = normalizedURL?.host else { return urlString }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    var isYouTubeFamily: Bool {
        let host = displayHost.lowercased()
        return host.contains("youtube.com") || host.contains("youtu.be")
    }

    var configSignature: String {
        [
            id.uuidString,
            urlString,
            userAgentMode.rawValue,
            adBlockEnabled ? "1" : "0",
            youtubeAdBlockEnabled ? "1" : "0",
            sponsorBlockEnabled ? "1" : "0",
            backgroundAudioEnabled ? "1" : "0",
            hideBannersEnabled ? "1" : "0",
            hideCookieBannersEnabled ? "1" : "0",
            isolatedSession ? "1" : "0",
        ].joined(separator: "|")
    }

    static let defaultYouTubeMusic = WebAppItem(
        id: UUID(uuidString: "11111111-1111-4111-8111-111111111111") ?? UUID(),
        name: "YouTube Music",
        urlString: "https://music.youtube.com",
        iconSymbol: "music.note",
        themeColorHex: "#FF0033",
        userAgentMode: .ytmOptimized,
        adBlockEnabled: true,
        youtubeAdBlockEnabled: true,
        sponsorBlockEnabled: true,
        backgroundAudioEnabled: true,
        hideBannersEnabled: true,
        hideCookieBannersEnabled: true,
        isolatedSession: true,
        zoomScale: 1.0
    )

    private enum CodingKeys: String, CodingKey {
        case id, name, urlString, iconSymbol, customIconData, themeColorHex
        case userAgentMode, adBlockEnabled, youtubeAdBlockEnabled, sponsorBlockEnabled
        case backgroundAudioEnabled, audioOnlyMode, hideBannersEnabled, hideCookieBannersEnabled
        case isolatedSession, zoomScale, createdAt, lastOpenedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        urlString = try c.decode(String.self, forKey: .urlString)
        iconSymbol = try c.decodeIfPresent(String.self, forKey: .iconSymbol) ?? "globe"
        customIconData = try c.decodeIfPresent(Data.self, forKey: .customIconData)
        themeColorHex = try c.decodeIfPresent(String.self, forKey: .themeColorHex) ?? "#FF2D55"
        userAgentMode = try c.decodeIfPresent(UserAgentMode.self, forKey: .userAgentMode) ?? .mobileSafari
        adBlockEnabled = try c.decodeIfPresent(Bool.self, forKey: .adBlockEnabled) ?? true
        youtubeAdBlockEnabled = try c.decodeIfPresent(Bool.self, forKey: .youtubeAdBlockEnabled) ?? true
        sponsorBlockEnabled = try c.decodeIfPresent(Bool.self, forKey: .sponsorBlockEnabled) ?? true
        backgroundAudioEnabled = try c.decodeIfPresent(Bool.self, forKey: .backgroundAudioEnabled) ?? true
        audioOnlyMode = try c.decodeIfPresent(Bool.self, forKey: .audioOnlyMode) ?? false
        hideBannersEnabled = try c.decodeIfPresent(Bool.self, forKey: .hideBannersEnabled) ?? true
        hideCookieBannersEnabled = try c.decodeIfPresent(Bool.self, forKey: .hideCookieBannersEnabled) ?? true
        isolatedSession = try c.decodeIfPresent(Bool.self, forKey: .isolatedSession) ?? true
        zoomScale = try c.decodeIfPresent(Double.self, forKey: .zoomScale) ?? 1.0
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        lastOpenedAt = try c.decodeIfPresent(Date.self, forKey: .lastOpenedAt)
    }
}

struct WebAppPreset: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let urlString: String
    let iconSymbol: String
    let themeColorHex: String
    let userAgentMode: UserAgentMode
    let isYouTube: Bool

    static let all: [WebAppPreset] = [
        WebAppPreset(
            name: "YouTube Music",
            urlString: "https://music.youtube.com",
            iconSymbol: "music.note",
            themeColorHex: "#FF0033",
            userAgentMode: .ytmOptimized,
            isYouTube: true
        ),
        WebAppPreset(
            name: "YouTube",
            urlString: "https://m.youtube.com",
            iconSymbol: "play.rectangle.fill",
            themeColorHex: "#FF2D55",
            userAgentMode: .mobileSafari,
            isYouTube: true
        ),
        WebAppPreset(
            name: "Spotify",
            urlString: "https://open.spotify.com",
            iconSymbol: "waveform",
            themeColorHex: "#1DB954",
            userAgentMode: .desktopSafari,
            isYouTube: false
        ),
        WebAppPreset(
            name: "SoundCloud",
            urlString: "https://soundcloud.com",
            iconSymbol: "cloud.fill",
            themeColorHex: "#FF5500",
            userAgentMode: .mobileSafari,
            isYouTube: false
        ),
        WebAppPreset(
            name: "Twitch",
            urlString: "https://www.twitch.tv",
            iconSymbol: "tv.fill",
            themeColorHex: "#9146FF",
            userAgentMode: .mobileSafari,
            isYouTube: false
        ),
        WebAppPreset(
            name: "X",
            urlString: "https://x.com",
            iconSymbol: "at",
            themeColorHex: "#1DA1F2",
            userAgentMode: .mobileSafari,
            isYouTube: false
        ),
        WebAppPreset(
            name: "Reddit",
            urlString: "https://www.reddit.com",
            iconSymbol: "bubble.left.and.text.bubble.right.fill",
            themeColorHex: "#FF4500",
            userAgentMode: .mobileSafari,
            isYouTube: false
        ),
        WebAppPreset(
            name: "Pantip",
            urlString: "https://pantip.com",
            iconSymbol: "text.bubble.fill",
            themeColorHex: "#6C5CE7",
            userAgentMode: .mobileSafari,
            isYouTube: false
        ),
        WebAppPreset(
            name: "ChatGPT",
            urlString: "https://chatgpt.com",
            iconSymbol: "sparkles",
            themeColorHex: "#10A37F",
            userAgentMode: .mobileSafari,
            isYouTube: false
        ),
        WebAppPreset(
            name: "Notion",
            urlString: "https://www.notion.so",
            iconSymbol: "doc.text.fill",
            themeColorHex: "#5E5CE6",
            userAgentMode: .mobileSafari,
            isYouTube: false
        ),
    ]
}

enum IconPalette {
    static let symbols: [String] = [
        "music.note", "music.note.list", "headphones", "waveform",
        "play.rectangle.fill", "play.circle.fill", "tv.fill", "radio.fill",
        "globe", "safari.fill", "sparkles", "bolt.fill",
        "flame.fill", "star.fill", "heart.fill", "bookmark.fill",
        "newspaper.fill", "book.fill", "doc.text.fill", "note.text",
        "message.fill", "bubble.left.and.text.bubble.right.fill", "at", "cart.fill",
        "gamecontroller.fill", "cloud.fill", "film.fill", "camera.fill",
    ]

    static let hexColors: [String] = [
        "#FF0033", "#FF2D55", "#FF5500", "#FF9500",
        "#1DB954", "#10A37F", "#00B8D9", "#007AFF",
        "#5E5CE6", "#9146FF", "#AF52DE", "#2C2C38",
    ]
}
