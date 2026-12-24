import Foundation

struct AdBlockFilterList: Identifiable, Codable, Equatable {
    var id: String
    var nameTh: String
    var nameEn: String
    var descriptionTh: String
    var descriptionEn: String
    var urlString: String
    var isBuiltIn: Bool
    var isEnabled: Bool
    var ruleCount: Int
    var lastUpdated: Date?
    var isCustom: Bool

    func name(lang: AppLanguage) -> String {
        L10n.t(nameTh, nameEn, lang: lang)
    }

    func description(lang: AppLanguage) -> String {
        L10n.t(descriptionTh, descriptionEn, lang: lang)
    }

    static let builtInID = "builtin-core-shield"

    static let defaults: [AdBlockFilterList] = [
        AdBlockFilterList(
            id: builtInID,
            nameTh: "Core Shield (ในตัวแอป)",
            nameEn: "Core Shield (Built-in)",
            descriptionTh: "บล็อกเครือข่ายโฆษณา YouTube / YouTube Music แบนเนอร์ และตัวติดตาม ทำงานได้ทันทีแม้ออฟไลน์",
            descriptionEn: "Blocks major ad networks, YouTube / YouTube Music ads, banners, and trackers offline out of the box",
            urlString: "",
            isBuiltIn: true,
            isEnabled: true,
            ruleCount: 0,
            lastUpdated: nil,
            isCustom: false
        ),
        AdBlockFilterList(
            id: "adguard-mobile",
            nameTh: "AdGuard โฆษณามือถือ",
            nameEn: "AdGuard Mobile Ads",
            descriptionTh: "เน้นบล็อกโฆษณาและป๊อปอัปบนเว็บมือถือ",
            descriptionEn: "Targets mobile web ads, popups, and redirect scripts",
            urlString: "https://filters.adtidy.org/extension/safari/filters/11_optimized.txt",
            isBuiltIn: false,
            isEnabled: true,
            ruleCount: 0,
            lastUpdated: nil,
            isCustom: false
        ),
        AdBlockFilterList(
            id: "adguard-base",
            nameTh: "AdGuard พื้นฐาน",
            nameEn: "AdGuard Base Ads",
            descriptionTh: "ชุดกรองโฆษณาหลักครอบคลุมเว็บไซต์ทั่วโลก",
            descriptionEn: "Comprehensive base filter list for web ads",
            urlString: "https://filters.adtidy.org/extension/safari/filters/2_optimized.txt",
            isBuiltIn: false,
            isEnabled: true,
            ruleCount: 0,
            lastUpdated: nil,
            isCustom: false
        ),
        AdBlockFilterList(
            id: "adguard-annoyances",
            nameTh: "AdGuard ซ่อนแบนเนอร์ & ป๊อปอัป",
            nameEn: "AdGuard Annoyances & Banners",
            descriptionTh: "ซ่อนแบนเนอร์คุกกี้ ป๊อปอัปชวนโหลดแอป และแถบแจ้งเตือนน่ารำคาญ",
            descriptionEn: "Hides cookie notices, app-install banners, and sticky overlays",
            urlString: "https://filters.adtidy.org/extension/safari/filters/14_optimized.txt",
            isBuiltIn: false,
            isEnabled: true,
            ruleCount: 0,
            lastUpdated: nil,
            isCustom: false
        ),
        AdBlockFilterList(
            id: "peter-lowe",
            nameTh: "Peter Lowe's Ad & Tracking",
            nameEn: "Peter Lowe's Ad & Tracking",
            descriptionTh: "รายชื่อโดเมนโฆษณาและตัวติดตามขนาดเล็ก เร็ว แม่นยำ",
            descriptionEn: "Lightweight, high-accuracy list of ad and tracking servers",
            urlString: "https://pgl.yoyo.org/adservers/serverlist.php?hostformat=adblockplus&showintro=0&mimetype=plaintext",
            isBuiltIn: false,
            isEnabled: true,
            ruleCount: 0,
            lastUpdated: nil,
            isCustom: false
        ),
        AdBlockFilterList(
            id: "easyprivacy",
            nameTh: "EasyPrivacy",
            nameEn: "EasyPrivacy",
            descriptionTh: "ป้องกันการติดตามพฤติกรรมและสคริปต์วิเคราะห์ผู้ใช้",
            descriptionEn: "Blocks analytics, telemetry, and cross-site trackers",
            urlString: "https://easylist.to/easylist/easyprivacy.txt",
            isBuiltIn: false,
            isEnabled: true,
            ruleCount: 0,
            lastUpdated: nil,
            isCustom: false
        ),
        AdBlockFilterList(
            id: "easylist",
            nameTh: "EasyList (เสริม)",
            nameEn: "EasyList (Optional)",
            descriptionTh: "ลิสต์บล็อกโฆษณามาตรฐานขนาดใหญ่ (เปิดเพิ่มได้หากต้องการ)",
            descriptionEn: "Large classic ad-blocking list (optional)",
            urlString: "https://easylist.to/easylist/easylist.txt",
            isBuiltIn: false,
            isEnabled: false,
            ruleCount: 0,
            lastUpdated: nil,
            isCustom: false
        ),
        AdBlockFilterList(
            id: "ublock-filters",
            nameTh: "uBlock Origin Filters (เสริม)",
            nameEn: "uBlock Origin Filters (Optional)",
            descriptionTh: "กฎขั้นสูงจากชุมชน uBlock Origin",
            descriptionEn: "Community-maintained rules from uBlock Origin",
            urlString: "https://ublockorigin.github.io/uAssets/filters/filters.txt",
            isBuiltIn: false,
            isEnabled: false,
            ruleCount: 0,
            lastUpdated: nil,
            isCustom: false
        ),
    ]
}
