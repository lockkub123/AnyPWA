import SwiftUI
import UIKit

struct HomeView: View {
    let store: WebAppStore
    let adBlockEngine: AdBlockEngine
    @Bindable var settings: AppSettings
    let onOpenApp: (WebAppItem) -> Void

    @State private var searchText = ""
    @State private var showAddSheet = false
    @State private var editingApp: WebAppItem?
    @State private var showAdBlockSheet = false
    @State private var showSettingsSheet = false
    @State private var copiedToast = false

    private var lang: AppLanguage { settings.language }

    private var filteredApps: [WebAppItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return store.apps }
        return store.apps.filter {
            $0.name.lowercased().contains(q) || $0.displayHost.lowercased().contains(q)
        }
    }

    private let columns = [
        GridItem(.adaptive(minimum: 100, maximum: 132), spacing: 18),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    shieldStatusCard

                    if filteredApps.isEmpty {
                        emptyState
                    } else {
                        LazyVGrid(columns: columns, spacing: 22) {
                            ForEach(filteredApps) { item in
                                appCard(item)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    // Quick add presets when user only has 1-2 apps
                    if store.apps.count <= 2 && searchText.isEmpty {
                        quickSuggestionsSection
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("AnyPWA")
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .automatic),
                prompt: L10n.t("ค้นหาเว็บแอป...", "Search web apps...", lang: lang)
            )
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSettingsSheet = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showAdBlockSheet = true
                    } label: {
                        Image(systemName: "shield.checkered")
                            .foregroundStyle(Color.accentColor)
                    }
                    Button {
                        showAddSheet = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if copiedToast {
                    Text(L10n.t("คัดลอกลิงก์ Shortcut แล้ว", "Shortcut URL copied", lang: lang))
                        .font(.caption.bold())
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .sheet(isPresented: $showAddSheet) {
                AddEditWebAppView(
                    mode: .add,
                    lang: lang,
                    onSave: { newItem in
                        store.add(newItem)
                    }
                )
            }
            .sheet(item: $editingApp) { item in
                AddEditWebAppView(
                    mode: .edit(item),
                    lang: lang,
                    onSave: { updated in
                        store.update(updated)
                    }
                )
            }
            .sheet(isPresented: $showAdBlockSheet) {
                AdBlockSettingsView(engine: adBlockEngine, settings: settings)
            }
            .sheet(isPresented: $showSettingsSheet) {
                SettingsView(store: store, adBlockEngine: adBlockEngine, settings: settings)
            }
        }
    }

    private var shieldStatusCard: some View {
        Button {
            showAdBlockSheet = true
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(Color.accentColor.opacity(0.18))
                        .frame(width: 46, height: 46)
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("ระบบบล็อกโฆษณาทำงานอยู่", "Ad Shield Active", lang: lang))
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                    Text(
                        L10n.t(
                            "เปิดใช้ \(adBlockEngine.totalActiveRuleCount) กฎ • บล็อกแล้ว \(settings.totalBlockedCount) รายการ",
                            "\(adBlockEngine.totalActiveRuleCount) rules active • \(settings.totalBlockedCount) blocked",
                            lang: lang
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 16)
        }
        .buttonStyle(.plain)
    }

    private func appCard(_ item: WebAppItem) -> some View {
        Button {
            onOpenApp(item)
        } label: {
            VStack(spacing: 9) {
                WebAppIconView(
                    iconSymbol: item.iconSymbol,
                    themeColorHex: item.themeColorHex,
                    customIconData: item.customIconData,
                    size: 72
                )
                .overlay(alignment: .topTrailing) {
                    if item.adBlockEnabled {
                        Image(systemName: "shield.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(5)
                            .background(Color.accentColor, in: Circle())
                            .offset(x: 6, y: -6)
                    }
                }

                VStack(spacing: 1) {
                    Text(item.name)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(item.displayHost)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                onOpenApp(item)
            } label: {
                Label(L10n.t("เปิดแอป", "Open", lang: lang), systemImage: "arrow.up.right.square")
            }

            Button {
                editingApp = item
            } label: {
                Label(L10n.t("แก้ไข", "Edit", lang: lang), systemImage: "pencil")
            }

            Button {
                UIPasteboard.general.string = "anypwa://open?id=\(item.id.uuidString)"
                withAnimation { copiedToast = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    withAnimation { copiedToast = false }
                }
            } label: {
                Label(L10n.t("คัดลอกลิงก์ Shortcut", "Copy Shortcut URL", lang: lang), systemImage: "link")
            }

            Button {
                store.duplicate(item)
            } label: {
                Label(L10n.t("ทำสำเนา (แยกบัญชีได้)", "Duplicate (Separate Account)", lang: lang), systemImage: "plus.square.on.square")
            }

            Button {
                Task { await store.clearWebsiteData(for: item) }
            } label: {
                Label(L10n.t("ล้างคุกกี้และแคช", "Clear Cookies & Cache", lang: lang), systemImage: "trash.slash")
            }

            Divider()

            Button(role: .destructive) {
                store.delete(item)
            } label: {
                Label(L10n.t("ลบ", "Delete", lang: lang), systemImage: "trash")
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "plus.app")
                .font(.system(size: 42))
                .foregroundStyle(.secondary)
            Text(L10n.t("ยังไม่มีเว็บแอป", "No Web Apps Found", lang: lang))
                .font(.headline)
            Text(L10n.t("แตะปุ่ม + ด้านบนเพื่อเพิ่มเว็บไซต์", "Tap + above to add a website", lang: lang))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }

    private var quickSuggestionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t("เพิ่มเว็บยอดนิยมด่วน", "Quick Add Popular Apps", lang: lang))
                .font(.subheadline.bold())
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(WebAppPreset.all.filter { preset in
                        !store.apps.contains(where: { $0.urlString.lowercased() == preset.urlString.lowercased() })
                    }) { preset in
                        Button {
                            let item = WebAppItem(
                                name: preset.name,
                                urlString: preset.urlString,
                                iconSymbol: preset.iconSymbol,
                                themeColorHex: preset.themeColorHex,
                                userAgentMode: preset.userAgentMode,
                                adBlockEnabled: true,
                                youtubeAdBlockEnabled: preset.isYouTube,
                                sponsorBlockEnabled: preset.isYouTube,
                                backgroundAudioEnabled: true,
                                hideBannersEnabled: true,
                                hideCookieBannersEnabled: true,
                                isolatedSession: true
                            )
                            store.add(item)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: preset.iconSymbol)
                                    .foregroundStyle(Color(hex: preset.themeColorHex))
                                Text(preset.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Image(systemName: "plus")
                                    .font(.caption2.bold())
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}
