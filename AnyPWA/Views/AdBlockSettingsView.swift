import SwiftUI

struct AdBlockSettingsView: View {
    @Bindable var engine: AdBlockEngine
    @Bindable var settings: AppSettings

    @Environment(\.dismiss) private var dismiss

    @State private var showAddCustomList = false
    @State private var customListName = ""
    @State private var customListURL = ""
    @State private var newBlockedDomain = ""
    @State private var newWhitelistDomain = ""
    @State private var showErrorAlert = false
    @State private var errorMessage = ""

    private var lang: AppLanguage { settings.language }

    var body: some View {
        NavigationStack {
            List {
                // Summary Dashboard
                Section {
                    HStack(spacing: 16) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.accentColor.opacity(0.16))
                                .frame(width: 56, height: 56)
                            Image(systemName: "shield.checkered")
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(settings.totalBlockedCount)")
                                .font(.title2.bold().monospacedDigit())
                            Text(L10n.t("จำนวนโฆษณาที่บล็อกสะสมทั้งหมด", "Total Ads & Trackers Blocked", lang: lang))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("\(engine.totalActiveRuleCount)")
                                .font(.headline.monospacedDigit())
                                .foregroundStyle(Color.accentColor)
                            Text(L10n.t("กฎที่เปิดใช้", "Active Rules", lang: lang))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 6)

                    Button {
                        Task { await engine.updateAllEnabledLists() }
                    } label: {
                        HStack {
                            if engine.isUpdating {
                                ProgressView()
                                    .padding(.trailing, 4)
                                Text(L10n.t("กำลังอัปเดตชุดกรองโฆษณา...", "Updating Filter Lists...", lang: lang))
                            } else {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                Text(L10n.t("อัปเดตชุดกรองทั้งหมดทันที", "Update All Filter Lists Now", lang: lang))
                            }
                            Spacer()
                            if let status = engine.statusMessage, !engine.isUpdating {
                                Text(status)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .disabled(engine.isUpdating)
                }

                // Filter Lists
                Section {
                    ForEach(engine.filterLists) { list in
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(list.name(lang: lang))
                                    .font(.subheadline.weight(.semibold))
                                Text(list.description(lang: lang))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                HStack(spacing: 8) {
                                    Text(L10n.t("\(list.ruleCount) กฎ", "\(list.ruleCount) rules", lang: lang))
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(Color.accentColor)
                                    if let date = list.lastUpdated {
                                        Text(date.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                            }
                            Spacer()
                            Toggle(
                                "",
                                isOn: Binding(
                                    get: { list.isEnabled },
                                    set: { val in
                                        Task { await engine.toggleList(id: list.id, enabled: val) }
                                    }
                                )
                            )
                            .labelsHidden()
                        }
                        .padding(.vertical, 2)
                        .swipeActions(edge: .trailing) {
                            if list.isCustom {
                                Button(role: .destructive) {
                                    engine.deleteCustomList(id: list.id)
                                } label: {
                                    Label(L10n.t("ลบ", "Delete", lang: lang), systemImage: "trash")
                                }
                            }
                        }
                    }

                    Button {
                        showAddCustomList = true
                    } label: {
                        Label(
                            L10n.t("เพิ่มลิงก์ Filter List แบบกำหนดเอง", "Add Custom Filter List URL", lang: lang),
                            systemImage: "plus.circle"
                        )
                    }
                } header: {
                    Text(L10n.t("ชุดกรองโฆษณา (Filter Lists)", "Ad-Block Filter Lists", lang: lang))
                } footer: {
                    Text(
                        L10n.t(
                            "รองรับรูปแบบ AdGuard / EasyList / ABP / Hosts (.txt) และแปลงเป็นกฎ WebKit Native ที่รวดเร็วอัตโนมัติ",
                            "Supports AdGuard, EasyList, ABP, and Hosts (.txt) URLs, compiled natively for WebKit.",
                            lang: lang
                        )
                    )
                }

                // Custom Blocked Domains
                Section(L10n.t("โดเมนที่บล็อกเพิ่มเติม", "Custom Blocked Domains", lang: lang)) {
                    HStack {
                        TextField("ads.example.com", text: $newBlockedDomain)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button(L10n.t("เพิ่ม", "Add", lang: lang)) {
                            let val = newBlockedDomain
                            Task {
                                if await engine.addBlockedDomain(val) {
                                    newBlockedDomain = ""
                                } else {
                                    errorMessage = L10n.t("รูปแบบโดเมนไม่ถูกต้อง", "Invalid domain format", lang: lang)
                                    showErrorAlert = true
                                }
                            }
                        }
                        .disabled(newBlockedDomain.trimmingCharacters(in: .whitespaces).isEmpty)
                    }

                    ForEach(engine.customBlockedDomains, id: \.self) { dom in
                        Text(dom)
                            .font(.subheadline.monospaced())
                            .swipeActions {
                                Button(role: .destructive) {
                                    Task { await engine.removeBlockedDomain(dom) }
                                } label: {
                                    Label(L10n.t("ลบ", "Delete", lang: lang), systemImage: "trash")
                                }
                            }
                    }
                }

                // Whitelisted Domains
                Section(L10n.t("โดเมนที่ยกเว้น (Whitelist)", "Whitelisted Domains", lang: lang)) {
                    HStack {
                        TextField("example.com", text: $newWhitelistDomain)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button(L10n.t("เพิ่ม", "Add", lang: lang)) {
                            let val = newWhitelistDomain
                            Task {
                                if await engine.addWhitelistedDomain(val) {
                                    newWhitelistDomain = ""
                                } else {
                                    errorMessage = L10n.t("รูปแบบโดเมนไม่ถูกต้อง", "Invalid domain format", lang: lang)
                                    showErrorAlert = true
                                }
                            }
                        }
                        .disabled(newWhitelistDomain.trimmingCharacters(in: .whitespaces).isEmpty)
                    }

                    ForEach(engine.customWhitelistedDomains, id: \.self) { dom in
                        Text(dom)
                            .font(.subheadline.monospaced())
                            .swipeActions {
                                Button(role: .destructive) {
                                    Task { await engine.removeWhitelistedDomain(dom) }
                                } label: {
                                    Label(L10n.t("ลบ", "Delete", lang: lang), systemImage: "trash")
                                }
                            }
                    }
                }

                Section {
                    Button(role: .destructive) {
                        settings.resetBlockedCount()
                    } label: {
                        Text(L10n.t("รีเซ็ตตัวนับโฆษณาที่บล็อก", "Reset Blocked Counter", lang: lang))
                    }
                }
            }
            .navigationTitle(L10n.t("ศูนย์ป้องกันโฆษณา", "Ad Shield", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("เสร็จ", "Done", lang: lang)) { dismiss() }
                }
            }
            .sheet(isPresented: $showAddCustomList) {
                NavigationStack {
                    Form {
                        TextField(L10n.t("ชื่อชุดกรอง", "List Name", lang: lang), text: $customListName)
                        TextField("https://example.com/filters.txt", text: $customListURL)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    .navigationTitle(L10n.t("เพิ่ม Filter List", "Add Filter List", lang: lang))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button(L10n.t("ยกเลิก", "Cancel", lang: lang)) { showAddCustomList = false }
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(L10n.t("บันทึก", "Add", lang: lang)) {
                                let name = customListName
                                let url = customListURL
                                showAddCustomList = false
                                Task {
                                    let ok = await engine.addCustomList(name: name, urlString: url)
                                    if ok {
                                        customListName = ""
                                        customListURL = ""
                                    } else {
                                        errorMessage = L10n.t("ไม่สามารถดาวน์โหลดหรือแปลงชุดกรองได้", "Could not download or parse filter list", lang: lang)
                                        showErrorAlert = true
                                    }
                                }
                            }
                            .bold()
                            .disabled(customListURL.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                }
                .presentationDetents([.medium])
            }
            .alert(L10n.t("แจ้งเตือน", "Notice", lang: lang), isPresented: $showErrorAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage)
            }
        }
    }
}
