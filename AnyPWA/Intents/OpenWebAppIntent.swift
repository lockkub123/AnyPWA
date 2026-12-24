import AppIntents
import Foundation

extension Notification.Name {
    static let anypwaOpenWebApp = Notification.Name("com.anypwa.openWebApp")
}

struct WebAppEntity: AppEntity, Identifiable, Sendable {
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Web App")
    static var defaultQuery = WebAppEntityQuery()

    let id: UUID
    let name: String
    let host: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(host)"
        )
    }
}

struct WebAppEntityQuery: EntityQuery {
    func entities(for identifiers: [WebAppEntity.ID]) async throws -> [WebAppEntity] {
        let all = await loadAllEntities()
        let set = Set(identifiers)
        return all.filter { set.contains($0.id) }
    }

    func suggestedEntities() async throws -> [WebAppEntity] {
        await loadAllEntities()
    }

    func defaultResult() async -> WebAppEntity? {
        await loadAllEntities().first
    }

    @MainActor
    private func loadAllEntities() -> [WebAppEntity] {
        WebAppStore.loadPersistedApps().map {
            WebAppEntity(id: $0.id, name: $0.name, host: $0.displayHost)
        }
    }
}

struct OpenWebAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Web App"
    static var description = IntentDescription("Opens a saved AnyPWA web app directly in ad-free fullscreen mode.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Web App")
    var app: WebAppEntity

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            UserDefaults.standard.set(app.id.uuidString, forKey: "anypwa.pendingDeepLinkID")
            NotificationCenter.default.post(
                name: .anypwaOpenWebApp,
                object: nil,
                userInfo: ["id": app.id.uuidString]
            )
        }
        return .result()
    }
}

struct AnyPWAShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenWebAppIntent(),
            phrases: [
                "Open \(\.$app) in \(.applicationName)",
                "Launch \(\.$app) in \(.applicationName)",
            ],
            shortTitle: "Open Web App",
            systemImageName: "play.circle.fill"
        )
    }
}
