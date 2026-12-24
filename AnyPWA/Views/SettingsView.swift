import SwiftUI
import UniformTypeIdentifiers

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct SettingsView: View {
    let store: WebAppStore
    let adBlockEngine: AdBlockEngine
    @Bindable var settings: AppSettings

    @Environment(\.dismiss) private var dismiss

    @State private var showExporter = false
    @State private var showImporter = false
    @State private var backupDoc = BackupDocument()
    @State private var alertMessage: String?
    @State private var showClearConfirm = false

    private var lang: AppLanguage { settings.language }

    var body: some View {
        NavigationStack {
            Form {
                // Language & Appearance
                Section(L10n.t("ภาษาและหน้าตา", "Language & Appearance", lang: lang)) {
                    Picker(L10n.t("ภาษา", "Language", lang: lang), selection: $settings.language) {
                        ForEach(AppLanguage.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    Picker(L10n.t("ธีมแอป", "Appearance", lang: lang), selection: $settings.appearance) {
                        ForEach(AppAppearance.allCases) { item in
                            Text(item.title(lang: lang)).tag(item)
                        }
                    }
                }

                // Bannerless Controls
                Section {
                    Picker(L10n.t("รูปแบบปุ่มควบคุม", "Control Style", lang: lang), selection: $settings.controlStyle) {
                        ForEach(ControlStyle.allCases) { style in
                            Text(style.title(lang: lang)).tag(style)
                        }
                    }
                    Text(settings.controlStyle.subtitle(lang: lang))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if settings.controlStyle == .floatingPill {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(L10n.t("ความโปร่งใสของปุ่มจิ๋ว", "Pill Opacity", lang: lang))
                                Spacer()
                                Text("\(Int((settings.pillOpacity * 100).rounded()))%")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: $settings.pillOpacity, in: 0.18...1.0, step: 0.02)
                        }
                    }
                } header: {
                    Text(L10n.t("โหมดไร้แบนเนอร์เต็มจอ", "Bannerless Fullscreen Controls", lang: lang))
                }

                // Startup & Filters
                Section(L10n.t("การทำงาน", "Behavior", lang: lang)) {
                    Toggle(
                        L10n.t("เปิดเว็บล่าสุดอัตโนมัติเมื่อเปิดแอป", "Auto-open last app on launch", lang: lang),
                        isOn: $settings.autoOpenLastApp
                    )
                    Toggle(
                        L10n.t("อัปเดต Filter Lists อัตโนมัติ (วันละครั้ง)", "Auto-update filter lists daily", lang: lang),
                        isOn: $settings.autoUpdateFiltersOnLaunch
                    )
                }

                // Backup & Data
                Section(L10n.t("ข้อมูลและการสำรอง", "Backup & Data", lang: lang)) {
                    Button {
                        if let data = store.exportBackupJSON() {
                            backupDoc = BackupDocument(data: data)
                            showExporter = true
                        }
                    } label: {
                        Label(L10n.t("ส่งออกรายการเว็บแอป (.json)", "Export Web Apps (.json)", lang: lang), systemImage: "square.and.arrow.up")
                    }

                    Button {
                        showImporter = true
                    } label: {
                        Label(L10n.t("นำเข้ารายการเว็บแอป (.json)", "Import Web Apps (.json)", lang: lang), systemImage: "square.and.arrow.down")
                    }

                    Button(role: .destructive) {
                        showClearConfirm = true
                    } label: {
                        Label(L10n.t("ล้างคุกกี้และแคชของทุกเว็บ", "Clear All Website Data", lang: lang), systemImage: "trash.slash")
                    }
                }

                // Home Screen Shortcut Guide
                Section(L10n.t("เพิ่มไอคอน YouTube Music บนหน้าโฮม iPhone", "Add Icon to iPhone Home Screen", lang: lang)) {
                    Text(
                        L10n.t(
                            "1. เปิดแอปคำสั่งลัด (Shortcuts) บน iPhone\n2. กด + แล้วเลือกแอป AnyPWA → \"เปิดเว็บแอป (Open Web App)\"\n3. เลือก YouTube Music\n4. กดปุ่มแชร์/เมนูด้านบน → \"เพิ่มไปยังหน้าจอโฮม\"\n\nเมื่อแตะไอคอนนั้นจะเด้งเข้า YouTube Music แบบเต็มจอไร้โฆษณาทันที!",
                            "1. Open Apple Shortcuts on iPhone\n2. Tap + and choose AnyPWA → \"Open Web App\"\n3. Pick YouTube Music\n4. Tap the title menu → \"Add to Home Screen\"\n\nTapping it launches YouTube Music directly in ad-free fullscreen!",
                            lang: lang
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
                }

                Section {
                    HStack {
                        Text(L10n.t("เวอร์ชัน", "Version", lang: lang))
                        Spacer()
                        Text("1.1.0")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(L10n.t("ตั้งค่า", "Settings", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("เสร็จ", "Done", lang: lang)) { dismiss() }
                }
            }
            .fileExporter(
                isPresented: $showExporter,
                document: backupDoc,
                contentType: .json,
                defaultFilename: "AnyPWA-Backup"
            ) { result in
                if case .success = result {
                    alertMessage = L10n.t("ส่งออกไฟล์สำรองสำเร็จ", "Backup exported successfully", lang: lang)
                }
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: url) {
                        let count = store.importBackupJSON(data)
                        alertMessage = L10n.t("นำเข้าสำเร็จ \(count) รายการ", "Imported \(count) items", lang: lang)
                    }
                }
            }
            .confirmationDialog(
                L10n.t("ต้องการล้างคุกกี้และแคชของทุกเว็บหรือไม่?", "Clear cookies & cache for all web apps?", lang: lang),
                isPresented: $showClearConfirm,
                titleVisibility: .visible
            ) {
                Button(L10n.t("ล้างทั้งหมด", "Clear All", lang: lang), role: .destructive) {
                    Task {
                        await store.clearAllWebsiteData()
                        alertMessage = L10n.t("ล้างข้อมูลเว็บไซต์ทั้งหมดแล้ว", "All website data cleared", lang: lang)
                    }
                }
                Button(L10n.t("ยกเลิก", "Cancel", lang: lang), role: .cancel) {}
            }
            .alert(L10n.t("แจ้งเตือน", "Notice", lang: lang), isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
        }
    }
}
