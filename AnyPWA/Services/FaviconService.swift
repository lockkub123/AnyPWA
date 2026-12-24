import Foundation

enum FaviconService {
    static func fetchIconData(for urlString: String) async -> Data? {
        guard let url = normalize(urlString), let host = url.host else { return nil }

        // 1. Try common high-res apple-touch-icon directly
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = "/apple-touch-icon.png"
        if let touchURL = components.url,
           let data = await downloadValidImage(from: touchURL),
           data.count > 1000 {
            return data
        }

        // 2. Try Google high-res favicon service fallback
        if let googleURL = URL(string: "https://www.google.com/s2/favicons?sz=256&domain=\(host)"),
           let data = await downloadValidImage(from: googleURL),
           data.count > 400 {
            return data
        }

        return nil
    }

    private static func downloadValidImage(from url: URL) async -> Data? {
        do {
            let req = URLRequest(url: url, timeoutInterval: 8)
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode) else {
                return nil
            }
            let mime = http.mimeType?.lowercased() ?? ""
            if mime.starts(with: "image/") || data.count > 800 {
                return data
            }
            return nil
        } catch {
            return nil
        }
    }

    private static func normalize(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://") {
            return URL(string: trimmed)
        }
        return URL(string: "https://\(trimmed)")
    }
}
