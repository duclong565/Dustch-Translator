# Vorleser: tài liệu cho người phát triển

## Build từ mã nguồn

### Yêu cầu
- **macOS 26** trở lên.
- Command Line Tools: `xcode-select --install` (không cần Xcode).
- Không bắt buộc: Apple Intelligence (để hiểu ngữ cảnh), giọng Đức *Premium*.

### Build & cài

```bash
git clone https://github.com/duclong565/Dustch-Translator.git
cd Dustch-Translator

./scripts/setup-signing.sh    # chạy 1 lần: tạo chứng chỉ ký cố định (xem bên dưới)
./scripts/build.sh --install  # build rồi cài vào /Applications và mở luôn
```

`./scripts/build.sh` (không có `--install`) chỉ tạo `build/Vorleser.app` và `build/Vorleser.zip`.

### Lần đầu mở app
1. Cấp quyền **Trợ năng** (Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Trợ năng → bật **Vorleser**). App cần quyền này để đọc chữ bạn bôi đen ở app khác.
2. Trong **Cài đặt** của app, bấm **Tải gói Đức → Việt/Anh** để dịch offline.
3. Nên làm: tải giọng Đức *Premium* (Cài đặt hệ thống → Trợ năng → Nội dung được đọc → Giọng hệ thống → Quản lý giọng → Tiếng Đức → *Anna Premium*).

### Vì sao cần `setup-signing.sh`?
macOS gắn quyền Trợ năng với chữ ký của app. Nếu ký ad-hoc, mỗi lần build lại là một chữ ký mới, nên lần nào cũng phải cấp quyền lại. Script này tạo một chứng chỉ tự ký tên **„Vorleser Local Signing“** trong một keychain riêng (`~/Library/Keychains/vorleser-signing.keychain-db`), không đụng vào keychain chính. Từ đó mỗi bản build đều ký cùng một chứng chỉ, nên quyền được giữ lại. Bỏ qua bước này thì app vẫn chạy, chỉ là phải cấp lại quyền sau mỗi lần build.

### Cài cho máy khác
Gửi file `build/Vorleser.zip`, giải nén rồi kéo vào **Applications**. App không được notarize nên lần đầu phải **chuột phải → Mở**, hoặc chạy:

```bash
xattr -cr /Applications/Vorleser.app
```

## Phát hành bản mới

```bash
./scripts/setup-updates.sh                                   # 1 lần: tạo khoá ký cập nhật
./scripts/release.sh 1.5 "Sửa lỗi panel; Thêm phím tắt mới"   # mỗi lần phát hành
```

`release.sh` sẽ: tăng số phiên bản → build → nén zip → ký EdDSA → tạo `appcast.xml` → commit, tag, push → tạo GitHub Release (đính kèm zip và appcast). App đã cài đọc `releases/latest/download/appcast.xml` mỗi ngày một lần và hỏi người dùng có muốn cập nhật không.

> ⚠️ **Sao lưu 2 thứ này** (password manager hoặc iCloud Drive). Mất thì người đã cài app sẽ không nhận được cập nhật, hoặc phải cấp lại quyền Trợ năng:
> - Khoá ký cập nhật: `~/Library/Application Support/Vorleser-Release/sparkle_ed25519_private.key`
> - Chứng chỉ ký app: keychain `~/Library/Keychains/vorleser-signing.keychain-db` (tạo bởi `setup-signing.sh`)
>
> Khi đổi máy: **khôi phục** hai thứ trên, **đừng** chạy lại hai script `setup-*` vì chúng sẽ tạo khoá mới.

## Kiến trúc

```mermaid
flowchart LR
    A[Bôi đen / ⌃⌥D] --> B[SelectionReader<br/>AX API, dự phòng ⌘C<br/>+ câu xung quanh]
    B --> C[LookupModel]
    C --> D[Wiktionary<br/>parse wikitext + cache]
    C --> E[Translator<br/>Apple Translation → Google]
    C --> F[ContextSense<br/>Apple Intelligence + luật ngữ pháp]
    C --> G[Speaker<br/>AVSpeech / Google TTS]
    C --> H[LookupView<br/>panel SwiftUI nổi]
```

```
Sources/Vorleser/
  AppDelegate.swift      menu bar, phím tắt, điều phối chung
  SelectionReader.swift  lấy vùng chọn (AX / ⌘C), lấy câu xung quanh, lọc ngôn ngữ, theo dõi chuột
  ScreenText.swift       chụp vùng màn hình (⌃⌥S), nhận chữ bằng Vision, nối từ ngắt dòng
  Wiktionary.swift       tải + parse de.wiktionary (từ gốc, giống, số nhiều, IPA, nghĩa…), cache
  ContextSense.swift     chọn nghĩa theo câu (AI trên máy + luật ngữ pháp), động từ tách
  Translator.swift       Apple Translation, dự phòng Google, cache
  Speaker.swift          đọc to bằng giọng Apple / Google
  LookupModel.swift      trạng thái của panel tra từ
  LookupView.swift       giao diện panel
  Panels.swift           NSPanel nổi không chiếm focus, tự co giãn, nút bubble
  SettingsView.swift     Cài đặt, Sổ từ, Ôn tập (flashcard)
  VocabStore.swift       lưu sổ từ, xuất CSV cho Anki
  Theme.swift            bảng màu hồng sữa / hồng đêm / pixel
  PixelKit.swift         bộ UI pixel: viền bậc thang, nút nổi khối, sprite tự viền, nền caro, khung cửa sổ .exe
  HotKey.swift           phím tắt toàn cục (Carbon)
  Updater.swift          tự cập nhật (Sparkle)
scripts/
  build.sh               build → .app → ký → zip (→ cài)
  setup-signing.sh       tạo chứng chỉ ký cố định
  make-icon.swift        vẽ icon app
  setup-updates.sh       tạo khoá EdDSA để ký bản cập nhật
  release.sh             phát hành: version → build → ký → appcast → GitHub Release
```

Một vài quyết định kỹ thuật:
- **Panel không chiếm focus** (`NSPanel` + `.nonactivatingPanel`): bạn vẫn đang gõ hay cuộn trong trình duyệt khi panel mở.
- **Đo kích thước panel bằng một view riêng không hiển thị:** hosting view thật không tự đổi kích thước cửa sổ, nên panel giữ nguyên mép trên khi nội dung giãn ra.
- **AI chỉ được dùng để chọn từ gốc và đưa nghĩa ngắn**, chọn trong danh sách đánh số lấy từ Wiktionary. Phần ngữ pháp luôn lấy từ Wiktionary, vì phần giải thích ngữ pháp do mô hình nhỏ trên máy viết ra có lúc sai.

## Debug & kiểm thử

```bash
swift build -c release
B=.build/release/Vorleser

$B --lookup heiße Bank ging                          # in ra các nghĩa gốc đã parse
$B --preview out.png heiße --context "Ich heiße Anna" # render panel ra ảnh PNG (thêm `en`, `night`, `pixel` nếu muốn)
$B --preview-settings out.png pixel card             # render cửa sổ Cài đặt (hoặc `words`)
$B --is-german "Tôi tên là Anna" "Wie geht es dir?"  # thử bộ lọc ngôn ngữ của chế độ tự động
$B --ocr-check                                       # kiểm tra cách nối dòng sau khi nhận chữ
$B --ocr anh.png                                     # in ra chữ đọc được từ ảnh (lần đầu mất khoảng 30 giây)
$B --demo Haus --switch-lang --check-layout          # mở panel thật và kiểm tra layout

log stream --predicate 'subsystem == "app.vorleser"'  # xem log khi app đang chạy
```


### Kiểm thử nhanh trước khi phát hành
```bash
B=.build/release/Vorleser
$B --preview out.png Mach --context "Mach bitte die Tür zu."   # động từ tách ở câu mệnh lệnh → zumachen
$B --preview out.png heiße --context "Die heiße Suppe ist lecker."
$B --preview out.png Krankenversicherungskarte                  # tách từ ghép
$B --preview out.png Kuhlschrank                                # gợi ý sửa chính tả
$B --is-german "hello" "xin chào" "Haus" "camelCase"            # bộ lọc của chế độ tự động
```
Các lệnh render (`--preview`, `--lookup`, …) không ghi đè cài đặt của bạn.

## Sự cố khi build

| Triệu chứng | Cách xử lý |
|---|---|
| Phải cấp lại quyền sau mỗi lần build | Chạy `./scripts/setup-signing.sh` một lần. |
| `MAC verification failed` khi chạy setup-signing | Đã sửa: script dùng `/usr/bin/openssl` của macOS thay cho OpenSSL 3 của Homebrew. |

## Widget và Kho từ

- `Sources/VorleserWidget`: app extension, `scripts/build.sh` đóng gói vào `Contents/PlugIns` và ký với `Resources/Widget/Widget.entitlements`. Widget chỉ đọc `~/Library/Application Support/Vorleser/` (ngoại lệ sandbox chỉ đọc), vì App Group cần team ID.
- Nút trên widget (`ArticleWidget.swift`) cần `Resources/Widget/Metadata.appintents`. Sửa AppIntent thì chạy lại `./scripts/make-widget-metadata.sh` (cần Xcode.app) rồi commit.
- Sau khi cập nhật, tiến trình widget cũ còn chạy làm macOS báo „Bundle version did not match“ và không vẽ lại widget; `restartWidgetAfterUpdate()` xử lý việc này. Xem log: `/usr/bin/log show --last 5m --predicate 'process == "chronod" AND eventMessage CONTAINS "Vorleser.Widget"'`
- `Resources/Packs/*.json`: danh sách từ theo trình độ. `PackStore` chọn từ mới mỗi ngày và ghi `upcoming.json` và `widget-count.txt` để widget luôn đủ từ.
- Thử nhiều ngày mà không đụng Sổ từ thật: `CFFIXED_USER_HOME=/tmp/x .build/release/Vorleser --packs-days 7`
- Xem giao diện: `.build/release/Vorleser --preview-settings out.png packs [pixel]`

## Bản iPhone (`ios/`)

- Mở `ios/Vorleser.xcodeproj` trong Xcode. Project do `python3 ios/make-project.py` tạo ra: thêm hay đổi tên file thì sửa danh sách trong script rồi chạy lại.
- Dùng chung với bản Mac: `VocabStore.swift`, `PackStore.swift`, toàn bộ `Sources/VorleserWidget`, `Resources/Packs`. Không đưa AppKit/UIKit vào các file này.
- App và widget trao đổi dữ liệu qua App Group `group.app.vorleser.ios`.
- Team ký app để trong `ios/Config/Local.xcconfig` (không commit): `DEVELOPMENT_TEAM = XXXXXXXXXX`
- Kiểm tra tự động (bấm qua app, đặt widget và đoán mạo từ): `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project ios/Vorleser.xcodeproj -scheme Vorleser -destination "platform=iOS Simulator,name=VorleserTest" -derivedDataPath build/ios-dd CODE_SIGN_IDENTITY=- test`
