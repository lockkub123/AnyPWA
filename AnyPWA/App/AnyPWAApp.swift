import SwiftUI

@main
struct AnyPWAApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @State private var store = WebAppStore()
    @State private var settings = AppSettings()
    @State private var adBlockEngine = AdBlockEngine.shared
    @State private var activeAppID: UUID?
    @State private var didPerformInitialLaunch = false

    var body: some Scene {
        WindowGroup {
            Group {
                if let appID = activeAppID,
                   let binding = bindingForApp(id: appID) {
                    BrowserContainerView(
                        app: binding,
                        store: store,
                        adBlockEngine: adBlockEngine,
                        settings: settings,
                        onGoHome: {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                activeAppID = nil
                            }
                        }
                    )
                    .transition(.opacity)
                } else {
                    HomeView(
                        store: store,
                        adBlockEngine: adBlockEngine,
                        settings: settings,
                        onOpenApp: { item in
                            openApp(id: item.id)
                        }
                    )
                    .transition(.opacity)
                }
            }
            .preferredColorScheme(settings.appearance.colorScheme)
            .task {
                if !didPerformInitialLaunch {
                    didPerformInitialLaunch = true
                    // Always compile/load local cached AdBlock rules BEFORE opening any web app
                    await adBlockEngine.prepareLocalRules()
                    handlePendingDeepLink()
                    if activeAppID == nil && settings.autoOpenLastApp,
                       let lastID = store.lastOpenedAppID,
                       store.app(with: lastID) != nil {
                        activeAppID = lastID
                    }
                    if settings.autoUpdateFiltersOnLaunch {
                        Task {
                            await adBlockEngine.refreshRemoteListsIfStale()
                        }
                    }
                }
            }
            .onOpenURL { url in
                handleDeepLink(url: url)
            }
            .onReceive(NotificationCenter.default.publisher(for: .anypwaOpenWebApp)) { notification in
                if let raw = notification.userInfo?["id"] as? String,
                   let uuid = UUID(uuidString: raw) {
                    UserDefaults.standard.removeObject(forKey: "anypwa.pendingDeepLinkID")
                    openApp(id: uuid)
                }
            }
        }
    }

    private func bindingForApp(id: UUID) -> Binding<WebAppItem>? {
        guard store.apps.contains(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { store.apps.first(where: { $0.id == id }) ?? .defaultYouTubeMusic },
            set: { updated in store.update(updated) }
        )
    }

    private func openApp(id: UUID) {
        guard store.app(with: id) != nil else { return }
        store.markOpened(id)
        withAnimation(.easeInOut(duration: 0.22)) {
            activeAppID = id
        }
    }

    private func handlePendingDeepLink() {
        if let raw = UserDefaults.standard.string(forKey: "anypwa.pendingDeepLinkID"),
           let uuid = UUID(uuidString: raw) {
            UserDefaults.standard.removeObject(forKey: "anypwa.pendingDeepLinkID")
            openApp(id: uuid)
        }
    }

    private func handleDeepLink(url: URL) {
        guard url.scheme?.lowercased() == "anypwa" else { return }
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        if let idValue = comps?.queryItems?.first(where: { $0.name == "id" })?.value,
           let uuid = UUID(uuidString: idValue) {
            openApp(id: uuid)
        } else if let rawURL = comps?.queryItems?.first(where: { $0.name == "url" })?.value {
            if let existing = store.apps.first(where: { $0.urlString.lowercased() == rawURL.lowercased() }) {
                openApp(id: existing.id)
            }
        }
    }
}
