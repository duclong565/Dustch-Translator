# Screen Capture Lookup Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `⌃⌥S` → kéo khung quanh chữ → panel tra từ mở ra như khi bôi đen.

**Architecture:** File mới `ScreenText.swift` lo việc chụp (`/usr/sbin/screencapture`), OCR (Vision) và ghép dòng. `AppDelegate` lo phím tắt, quyền, thông báo, rồi gọi `present` có sẵn. Không sửa `LookupModel` hay `LookupView`.

**Tech Stack:** Swift, AppKit, Vision (`RecognizeTextRequest`), Carbon hotkey có sẵn. Không thêm thư viện.

**Spec:** `docs/superpowers/specs/2026-12-23-screen-capture-lookup-design.md`

## Global Constraints

- macOS 26.0 trở lên; build bằng Command Line Tools, không cần Xcode.
- OCR chạy trên máy, ngôn ngữ `de-DE`, mức `.accurate`, bật `usesLanguageCorrection`.
- Giới hạn 800 ký tự, giống `SelectionReader.normalize`.
- Không ghi nội dung chữ vào log, chỉ ghi độ dài. Xoá file ảnh tạm trên mọi nhánh.
- Chữ trên giao diện bằng tiếng Việt; comment trong code bằng tiếng Anh.
- Repo không có test target: kiểm thử bằng cờ debug trong `main.swift`, theo cách đang dùng.
- Làm trên nhánh `feature/screen-capture`. Không push, không phát hành.

## Review Focus

1. Lần OCR đầu tiên trên máy mất khoảng 26 giây (đã đo): khởi động trước lúc mở app, và báo „đang chuẩn bị“ nếu người dùng chụp sớm hơn (Task 2).
2. Từ ghép có gạch nối thật bị ngắt dòng (`E-Mail-` / `Adresse`): ra `E-Mail-Adresse` (Task 1).
3. Vùng chỉ có số hoặc ký hiệu: báo không thấy chữ, không mở panel rỗng (Task 1).
4. Bấm `⌃⌥S` hai lần liên tiếp: chỉ có một khung chọn (Task 2).
5. Vẫn giữ `⌃` từ phím tắt khi kéo khung: `screencapture` sẽ ghi đè clipboard, nên phải chờ nhả phím (Task 2).
6. Vừa cấp quyền nhưng macOS chưa áp dụng: thông báo có nhắc mở lại app (Task 2).

---

### Task 1: Nhận chữ từ ảnh

**Files:**
- Create: `Sources/Vorleser/ScreenText.swift`
- Modify: `Sources/Vorleser/main.swift` (hai cờ debug mới)

**Interfaces:**
- Consumes: `SelectionReader.normalize(_ raw: String) -> String?`
- Produces:
  - `enum ScreenText`
  - `static func join(_ lines: [String]) -> String`
  - `static func recognize(_ url: URL) async throws -> [String]`

- [ ] **Step 1: Viết kiểm tra `--ocr-check` trong `main.swift`**

Dùng `precondition` (vẫn chạy ở bản release), cuối cùng in `ocr-check ok` rồi `exit(0)`:

```swift
precondition(ScreenText.join(["Arztbesuch vor-", "legen."]) == "Arztbesuch vorlegen.")
precondition(ScreenText.join(["Vor-", "und Nachname"]) == "Vor- und Nachname")
precondition(ScreenText.join(["E-Mail-", "Adresse"]) == "E-Mail-Adresse")
precondition(ScreenText.join(["Ich heiße", "Anna."]) == "Ich heiße Anna.")
precondition(SelectionReader.normalize(ScreenText.join(["Kühlschrank"])) == "Kühlschrank")
precondition(SelectionReader.normalize(ScreenText.join([])) == nil)
precondition(SelectionReader.normalize(ScreenText.join(["12:30", "—"])) == nil)
```

- [ ] **Step 2: Chạy `swift build -c release`.** Cần thấy: lỗi `cannot find 'ScreenText' in scope`.

- [ ] **Step 3: Viết `ScreenText.swift`**

Quy tắc của `join` khi dòng kết thúc bằng chữ cái + `-` (Vision trả về `-` cho mọi loại dấu nối đã thử):
  - Từ đầu dòng sau là `und`, `oder`, `bzw.` hoặc `sowie`: giữ dấu nối và thêm dấu cách.
  - Dòng sau bắt đầu bằng chữ thường: bỏ dấu nối, viết liền.
  - Dòng sau bắt đầu bằng chữ hoa: giữ `-`, viết liền.
  - Còn lại: nối bằng dấu cách.

`recognize`: trả về `topCandidates(1)` của từng observation, theo thứ tự Vision đưa ra.

- [ ] **Step 4: Thêm cờ `--ocr <ảnh>`** in ra từng dòng của `recognize`, rồi chữ sau `join` + `normalize`.

- [ ] **Step 5: Kiểm tra**

```bash
swift build -c release
.build/release/Vorleser --ocr-check
.build/release/Vorleser --ocr docs/screenshots/sentence-chips.png
```
Lần `--ocr` đầu có thể mất khoảng 30 giây, không phải treo. Cần thấy: `ocr-check ok`; lệnh sau in ra `Ich gehe morgen mit meiner` và `Frau ins Kino.`

- [ ] **Step 6: Commit** `Read German text from an image (on-device OCR)`

---

### Task 2: Chụp vùng và mở panel

**Files:**
- Modify: `Sources/Vorleser/ScreenText.swift` (chụp, quyền)
- Modify: `Sources/Vorleser/AppDelegate.swift` (phím tắt, menu, luồng chụp, chặn thao tác kéo, nút gợi ý)
- Modify: `Sources/Vorleser/SettingsView.swift:167` (dòng giới thiệu phím tắt)
- Modify: `README.md` (bảng Phím tắt, mục Tiện), `docs/DEVELOPMENT.md` (danh sách file, cờ debug)

**Interfaces:**
- Consumes: mọi thứ Task 1 tạo ra; `present(_:context:at:speak:)`; `bubble.showHint(_:button:at:duration:action:)`; `HotKey(keyCode:modifiers:id:handler:)`
- Produces:
  - `static func ScreenText.openPermissionSettings()` (`x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture`)
  - `static func ScreenText.captureRegion() async -> URL?` (nil khi người dùng huỷ)
  - `AppDelegate.captureAndLookUp()`

- [ ] **Step 1: Viết `captureRegion`**

Chạy `/usr/sbin/screencapture -i -s -x <temporaryDirectory/vorleser-UUID.png>` qua `terminationHandler` trong một continuation. `run()` ném lỗi thì handler không bao giờ chạy, nên phải `resume` ngay trong `catch`. Không có file sau khi chạy xong nghĩa là đã huỷ.

- [ ] **Step 2: Viết `captureAndLookUp()`**

Biến `private var capturing = false`, `private var ocrReady = false`. Thứ tự:
  1. Đang `capturing` thì thoát.
  2. `CGPreflightScreenCaptureAccess()` sai: gọi `CGRequestScreenCaptureAccess()`, hiện thông báo quyền, rồi thoát.
  3. Đặt `capturing = true`, ẩn bubble, chờ nhả `⌃` và `⌥`, rồi gọi `captureRegion`.
  4. Chờ nhả chuột (Esc giữa lúc kéo), rồi đặt `capturing = false` sau 0,3 giây, vì `SelectionWatcher` báo thao tác kéo trễ 0,12 giây. Không đợi OCR xong, để lúc khởi động OCR vẫn bôi đen tra được.
  5. Chưa `ocrReady`: hiện thông báo đang chuẩn bị. Gọi `recognize`, xoá file bằng `defer`.
  6. Trên 800 ký tự: báo quá dài. `normalize` ra nil hoặc OCR lỗi: báo không thấy chữ. Còn lại: `present(text, at: p, speak: settings.autoSpeak)`.

Thông báo:

| Trường hợp | Nội dung | Nút |
|---|---|---|
| Chưa có quyền | `🔒 Cần quyền Ghi màn hình (bật xong hãy mở lại Vorleser)` | `Mở Cài đặt`, hiện 8 giây |
| OCR chưa khởi động xong | `⏳ Đang chuẩn bị nhận chữ lần đầu, chờ chút nhé` | không, hiện 30 giây |
| Không thấy chữ | `🙈 Không thấy chữ, thử kéo khung sát chữ hơn nhé` | không |
| Quá dài | `✂️ Nhiều chữ quá, chọn vùng nhỏ hơn nhé` | không |

- [ ] **Step 3: Nối vào app**

  - `applicationDidFinishLaunching`: chạy `recognize` trên `AppIcon.icns` để khởi động Vision, xong thì `ocrReady = true`.
  - `showHint`: giới hạn mép phải trong màn hình chứa con trỏ.
  - `handleSelectionGesture`: thoát ngay khi `capturing`.
  - Phím tắt: `kVK_ANSI_S`, `controlKey | optionKey`, `id: 3`.
  - Menu: `Chụp vùng để dịch`, phím `s`, đặt sau „Chỉ dịch (không đọc)“; gọi thẳng `captureAndLookUp`.
  - Thông báo „Chưa thấy chữ nào được bôi đen“ trong `lookupFromHotkey`: thêm nút `Chụp vùng này`, `duration: 6`, gọi `captureAndLookUp()`.

- [ ] **Step 4: Cập nhật dòng phím tắt trong Cài đặt, README và DEVELOPMENT.md.** README cập nhật thêm bảng quyền riêng tư, bảng sự cố và ghi chú quyền Ghi màn hình; ghi rõ: ảnh chỉ xử lý trên máy; chữ nhận được có thể gửi tới Google như khi bôi đen.

- [ ] **Step 5: Build và cài**

```bash
swift build -c release && .build/release/Vorleser --ocr-check
./scripts/build.sh --install
```
Cần thấy: `ocr-check ok`, rồi `💗 Installed to /Applications`.

- [ ] **Step 6: Kiểm tra trên app thật** (người dùng phải tự bật quyền Ghi màn hình)

  - Chưa có quyền: `⌃⌥S` hiện thông báo; bôi đen vẫn tra được.
  - `Kühlschrank` ra **der Kühlschrank**.
  - „Ich heiße Anna und wohne in Berlin.“: bấm `heiße` ra **heißen**.
  - Panel hiện trong vòng 1 giây sau khi thả chuột (đo khi OCR đã khởi động).
  - Giữ `⌃⌥` thêm 1 giây: khung chọn chỉ hiện sau khi nhả.
  - Kéo khung trên đoạn chữ đang được bôi đen: chỉ có một panel, đúng chữ vừa chụp.
  - Clipboard giữ nguyên: đặt `pbcopy` trước, so `pbpaste` sau.
  - Esc: không có thông báo, lần chụp sau vẫn chạy. Bấm `⌃⌥S` hai lần: một khung chọn.
  - Vùng trống và vùng rất dài: đúng thông báo.
  - Màn hình phụ, nếu có: panel mở đúng màn hình.
  - `ls "$TMPDIR" | grep '^vorleser-.*png'` không in gì.

Mục nào không thử được thì ghi rõ là chưa thử.

- [ ] **Step 7: Commit** `Look up text from a screen region (⌃⌥S)`
