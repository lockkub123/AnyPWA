# AnyPWA (iOS 17+)

แอป **AnyPWA** แบบ Native SwiftUI สำหรับ iPhone / iPad ที่เน้นความสะอาดตา **ไร้แบนเนอร์ 100%** พร้อมระบบบล็อกโฆษณาหลายชั้นครบชุด และ **YouTube Music** ที่ตั้งค่าไว้ให้พร้อมฟังเพลงแบบไร้โฆษณา + เล่นต่อได้แม้ปิดหน้าจอ!

---

## ฟีเจอร์หลัก (Features)

- **ไร้แบนเนอร์เต็มจอ (Bannerless Fullscreen)**: เลือกได้ระหว่าง *ปุ่มจิ๋วลอยขอบจอ* (ลากปรับตำแหน่งและปรับความโปร่งใสได้) หรือ *ซ่อนหมด 100%* (แตะ 3 นิ้วพร้อมกันเพื่อเปิดเมนูควบคุมด่วน)
- **ระบบบล็อกโฆษณาครบทุกชั้น (Multi-Layer Ad Blocking)**:
  - **Core Shield (ในตัวแอป)**: กฎ WebKit Native 270+ กฎ ทำงานได้ทันทีแม้ออฟไลน์
  - **Community Filter Lists**: รองรับ AdGuard Mobile Ads, AdGuard Base, AdGuard Annoyances, Peter Lowe's, EasyPrivacy, EasyList, uBlock Origin และเพิ่มลิงก์ Filter List เองได้
  - **YouTube / YouTube Music Engine**: กรองโฆษณาจาก JSON/Fetch/XHR/Player globals + ข้ามและปิดเสียงโฆษณาที่หลุดมา + ซ่อนป๊อปอัปชวนอัปเกรด Premium และแบนเนอร์ทั้งหมด
  - **SponsorBlock**: ข้ามช่วงสปอนเซอร์ / โฆษณาในคลิป / ช่วงที่ไม่ใช่เพลงอัตโนมัติ
  - **Popup & Cookie Banner Guard**: บล็อกป๊อปอัปโฆษณา (ยังล็อกอิน Google OAuth ได้ปกติ) และซ่อนแถบขออนุญาตคุกกี้
- **ฟัง YouTube Music แบบปิดหน้าจอได้**: ตั้งค่า `AVAudioSession` โหมด `.playback` + ป้องกัน YouTube Music หยุดเพลง + กดยืนยัน *"Are you still listening?"* ให้อัตโนมัติ พร้อมควบคุมผ่าน Lock Screen / Control Center / หูฟังได้ปกติ
- **แยกคุกกี้และบัญชีอิสระ (Isolated Session)**: บน iOS 17+ แต่ละเว็บแอปมี Cookie / Storage แยกจากกัน 100% สามารถเพิ่มเว็บเดิมหลายอันเพื่อแยกบัญชีได้
- **รองรับ Apple Shortcuts**: เพิ่มไอคอน YouTube Music ลงหน้าจอโฮม iPhone ได้โดยตรง
- **รองรับ 2 ภาษา**: ไทย / English (เปลี่ยนตามเครื่องหรือเลือกเองได้ในเมนูตั้งค่า)

---

## วิธีสร้างไฟล์ `.ipa` ฟรีด้วย GitHub Actions (จาก Windows ไม่ต้องมี Mac)

1. สร้าง Repository ใหม่บน [GitHub](https://github.com/new) (แนะนำให้ตั้งเป็น **Public** หรือ Private ก็ได้)
2. อัปโหลดไฟล์ทั้งหมดในโฟลเดอร์ `d:\AnyPwa` ขึ้นไปที่ Branch `main` เช่น:
   ```powershell
   git init
   git add .
   git commit -m "Initial AnyPWA iOS app"
   git branch -M main
   git remote add origin https://github.com/<USERNAME>/<REPO>.git
   git push -u origin main
   ```
3. เปิดแท็บ **Actions** บนหน้า GitHub Repository ของคุณ
4. Workflow ชื่อ **Build Unsigned IPA** จะทำงานอัตโนมัติ (ใช้เวลาประมาณ 2–4 นาที)
   - *Tip:* ถ้าต้องการเปลี่ยน Bundle ID เอง กดปุ่ม **Run workflow** แล้วกรอก `bundle_id` ได้เลย
5. เมื่อขึ้นติ๊กถูกสีเขียว กดเข้าไปใน Run นั้น แล้วดาวน์โหลดไฟล์ **`AnyPWA-unsigned-ipa`** จากหัวข้อ **Artifacts**
6. แตกไฟล์ `.zip` ที่ดาวน์โหลดมา จะได้ไฟล์ **`AnyPWA-unsigned.ipa`** พร้อมลง iPhone!

---

## วิธีติดตั้งลง iPhone จาก Windows

### วิธีที่ 1: Sideloadly (ง่ายที่สุดบน Windows)
1. ติดตั้ง [Sideloadly](https://sideloadly.io/) บน Windows (และ iTunes + iCloud เวอร์ชันที่ไม่ใช่ Microsoft Store หากเครื่องถามหา)
2. เสียบสาย USB ระหว่าง iPhone กับคอมพิวเตอร์ กด **Trust** บน iPhone
3. ลากไฟล์ `AnyPWA-unsigned.ipa` ใส่ใน Sideloadly กรอก Apple ID ของคุณ แล้วกด **Start**
4. บน iPhone ไปที่ **การตั้งค่า (Settings) → ทั่วไป (General) → VPN และการจัดการอุปกรณ์ (VPN & Device Management)** → กด **เชื่อถือ (Trust)** Apple ID ของคุณ
5. เปิด **โหมดนักพัฒนา (Developer Mode)** ใน **การตั้งค่า → ความเป็นส่วนตัวและความปลอดภัย → โหมดนักพัฒนา** (สำหรับ iOS 16+) แล้วรีสตาร์ทเครื่อง

> หมายเหตุ: หากใช้ Apple ID ฟรี แอปจะต้องกด Refresh ผ่าน Sideloadly ทุก 7 วัน

### วิธีที่ 2: SideStore / AltStore (ต่ออายุบน iPhone ได้เอง ไม่ต้องเสียบคอม)
1. ติดตั้ง **SideStore** หรือ **AltStore** บน iPhone
2. ส่งไฟล์ `AnyPWA-unsigned.ipa` เข้า iPhone แล้วกดเปิดผ่าน SideStore / AltStore เพื่อติดตั้งและ Refresh อัตโนมัติ

### วิธีที่ 3: TrollStore (ติดตั้งถาวร ไม่หมดอายุ)
- หาก iPhone ของคุณรองรับ TrollStore ให้แชร์ไฟล์ `AnyPWA-unsigned.ipa` เข้า TrollStore เพื่อติดตั้งแบบถาวร

---

## เคล็ดลับการใช้งาน YouTube Music ให้ดีที่สุด

1. เมื่อเปิดแอปครั้งแรก **YouTube Music** จะถูกสร้างไว้ให้แล้วในหน้าแรก (ตั้งค่าโหมด `YouTube Music แนะนำ` และเปิดตัวบล็อกโฆษณาครบทุกตัว)
2. แตะเข้า YouTube Music แล้วล็อกอินบัญชี Google ของคุณ (ป๊อปอัปล็อกอินจะเปิดในหน้าต่างย่อยอัตโนมัติ)
3. **อยากให้เปิดแอปแล้วเข้า YouTube Music ทันที**: เข้าเมนู **ตั้งค่า (รูปเฟือง) → เปิด "เปิดเว็บล่าสุดอัตโนมัติเมื่อเปิดแอป"**
4. **อยากได้ไอคอน YouTube Music แยกบนหน้าโฮม iPhone**:
   - เปิดแอป **คำสั่งลัด (Shortcuts)** → กด `+` → ค้นหา **AnyPWA** → เลือก **Open Web App**
   - เลือก **YouTube Music**
   - กดชื่อคำสั่งด้านบน → **เพิ่มไปยังหน้าจอโฮม (Add to Home Screen)**
5. สามารถเข้าไปกด **อัปเดตชุดกรองทั้งหมดทันที** ในหน้า **ศูนย์ป้องกันโฆษณา (ไอคอนโล่)** เพื่อดึงรายชื่อบล็อกโฆษณาล่าสุดจาก AdGuard / EasyPrivacy / Peter Lowe's ได้ตลอดเวลา
6. **ถ้าเปิดโหมดซ่อนปุ่มทั้งหมด (Gesture-Only)**: แตะหน้าจอด้วย **3 นิ้วพร้อมกัน** เพื่อเรียกเมนูควบคุมด่วน

---

## โครงสร้างโปรเจกต์

```text
AnyPwa/
├── .github/workflows/build-ipa.yml   # Build .ipa อัตโนมัติบน macos-latest
├── project.yml                       # ค่าคอนฟิก XcodeGen (iOS 17+, SwiftUI)
└── AnyPWA/
    ├── App/                          # AnyPWAApp.swift, AppDelegate.swift
    ├── Intents/                      # Apple Shortcuts (OpenWebAppIntent.swift)
    ├── Localization/                 # L10n.swift (ไทย / English)
    ├── Models/                       # WebAppItem, AdBlockFilterList, AppSettings
    ├── Resources/                    # Info.plist, Assets.xcassets, BuiltInAdBlockRules.json
    ├── Services/                     # AdBlockEngine, FilterListParser, ScriptLibrary, AudioSessionManager, WebAppStore, FaviconService
    ├── Views/                        # HomeView, BrowserContainerView, AddEditWebAppView, AdBlockSettingsView, SettingsView, Components/
    └── WebView/                      # WebViewController.swift (WKWebView Engine + Isolated Session + 3-Finger Tap)
```
