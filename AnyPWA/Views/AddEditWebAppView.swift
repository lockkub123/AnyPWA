import PhotosUI
import SwiftUI

struct AddEditWebAppView: View {
    enum Mode {
        case add
        case edit(WebAppItem)
    }

    let mode: Mode
    let lang: AppLanguage
    let onSave: (WebAppItem) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var id = UUID()
    @State private var name = ""
    @State private var urlString = ""
    @State private var iconSymbol = "globe"
    @State private var themeColorHex = "#FF2D55"
    @State private var customIconData: Data?
    @State private var userAgentMode: UserAgentMode = .mobileSafari
    @State private var adBlockEnabled = true
    @State private var youtubeAdBlockEnabled = true
    @State private var sponsorBlockEnabled = true
    @State private var backgroundAudioEnabled = true
    @State private var audioOnlyMode = false
    @State private var hideBannersEnabled = true
    @State private var hideCookieBannersEnabled = true
    @State private var isolatedSession = true
    @State private var zoomScale: Double = 1.0
    @State private var createdAt = Date()
    @State private var lastOpenedAt: Date?

    @State private var selectedPhoto: PhotosPickerItem?
    @State private var isFetchingIcon = false

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                if !isEditing {
                    Section(L10n.t("เทมเพลตยอดนิยม", "Quick Presets", lang: lang)) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(WebAppPreset.all) { preset in
                                    Button {
                                        applyPreset(preset)
                                    } label: {
                                        VStack(spacing: 6) {
                                            WebAppIconView(
                                                iconSymbol: preset.iconSymbol,
                                                themeColorHex: preset.themeColorHex,
                                                customIconData: nil,
                                                size: 46
                                            )
                                            Text(preset.name)
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                        }
                                        .frame(width: 68)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                // Preview + Identity
                Section {
                    HStack(spacing: 16) {
                        WebAppIconView(
                            iconSymbol: iconSymbol,
                            themeColorHex: themeColorHex,
                            customIconData: customIconData,
                            size: 64
                        )

                        VStack(alignment: .leading, spacing: 8) {
                            Button {
                                fetchFavicon()
                            } label: {
                                HStack(spacing: 6) {
                                    if isFetchingIcon {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        Image(systemName: "arrow.down.circle")
                                    }
                                    Text(L10n.t("ดึงไอคอนจากเว็บอัตโนมัติ", "Fetch Website Icon", lang: lang))
                                }
                                .font(.caption.weight(.semibold))
                            }
                            .disabled(urlString.trimmingCharacters(in: .whitespaces).isEmpty || isFetchingIcon)

                            HStack(spacing: 12) {
                                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                                    Label(L10n.t("เลือกรูป", "Choose Photo", lang: lang), systemImage: "photo")
                                        .font(.caption)
                                }
                                if customIconData != nil {
                                    Button(role: .destructive) {
                                        customIconData = nil
                                    } label: {
                                        Text(L10n.t("ล้างรูป", "Reset", lang: lang))
                                            .font(.caption)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)

                    TextField(L10n.t("ชื่อเว็บแอป (เช่น YouTube Music)", "App Name (e.g. YouTube Music)", lang: lang), text: $name)
                    TextField("https://music.youtube.com", text: $urlString)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                // Symbol & Color Picker
                Section(L10n.t("ไอคอนและสี", "Icon & Color", lang: lang)) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 7), spacing: 10) {
                        ForEach(IconPalette.symbols, id: \.self) { sym in
                            Button {
                                customIconData = nil
                                iconSymbol = sym
                            } label: {
                                Image(systemName: sym)
                                    .font(.system(size: 17))
                                    .frame(width: 34, height: 34)
                                    .background(
                                        iconSymbol == sym && customIconData == nil
                                            ? Color(hex: themeColorHex).opacity(0.25)
                                            : Color(.tertiarySystemGroupedBackground),
                                        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    )
                                    .foregroundStyle(iconSymbol == sym && customIconData == nil ? Color(hex: themeColorHex) : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                        ForEach(IconPalette.hexColors, id: \.self) { hex in
                            Button {
                                themeColorHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 32, height: 32)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(.white, lineWidth: themeColorHex == hex ? 3 : 0)
                                    )
                                    .shadow(radius: themeColorHex == hex ? 3 : 0)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                // Ad Blocking & Audio
                Section(L10n.t("ตัวบล็อกโฆษณาและเสียงเบื้องหลัง", "Ad Block & Background Audio", lang: lang)) {
                    Toggle(L10n.t("เปิดตัวบล็อกโฆษณาครบทุกชุด", "Enable Full Ad Blocking", lang: lang), isOn: $adBlockEnabled)
                    Toggle(L10n.t("บล็อกโฆษณา YouTube & YouTube Music", "YouTube & YouTube Music Ad Block", lang: lang), isOn: $youtubeAdBlockEnabled)
                        .disabled(!adBlockEnabled)
                    Toggle(L10n.t("ข้ามสปอนเซอร์อัตโนมัติ (SponsorBlock)", "Skip Sponsors (SponsorBlock)", lang: lang), isOn: $sponsorBlockEnabled)
                        .disabled(!adBlockEnabled)
                    Toggle(L10n.t("เล่นเสียงต่อเมื่อปิดจอ / สลับแอป", "Background Audio Playback", lang: lang), isOn: $backgroundAudioEnabled)
                    Toggle(L10n.t("โหมดประหยัดแบต (ซ่อนภาพวิดีโอ YouTube)", "Audio-Only Battery Saver (Hide Video)", lang: lang), isOn: $audioOnlyMode)
                    Toggle(L10n.t("ซ่อนแบนเนอร์และป๊อปอัปชวนโหลดแอป", "Hide Banners & App Promos", lang: lang), isOn: $hideBannersEnabled)
                    Toggle(L10n.t("ซ่อนแถบขออนุญาตคุกกี้ (GDPR)", "Hide Cookie Consent Banners", lang: lang), isOn: $hideCookieBannersEnabled)
                }

                // Browser Mode & Session
                Section {
                    Picker(L10n.t("โหมดเบราว์เซอร์ (User-Agent)", "Browser Mode (User-Agent)", lang: lang), selection: $userAgentMode) {
                        ForEach(UserAgentMode.allCases) { ua in
                            Text(ua.title(lang: lang)).tag(ua)
                        }
                    }
                    Text(userAgentMode.subtitle(lang: lang))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Toggle(L10n.t("แยกคุกกี้และบัญชีอิสระ (แนะนำ)", "Isolated Cookies & Account", lang: lang), isOn: $isolatedSession)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(L10n.t("ขนาดหน้าเว็บ", "Page Zoom", lang: lang))
                            Spacer()
                            Text("\(Int((zoomScale * 100).rounded()))%")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $zoomScale, in: 0.75...1.5, step: 0.05)
                    }
                } header: {
                    Text(L10n.t("ขั้นสูง", "Advanced", lang: lang))
                }
            }
            .navigationTitle(isEditing ? L10n.t("แก้ไขเว็บแอป", "Edit Web App", lang: lang) : L10n.t("เพิ่มเว็บแอป", "Add Web App", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("ยกเลิก", "Cancel", lang: lang)) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("บันทึก", "Save", lang: lang)) {
                        save()
                    }
                    .bold()
                    .disabled(!canSave)
                }
            }
            .onAppear(perform: loadInitial)
            .onChange(of: selectedPhoto) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        await MainActor.run {
                            customIconData = data
                        }
                    }
                }
            }
        }
    }

    private func loadInitial() {
        if case .edit(let item) = mode {
            id = item.id
            name = item.name
            urlString = item.urlString
            iconSymbol = item.iconSymbol
            themeColorHex = item.themeColorHex
            customIconData = item.customIconData
            userAgentMode = item.userAgentMode
            adBlockEnabled = item.adBlockEnabled
            youtubeAdBlockEnabled = item.youtubeAdBlockEnabled
            sponsorBlockEnabled = item.sponsorBlockEnabled
            backgroundAudioEnabled = item.backgroundAudioEnabled
            audioOnlyMode = item.audioOnlyMode
            hideBannersEnabled = item.hideBannersEnabled
            hideCookieBannersEnabled = item.hideCookieBannersEnabled
            isolatedSession = item.isolatedSession
            zoomScale = item.zoomScale
            createdAt = item.createdAt
            lastOpenedAt = item.lastOpenedAt
        }
    }

    private func applyPreset(_ preset: WebAppPreset) {
        name = preset.name
        urlString = preset.urlString
        iconSymbol = preset.iconSymbol
        themeColorHex = preset.themeColorHex
        userAgentMode = preset.userAgentMode
        youtubeAdBlockEnabled = preset.isYouTube
        sponsorBlockEnabled = preset.isYouTube
        customIconData = nil
    }

    private func fetchFavicon() {
        isFetchingIcon = true
        Task {
            let data = await FaviconService.fetchIconData(for: urlString)
            await MainActor.run {
                if let data {
                    customIconData = data
                }
                isFetchingIcon = false
            }
        }
    }

    private func save() {
        var finalURL = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if !finalURL.lowercased().hasPrefix("http://") && !finalURL.lowercased().hasPrefix("https://") {
            finalURL = "https://\(finalURL)"
        }
        let item = WebAppItem(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            urlString: finalURL,
            iconSymbol: iconSymbol,
            customIconData: customIconData,
            themeColorHex: themeColorHex,
            userAgentMode: userAgentMode,
            adBlockEnabled: adBlockEnabled,
            youtubeAdBlockEnabled: youtubeAdBlockEnabled,
            sponsorBlockEnabled: sponsorBlockEnabled,
            backgroundAudioEnabled: backgroundAudioEnabled,
            audioOnlyMode: audioOnlyMode,
            hideBannersEnabled: hideBannersEnabled,
            hideCookieBannersEnabled: hideCookieBannersEnabled,
            isolatedSession: isolatedSession,
            zoomScale: zoomScale,
            createdAt: createdAt,
            lastOpenedAt: lastOpenedAt
        )
        onSave(item)
        dismiss()
    }
}
