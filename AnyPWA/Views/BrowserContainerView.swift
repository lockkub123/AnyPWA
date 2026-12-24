import SwiftUI
import WebKit

struct BrowserContainerView: View {
    @Binding var app: WebAppItem
    let store: WebAppStore
    let adBlockEngine: AdBlockEngine
    @Bindable var settings: AppSettings
    let onGoHome: () -> Void

    @State private var webState = WebViewState()
    @State private var ruleLists: [WKContentRuleList] = []
    @State private var isReady = false
    @State private var showQuickMenu = false
    @State private var showEditSheet = false
    @State private var showAdBlockSheet = false
    @State private var configRevision = 0
    @State private var sleepTimerEndDate: Date?
    @State private var sleepRemainingSeconds: Int = 0

    private var lang: AppLanguage { settings.language }
    private var safeAreaColor: Color { Color(hex: webState.themeColorHex) }

    var body: some View {
        ZStack {
            safeAreaColor.ignoresSafeArea()

            if isReady {
                PWAWebView(
                    app: app,
                    ruleLists: ruleLists,
                    state: webState,
                    onAdBlocked: { count in
                        settings.incrementBlocked(by: count)
                    },
                    onThreeFingerTap: {
                        showQuickMenu = true
                    }
                )
                .id("\(app.configSignature)#\(configRevision)")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 14) {
                    WebAppIconView(
                        iconSymbol: app.iconSymbol,
                        themeColorHex: app.themeColorHex,
                        customIconData: app.customIconData,
                        size: 72
                    )
                    ProgressView()
                        .tint(.white)
                }
            }

            // Minimal 2pt loading line — hidden immediately once page finishes loading
            if webState.isLoading && webState.estimatedProgress < 0.99 {
                VStack {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle()
                                .fill(Color.white.opacity(0.08))
                            Rectangle()
                                .fill(Color.accentColor)
                                .frame(width: geo.size.width * max(0.05, webState.estimatedProgress))
                                .animation(.easeOut(duration: 0.2), value: webState.estimatedProgress)
                        }
                    }
                    .frame(height: 2)
                    Spacer()
                }
            }

            // Minimal floating edge pill (or 100% hidden when gestureOnly mode is selected)
            if settings.controlStyle == .floatingPill {
                FloatingControlPill(settings: settings) {
                    showQuickMenu = true
                }
            }
        }
        .preferredColorScheme(safeAreaColor.isLightColor ? .light : .dark)
        .task(id: app.id) {
            await prepareEngine()
            bindAudioCallbacks()
        }
        .task(id: sleepTimerEndDate) {
            guard let endDate = sleepTimerEndDate else {
                sleepRemainingSeconds = 0
                return
            }
            while !Task.isCancelled {
                let remaining = Int(ceil(endDate.timeIntervalSinceNow))
                if remaining <= 0 {
                    sleepRemainingSeconds = 0
                    sleepTimerEndDate = nil
                    webState.pauseMedia()
                    break
                }
                sleepRemainingSeconds = remaining
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        .onDisappear {
            AudioSessionManager.shared.clearCallbacks()
            AudioSessionManager.shared.clearNowPlaying()
        }
        .sheet(isPresented: $showQuickMenu) {
            quickMenuSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showEditSheet) {
            AddEditWebAppView(
                mode: .edit(app),
                lang: lang,
                onSave: { updated in
                    let needsReload = updated.configSignature != app.configSignature
                    app = updated
                    store.update(updated)
                    bindAudioCallbacks()
                    if needsReload {
                        Task { await prepareEngine() }
                    } else {
                        webState.applyZoom(updated.zoomScale)
                        webState.setAudioOnly(updated.audioOnlyMode)
                    }
                }
            )
        }
        .sheet(isPresented: $showAdBlockSheet, onDismiss: {
            Task { await prepareEngine() }
        }) {
            AdBlockSettingsView(engine: adBlockEngine, settings: settings)
        }
        .sheet(
            isPresented: Binding(
                get: { webState.popupWebView != nil },
                set: { if !$0 { webState.closePopup() } }
            )
        ) {
            if let popup = webState.popupWebView {
                NavigationStack {
                    PopupWebViewRepresentable(webView: popup)
                        .ignoresSafeArea(edges: .bottom)
                        .navigationTitle(L10n.t("เข้าสู่ระบบ", "Sign In", lang: lang))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button(L10n.t("ปิด", "Close", lang: lang)) {
                                    webState.closePopup()
                                }
                            }
                        }
                }
            }
        }
    }

    private func prepareEngine() async {
        if app.backgroundAudioEnabled {
            AudioSessionManager.shared.configureForBackgroundPlayback()
        }
        if app.adBlockEnabled {
            ruleLists = await adBlockEngine.activeRuleLists()
        } else {
            ruleLists = []
        }
        configRevision += 1
        isReady = true
    }

    private func bindAudioCallbacks() {
        let manager = AudioSessionManager.shared
        let state = webState
        let bgEnabled = app.backgroundAudioEnabled
        manager.onPlay = { [weak state] in state?.playMedia() }
        manager.onPause = { [weak state] in state?.pauseMedia() }
        manager.onTogglePlayPause = { [weak state] in state?.togglePlayPause() }
        manager.onNextTrack = { [weak state] in state?.nextTrack() }
        manager.onPreviousTrack = { [weak state] in state?.previousTrack() }
        manager.onWillEnterBackground = { [weak state] in
            if bgEnabled {
                state?.notifyBackgroundTransition()
            }
        }
        manager.onResumeAfterInterruption = { [weak state] in
            if bgEnabled {
                state?.resumeAfterInterruption()
            }
        }
    }

    private func setSleepTimer(minutes: Int?) {
        if let minutes, minutes > 0 {
            let end = Date().addingTimeInterval(TimeInterval(minutes * 60))
            sleepRemainingSeconds = minutes * 60
            sleepTimerEndDate = end
        } else {
            sleepTimerEndDate = nil
            sleepRemainingSeconds = 0
        }
    }

    private func formattedCountdown(_ totalSeconds: Int) -> String {
        let mins = totalSeconds / 60
        let secs = totalSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    // MARK: - Quick Control Sheet (Zero-Banner Glassmorphic Menu)

    private var quickMenuSheet: some View {
        NavigationStack {
            List {
                // Header card
                Section {
                    HStack(spacing: 14) {
                        WebAppIconView(
                            iconSymbol: app.iconSymbol,
                            themeColorHex: app.themeColorHex,
                            customIconData: app.customIconData,
                            size: 48
                        )
                        VStack(alignment: .leading, spacing: 3) {
                            Text(app.name)
                                .font(.headline)
                            Text(webState.currentURL?.host ?? app.displayHost)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Label("\(webState.sessionBlockedCount)", systemImage: "shield.fill")
                                .font(.subheadline.bold())
                                .foregroundStyle(Color.accentColor)
                            Text(L10n.t("บล็อกแล้วรอบนี้", "Blocked now", lang: lang))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)

                    // Quick navigation bar
                    HStack(spacing: 0) {
                        navButton(
                            symbol: "house.fill",
                            label: L10n.t("หน้าหลัก", "Home", lang: lang),
                            enabled: true
                        ) {
                            showQuickMenu = false
                            onGoHome()
                        }
                        navButton(
                            symbol: "chevron.left",
                            label: L10n.t("ย้อนกลับ", "Back", lang: lang),
                            enabled: webState.canGoBack
                        ) {
                            webState.goBack()
                            showQuickMenu = false
                        }
                        navButton(
                            symbol: "chevron.right",
                            label: L10n.t("ถัดไป", "Forward", lang: lang),
                            enabled: webState.canGoForward
                        ) {
                            webState.goForward()
                            showQuickMenu = false
                        }
                        navButton(
                            symbol: "arrow.clockwise",
                            label: L10n.t("รีโหลด", "Reload", lang: lang),
                            enabled: true
                        ) {
                            webState.reload()
                            showQuickMenu = false
                        }
                    }
                    .padding(.vertical, 4)
                }

                // AdBlock instant toggles
                Section(L10n.t("ตัวบล็อกโฆษณาและเสียงเบื้องหลัง", "Ad Block & Background Audio", lang: lang)) {
                    Toggle(
                        L10n.t("บล็อกโฆษณา (Content Blocker)", "Ad Blocking (Content Blocker)", lang: lang),
                        isOn: Binding(
                            get: { app.adBlockEnabled },
                            set: { newVal in
                                app.adBlockEnabled = newVal
                                store.update(app)
                                Task { await prepareEngine() }
                            }
                        )
                    )
                    Toggle(
                        L10n.t("บล็อกโฆษณา YouTube / Music", "YouTube / Music Ad Block", lang: lang),
                        isOn: Binding(
                            get: { app.youtubeAdBlockEnabled },
                            set: { newVal in
                                app.youtubeAdBlockEnabled = newVal
                                store.update(app)
                                Task { await prepareEngine() }
                            }
                        )
                    )
                    Toggle(
                        L10n.t("ข้ามสปอนเซอร์ (SponsorBlock)", "Skip Sponsors (SponsorBlock)", lang: lang),
                        isOn: Binding(
                            get: { app.sponsorBlockEnabled },
                            set: { newVal in
                                app.sponsorBlockEnabled = newVal
                                store.update(app)
                                Task { await prepareEngine() }
                            }
                        )
                    )
                    Toggle(
                        L10n.t("เล่นเสียงต่อเมื่อปิดหน้าจอ", "Background Audio Playback", lang: lang),
                        isOn: Binding(
                            get: { app.backgroundAudioEnabled },
                            set: { newVal in
                                app.backgroundAudioEnabled = newVal
                                store.update(app)
                                bindAudioCallbacks()
                                Task { await prepareEngine() }
                            }
                        )
                    )
                    Toggle(
                        L10n.t("โหมดประหยัดแบต (ซ่อนภาพวิดีโอ)", "Audio-Only Battery Saver", lang: lang),
                        isOn: Binding(
                            get: { app.audioOnlyMode },
                            set: { newVal in
                                app.audioOnlyMode = newVal
                                store.update(app)
                                webState.setAudioOnly(newVal)
                            }
                        )
                    )
                    Toggle(
                        L10n.t("ซ่อนแบนเนอร์และป๊อปอัป", "Hide Banners & Popups", lang: lang),
                        isOn: Binding(
                            get: { app.hideBannersEnabled },
                            set: { newVal in
                                app.hideBannersEnabled = newVal
                                store.update(app)
                                Task { await prepareEngine() }
                            }
                        )
                    )
                }

                // Sleep Timer
                Section(L10n.t("ตั้งเวลาปิดเพลงอัตโนมัติ (Sleep Timer)", "Sleep Timer", lang: lang)) {
                    HStack {
                        Label(
                            sleepTimerEndDate == nil
                                ? L10n.t("ปิดอยู่", "Off", lang: lang)
                                : L10n.t("จะหยุดเพลงใน \(formattedCountdown(sleepRemainingSeconds))", "Pausing in \(formattedCountdown(sleepRemainingSeconds))", lang: lang),
                            systemImage: sleepTimerEndDate == nil ? "moon" : "moon.fill"
                        )
                        .font(.subheadline)
                        .foregroundStyle(sleepTimerEndDate == nil ? Color.secondary : Color.accentColor)
                        Spacer()
                        if sleepTimerEndDate != nil {
                            Button(L10n.t("ยกเลิก", "Cancel", lang: lang)) {
                                setSleepTimer(minutes: nil)
                            }
                            .font(.caption.bold())
                        }
                    }

                    HStack(spacing: 8) {
                        ForEach([15, 30, 45, 60], id: \.self) { mins in
                            Button {
                                setSleepTimer(minutes: mins)
                            } label: {
                                Text("\(mins)m")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                                    .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Zoom & User-Agent
                Section(L10n.t("การแสดงผล", "Display", lang: lang)) {
                    Picker(
                        L10n.t("โหมดเบราว์เซอร์ (User-Agent)", "Browser Mode (User-Agent)", lang: lang),
                        selection: Binding(
                            get: { app.userAgentMode },
                            set: { newMode in
                                app.userAgentMode = newMode
                                store.update(app)
                                Task { await prepareEngine() }
                            }
                        )
                    ) {
                        ForEach(UserAgentMode.allCases) { mode in
                            Text(mode.title(lang: lang)).tag(mode)
                        }
                    }

                    HStack {
                        Text(L10n.t("ขนาดหน้าเว็บ", "Page Zoom", lang: lang))
                        Spacer()
                        Button {
                            updateZoom(app.zoomScale - 0.05)
                        } label: {
                            Image(systemName: "minus.circle.fill").font(.title3)
                        }
                        .buttonStyle(.plain)

                        Text("\(Int((app.zoomScale * 100).rounded()))%")
                            .font(.subheadline.monospacedDigit())
                            .frame(minWidth: 48)

                        Button {
                            updateZoom(app.zoomScale + 0.05)
                        } label: {
                            Image(systemName: "plus.circle.fill").font(.title3)
                        }
                        .buttonStyle(.plain)
                    }
                }

                // More actions
                Section {
                    if let currentURL = webState.currentURL ?? app.normalizedURL {
                        ShareLink(item: currentURL) {
                            Label(L10n.t("แชร์ลิงก์หน้านี้", "Share Current Page", lang: lang), systemImage: "square.and.arrow.up")
                        }
                    }
                    Button {
                        showQuickMenu = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            showAdBlockSheet = true
                        }
                    } label: {
                        Label(
                            L10n.t("จัดการชุดกรองโฆษณาทั้งหมด", "Manage Ad-Block Filter Lists", lang: lang),
                            systemImage: "shield.checkered"
                        )
                    }
                    Button {
                        showQuickMenu = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            showEditSheet = true
                        }
                    } label: {
                        Label(L10n.t("แก้ไขเว็บแอปนี้", "Edit This Web App", lang: lang), systemImage: "slider.horizontal.3")
                    }
                    Button(role: .destructive) {
                        showQuickMenu = false
                        Task {
                            await store.clearWebsiteData(for: app)
                            await prepareEngine()
                        }
                    } label: {
                        Label(L10n.t("ล้างแคชและรีโหลดหน้านี้", "Clear Cache & Reload", lang: lang), systemImage: "trash.slash")
                    }
                }

                if settings.controlStyle == .gestureOnly {
                    Section {
                        Button {
                            settings.controlStyle = .floatingPill
                        } label: {
                            Label(
                                L10n.t("เปิดปุ่มจิ๋วลอยขอบจอกลับมา", "Show Floating Edge Pill", lang: lang),
                                systemImage: "circle.dashed"
                            )
                        }
                    }
                }
            }
            .navigationTitle(L10n.t("เมนูควบคุมด่วน", "Quick Controls", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("เสร็จ", "Done", lang: lang)) {
                        showQuickMenu = false
                    }
                }
            }
        }
    }

    private func navButton(symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                Text(label)
                    .font(.caption2)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .foregroundStyle(enabled ? Color.primary : Color.secondary.opacity(0.4))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func updateZoom(_ newScale: Double) {
        let clamped = max(0.75, min(1.5, (newScale * 20).rounded() / 20))
        app.zoomScale = clamped
        store.update(app)
        webState.applyZoom(clamped)
    }
}
