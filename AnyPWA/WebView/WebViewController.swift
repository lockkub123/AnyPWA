import Foundation
import Observation
import SwiftUI
import UIKit
import WebKit

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

@MainActor
@Observable
final class WebViewState {
    var canGoBack = false
    var canGoForward = false
    var isLoading = false
    var estimatedProgress: Double = 0
    var currentURL: URL?
    var pageTitle: String = ""
    var sessionBlockedCount: Int = 0
    var themeColorHex: String = "#030303"
    var popupWebView: WKWebView?

    weak var webView: WKWebView?

    func goBack() {
        webView?.goBack()
    }

    func goForward() {
        webView?.goForward()
    }

    func reload() {
        if let webView {
            if webView.url == nil, let url = currentURL {
                webView.load(URLRequest(url: url))
            } else {
                webView.reload()
            }
        }
    }

    func load(url: URL) {
        webView?.load(URLRequest(url: url))
    }

    func applyZoom(_ scale: Double) {
        let clamped = max(0.75, min(1.5, scale))
        webView?.evaluateJavaScript("window.__anypwaSetZoom && window.__anypwaSetZoom(\(clamped));", completionHandler: nil)
    }

    func setAudioOnly(_ enabled: Bool) {
        let flag = enabled ? "true" : "false"
        webView?.evaluateJavaScript("window.__anypwaSetAudioOnly && window.__anypwaSetAudioOnly(\(flag));", completionHandler: nil)
    }

    func playMedia() {
        webView?.evaluateJavaScript("window.__anypwaMediaControl && window.__anypwaMediaControl('play');", completionHandler: nil)
    }

    func pauseMedia() {
        webView?.evaluateJavaScript("window.__anypwaMediaControl && window.__anypwaMediaControl('pause');", completionHandler: nil)
    }

    func togglePlayPause() {
        webView?.evaluateJavaScript("window.__anypwaMediaControl && window.__anypwaMediaControl('toggle');", completionHandler: nil)
    }

    func nextTrack() {
        webView?.evaluateJavaScript("window.__anypwaMediaControl && window.__anypwaMediaControl('next');", completionHandler: nil)
    }

    func previousTrack() {
        webView?.evaluateJavaScript("window.__anypwaMediaControl && window.__anypwaMediaControl('prev');", completionHandler: nil)
    }

    func notifyBackgroundTransition() {
        webView?.evaluateJavaScript("window.__anypwaOnBackground && window.__anypwaOnBackground();", completionHandler: nil)
    }

    func resumeAfterInterruption() {
        webView?.evaluateJavaScript("window.__anypwaMediaControl && window.__anypwaMediaControl('resumeIfWasPlaying');", completionHandler: nil)
    }

    func closePopup() {
        popupWebView?.stopLoading()
        popupWebView?.removeFromSuperview()
        popupWebView = nil
    }
}

struct PWAWebView: UIViewRepresentable {
    let app: WebAppItem
    let ruleLists: [WKContentRuleList]
    let state: WebViewState
    let onAdBlocked: (Int) -> Void
    let onThreeFingerTap: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()

        // Isolated per-app cookie & storage container (iOS 17+)
        if app.isolatedSession {
            config.websiteDataStore = WKWebsiteDataStore(forIdentifier: app.id)
        } else {
            config.websiteDataStore = .default()
        }

        // Media & background audio capabilities
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.allowsAirPlayForMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.suppressesIncrementalRendering = false

        let prefs = WKWebpagePreferences()
        prefs.preferredContentMode = app.userAgentMode.preferredContentMode
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs

        let controller = WKUserContentController()
        let weakHandler = WeakScriptMessageHandler(delegate: context.coordinator)
        controller.add(weakHandler, name: "anypwa")

        // Attach WebKit declarative content blocker lists
        if app.adBlockEnabled {
            for ruleList in ruleLists {
                controller.add(ruleList)
            }
        }

        // Inject user scripts
        if app.backgroundAudioEnabled {
            controller.addUserScript(
                WKUserScript(
                    source: ScriptLibrary.backgroundAudioScript,
                    injectionTime: .atDocumentStart,
                    forMainFrameOnly: false
                )
            )
        }

        if app.adBlockEnabled && app.youtubeAdBlockEnabled {
            controller.addUserScript(
                WKUserScript(
                    source: ScriptLibrary.youtubeAdBlockScript,
                    injectionTime: .atDocumentStart,
                    forMainFrameOnly: false
                )
            )
        }

        if app.adBlockEnabled && app.sponsorBlockEnabled {
            controller.addUserScript(
                WKUserScript(
                    source: ScriptLibrary.sponsorBlockScript,
                    injectionTime: .atDocumentEnd,
                    forMainFrameOnly: true
                )
            )
        }

        if app.hideBannersEnabled || app.hideCookieBannersEnabled {
            controller.addUserScript(
                WKUserScript(
                    source: ScriptLibrary.bannerAndPopupBlockerScript(
                        hideBanners: app.hideBannersEnabled,
                        hideCookies: app.hideCookieBannersEnabled
                    ),
                    injectionTime: .atDocumentStart,
                    forMainFrameOnly: false
                )
            )
        }

        controller.addUserScript(
            WKUserScript(
                source: ScriptLibrary.pwaPolishScript(zoomScale: app.zoomScale, audioOnlyMode: app.audioOnlyMode),
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            )
        )

        config.userContentController = controller

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = app.userAgentMode.userAgentString
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsLinkPreview = true
        webView.isOpaque = true

        let initialHex = app.isYouTubeFamily ? "#030303" : "#0D0D12"
        let bg = UIColor(hexString: initialHex)
        webView.backgroundColor = bg
        webView.scrollView.backgroundColor = bg
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic
        webView.scrollView.keyboardDismissMode = .interactive

        // 3-finger tap opens menu even when floating pill is completely hidden
        let threeFingerTap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleThreeFingerTap)
        )
        threeFingerTap.numberOfTouchesRequired = 3
        threeFingerTap.numberOfTapsRequired = 1
        threeFingerTap.cancelsTouchesInView = false
        threeFingerTap.delegate = context.coordinator
        webView.addGestureRecognizer(threeFingerTap)

        context.coordinator.observe(webView: webView)
        state.webView = webView
        state.themeColorHex = initialHex

        if let url = app.normalizedURL {
            state.currentURL = url
            webView.load(URLRequest(url: url))
        }

        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        context.coordinator.parent = self
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.cleanup()
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "anypwa")
        uiView.stopLoading()
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, UIGestureRecognizerDelegate {
        var parent: PWAWebView
        private var observations: [NSKeyValueObservation] = []

        private static let blockedRedirectHosts: [String] = [
            "doubleclick.net",
            "googlesyndication.com",
            "googleadservices.com",
            "popads.net",
            "popcash.net",
            "propellerads.com",
            "adsterra.com",
            "clickadu.com",
            "exoclick.com",
        ]

        private static let oauthHostHints: [String] = [
            "accounts.google.",
            "appleid.apple.com",
            "login.microsoftonline.com",
            "github.com",
            "facebook.com",
            "oauth",
            "auth.",
        ]

        init(parent: PWAWebView) {
            self.parent = parent
        }

        func observe(webView: WKWebView) {
            observations.removeAll()
            observations.append(webView.observe(\.canGoBack, options: [.initial, .new]) { [weak self] wv, _ in
                Task { @MainActor in
                    self?.parent.state.canGoBack = wv.canGoBack
                }
            })
            observations.append(webView.observe(\.canGoForward, options: [.initial, .new]) { [weak self] wv, _ in
                Task { @MainActor in
                    self?.parent.state.canGoForward = wv.canGoForward
                }
            })
            observations.append(webView.observe(\.isLoading, options: [.initial, .new]) { [weak self] wv, _ in
                Task { @MainActor in
                    self?.parent.state.isLoading = wv.isLoading
                }
            })
            observations.append(webView.observe(\.estimatedProgress, options: [.initial, .new]) { [weak self] wv, _ in
                Task { @MainActor in
                    self?.parent.state.estimatedProgress = wv.estimatedProgress
                }
            })
            observations.append(webView.observe(\.url, options: [.initial, .new]) { [weak self] wv, _ in
                Task { @MainActor in
                    self?.parent.state.currentURL = wv.url
                }
            })
            observations.append(webView.observe(\.title, options: [.initial, .new]) { [weak self] wv, _ in
                Task { @MainActor in
                    self?.parent.state.pageTitle = wv.title ?? ""
                }
            })
        }

        func cleanup() {
            observations.removeAll()
        }

        @objc func handleThreeFingerTap() {
            Task { @MainActor in
                self.parent.onThreeFingerTap()
            }
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }

        // MARK: - WKScriptMessageHandler

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "anypwa",
                  let body = message.body as? [String: Any],
                  let type = body["type"] as? String else {
                return
            }

            switch type {
            case "adBlocked":
                let count = body["count"] as? Int ?? 1
                Task { @MainActor in
                    self.parent.state.sessionBlockedCount += count
                    self.parent.onAdBlocked(count)
                }
            case "themeColor":
                if let hex = body["hex"] as? String, hex.hasPrefix("#") {
                    Task { @MainActor in
                        self.parent.state.themeColorHex = hex
                        let color = UIColor(hexString: hex)
                        self.parent.state.webView?.backgroundColor = color
                        self.parent.state.webView?.scrollView.backgroundColor = color
                    }
                }
            case "nowPlaying":
                let title = body["title"] as? String ?? ""
                let artist = body["artist"] as? String ?? ""
                let duration = body["duration"] as? Double ?? 0
                let elapsed = body["elapsed"] as? Double ?? 0
                let isPlaying = body["isPlaying"] as? Bool ?? false
                Task { @MainActor in
                    AudioSessionManager.shared.updateNowPlaying(
                        title: title,
                        artist: artist,
                        duration: duration,
                        elapsed: elapsed,
                        isPlaying: isPlaying
                    )
                }
            default:
                break
            }
        }

        // MARK: - WKNavigationDelegate

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }

            let scheme = url.scheme?.lowercased() ?? ""
            if scheme == "http" || scheme == "https" || scheme == "about" || scheme == "data" || scheme == "blob" {
                // Auto-close OAuth popup once sign-in finishes and redirects back to the main app host
                if let popup = parent.state.popupWebView, webView === popup,
                   let targetHost = url.host?.lowercased(),
                   let appHost = parent.app.normalizedURL?.host?.lowercased(),
                   targetHost == appHost {
                    Task { @MainActor in
                        self.parent.state.closePopup()
                        self.parent.state.reload()
                    }
                    decisionHandler(.cancel)
                    return
                }

                // Block known ad redirect domains on top-level navigation
                if parent.app.adBlockEnabled, let host = url.host?.lowercased() {
                    if Self.blockedRedirectHosts.contains(where: { host == $0 || host.hasSuffix(".\($0)") }) {
                        Task { @MainActor in
                            self.parent.state.sessionBlockedCount += 1
                            self.parent.onAdBlocked(1)
                        }
                        decisionHandler(.cancel)
                        return
                    }
                }
                decisionHandler(.allow)
                return
            }

            // Allow tel:, mailto:, etc., while ignoring unwanted app-store hijacks from YouTube/YT Music
            if scheme == "youtube" || scheme == "youtubemusic" || scheme == "itms-apps" || scheme == "itms-appss" {
                decisionHandler(.cancel)
                return
            }

            if UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
            }
            decisionHandler(.cancel)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            webView.reload()
        }

        // MARK: - WKUIDelegate

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            let targetURL = navigationAction.request.url
            let urlStr = targetURL?.absoluteString.lowercased() ?? ""

            // Open OAuth/Sign-In flows inside an inline sheet sharing the exact same WKWebViewConfiguration
            if Self.oauthHostHints.contains(where: { urlStr.contains($0) }) || targetURL == nil {
                let popup = WKWebView(frame: .zero, configuration: configuration)
                popup.customUserAgent = parent.app.userAgentMode.userAgentString
                popup.uiDelegate = self
                popup.navigationDelegate = self
                popup.allowsBackForwardNavigationGestures = true
                Task { @MainActor in
                    self.parent.state.popupWebView = popup
                }
                return popup
            }

            // Block ad popups, or load normal target="_blank" links inline
            if let host = targetURL?.host?.lowercased(),
               parent.app.adBlockEnabled,
               Self.blockedRedirectHosts.contains(where: { host == $0 || host.hasSuffix(".\($0)") }) {
                Task { @MainActor in
                    self.parent.state.sessionBlockedCount += 1
                    self.parent.onAdBlocked(1)
                }
                return nil
            }

            if let url = targetURL {
                webView.load(URLRequest(url: url))
            }
            return nil
        }

        func webViewDidClose(_ webView: WKWebView) {
            Task { @MainActor in
                if self.parent.state.popupWebView === webView {
                    self.parent.state.closePopup()
                }
            }
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptAlertPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping () -> Void
        ) {
            guard let vc = Self.topViewController() else {
                completionHandler()
                return
            }
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
            vc.present(alert, animated: true)
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptConfirmPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping (Bool) -> Void
        ) {
            guard let vc = Self.topViewController() else {
                completionHandler(false)
                return
            }
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
            vc.present(alert, animated: true)
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptTextInputPanelWithPrompt prompt: String,
            defaultText: String?,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping (String?) -> Void
        ) {
            guard let vc = Self.topViewController() else {
                completionHandler(nil)
                return
            }
            let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
            alert.addTextField { $0.text = defaultText }
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(nil) })
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in
                completionHandler(alert.textFields?.first?.text)
            })
            vc.present(alert, animated: true)
        }

        private static func topViewController() -> UIViewController? {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow)
            var top = window?.rootViewController
            while let presented = top?.presentedViewController {
                top = presented
            }
            return top
        }
    }
}

struct PopupWebViewRepresentable: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView {
        webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
