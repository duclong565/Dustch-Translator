<p align="center">
  <img src="docs/icon.png" width="128" alt="Vorleser icon">
</p>

<h1 align="center">Vorleser 🌸</h1>

<p align="center">
  <b>Bôi đen chữ tiếng Đức ở bất kỳ app nào → nghe đọc to, xem nghĩa đúng theo ngữ cảnh.</b><br>
  App menu bar cho macOS, viết bằng Swift, giao diện màu hồng.
</p>

<p align="center">
  <img alt="macOS 26+" src="https://img.shields.io/badge/macOS-26%2B-ff5c9a">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-ff8dba">
  <img alt="License MIT" src="https://img.shields.io/badge/license-MIT-ffc4da">
</p>

> **English summary:** Vorleser is a macOS menu-bar app for German learners. Select German text in any app (browser, PDF, Notion…) and it reads it aloud and shows a small pink panel with the translation (Vietnamese or English), the article (der/die/das), plural, IPA, conjugation, definitions and examples, and picks the right meaning for the sentence using on-device Apple Intelligence. Built with Swift, AppKit and SwiftUI. No account and no API key needed.

---

## Ảnh chụp

| Hiểu ngữ cảnh | Bấm từng từ trong câu |
|:---:|:---:|
| <img src="docs/screenshots/context-heisse.png" width="340"> | <img src="docs/screenshots/sentence-chips.png" width="340"> |
| *`heiße` trong „Ich heiße Anna“ → **heißen** (tên là), không phải **heiß** (nóng)* | *Bôi đen cả câu, rồi bấm vào từ nào thì tra từ đó* |

| Theme Pixel ✦ | Pixel: câu + chip từ |
|:---:|:---:|
| <img src="docs/screenshots/pixel-theme.png" width="340"> | <img src="docs/screenshots/pixel-sentence.png" width="340"> |
| *`heiße.exe`: cửa sổ Win95 dễ thương, thỏ pixel, font VT323* | *Nền caro, dâu, hoa, sao lấp lánh* |

| Động từ tách | Tiếng Anh + theme Hồng đêm |
|:---:|:---:|
| <img src="docs/screenshots/separable-verb.png" width="340"> | <img src="docs/screenshots/english-night.png" width="340"> |
| *„Ich mache das Fenster auf“ → **aufmachen*** | *Từ đồng âm: Bank (ghế) / Bank (ngân hàng)* |

## Vì sao làm app này

Khi học tiếng Đức, gặp từ không biết đọc thì phải copy, mở Google Dịch, dán vào rồi bấm nghe, mất thời gian. Vorleser làm việc đó ngay tại chỗ: **bôi đen là nghe, là hiểu**.

## Tính năng

### 🔊 Đọc
- Bôi đen hoặc double-click là app đọc to ngay, có nút 🐢 để nghe chậm.
- Hai lựa chọn giọng đọc: **Apple** (offline, nên tải giọng *Premium*) hoặc **Google** (giống giọng GG Dịch).
- Danh từ được đọc kèm mạo từ („das Haus“), có nút nghe số nhiều, bấm vào câu ví dụ là nghe được.

### 🌍 Dịch
- Nút **🇻🇳 Tiếng Việt / 🇬🇧 English** ngay trên panel. App nhớ lựa chọn, chuyển qua lại không phải dịch lại.
- Dùng **Apple Translation** để dịch offline trên máy. Chưa tải gói ngôn ngữ thì app dùng Google.
- Phần giải nghĩa, câu ví dụ, nhãn từ (*ngoại động từ*, *trang trọng*…) và dòng ngữ pháp (*ngôi 1 số ít hiện tại*) đều được dịch sang ngôn ngữ bạn chọn. Câu tiếng Đức gốc vẫn hiện nhỏ bên dưới để bạn học.

### 📖 Từ điển (Wiktionary tiếng Đức)
- **der / die / das** được tô màu: 💙 der, 💗 die, 💚 das.
- Số nhiều, sở hữu cách, phiên âm **IPA**, tách âm tiết (`Mäd·chen`).
- Động từ: `geht · ging · ist gegangen`. Tính từ: `schöner · am schönsten`.
- Từ đã chia sẽ được đưa về từ gốc: `ging` → **gehen**, `Häuser` → **Haus**.

### 🧠 Hiểu ngữ cảnh
- Một dạng chữ có thể có nhiều từ gốc: `heiße` = *heißen* / *heiß*, `Bank` = *ghế* / *ngân hàng*, `sein` = *là* / *của anh ấy*.
- App đọc câu chứa chữ đó, rồi dùng **Apple Intelligence trên máy** (offline, miễn phí) để chọn đúng nghĩa. Nếu máy không có AI thì app chọn theo luật ngữ pháp (đại từ + động từ, mạo từ + tính từ…).
- **Động từ tách:** „Ich **mache** das Fenster **auf**“ → *aufmachen*.
- Bôi đen kèm mạo từ (`das Haus`) hoặc `sich` (`sich freuen`) vẫn tra được.

### 💗 Học
- **Sổ từ**: lưu từ bằng nút 🤍 trên panel.
- **Ôn tập** bằng flashcard lật thẻ, có đọc to.
- **Xuất CSV** để nhập vào Anki.

### 🎀 Tiện
- 3 chế độ: *bôi đen là hiện ngay*, *hiện 2 nút nhỏ 🔊 / 文A* (giống GG Dịch), hoặc *chỉ dùng phím tắt*.
- Ở chế độ tự động, app **chỉ bật lên với chữ tiếng Đức**: bôi đen tiếng Việt, tiếng Anh hay code thì không làm phiền.
- Ghim 📌 panel, lịch sử tra gần đây trên menu bar, tự mở khi đăng nhập máy.
- 3 theme: **Hồng sữa ☁️**, **Hồng đêm 🌙** và **Pixel ✦**. Theme Pixel biến panel thành cửa sổ `tên-từ.exe` kiểu Win95 dễ thương: viền pixel bậc thang, nút nổi khối, thanh tiêu đề `[–][□][×]` (nút **–** thu gọn panel chỉ còn từ và bản dịch), bản dịch hiện như bong bóng chat cạnh thỏ pixel, nền ô caro, sao lấp lánh, thanh loading dạng khối, icon menu bar trái tim pixel.
- Lưu cache từ điển: từ đã tra một lần sau đó mở trong khoảng 0.02 giây, tra được cả khi mất mạng.

## 🔄 Cập nhật tự động

App tự kiểm tra bản mới mỗi ngày bằng [Sparkle](https://sparkle-project.org). Khi có bản mới, app hiện hộp thoại có ghi chú thay đổi, người dùng bấm **Cài đặt** thì app tự tải, kiểm tra chữ ký, cài và mở lại. Kiểm tra bằng tay: menu bar → **Kiểm tra cập nhật…**, hoặc Cài đặt → **Kiểm tra ngay**.

- Nguồn cập nhật: `appcast.xml` trên [GitHub Releases](https://github.com/duclong565/Dustch-Translator/releases) (bản mới nhất).
- Mỗi bản cập nhật được ký **EdDSA**. App chỉ cài bản có chữ ký khớp với public key trong `Info.plist`.
- Bản cập nhật được ký app bằng cùng chứng chỉ nên **quyền Trợ năng được giữ nguyên**.

## Phím tắt

| Phím | Tác dụng |
|---|---|
| Bôi đen / double-click | Tra từ (tùy theo chế độ đang chọn) |
| `⌃⌥D` | Tra và đọc chữ đang bôi đen |
| `⌃⌥T` | Chỉ dịch, không đọc |
| `Esc` / click ra ngoài | Đóng panel |

## Cài đặt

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

## Phát hành bản mới (dành cho người phát triển)

```bash
./scripts/setup-updates.sh                                   # 1 lần: tạo khoá ký cập nhật
./scripts/release.sh 1.2 "Sửa lỗi panel; Thêm phím tắt mới"   # mỗi lần phát hành
```

`release.sh` sẽ: tăng số phiên bản → build → nén zip → ký EdDSA → tạo `appcast.xml` → commit, tag `v1.2`, push → tạo GitHub Release (đính kèm zip và appcast). Ghi chú thay đổi ngăn cách bằng `;`, mỗi ý thành một dòng trong hộp thoại cập nhật.

> ⚠️ **Sao lưu 2 thứ này** (password manager hoặc iCloud Keychain). Mất thì người đã cài app sẽ không nhận được cập nhật, hoặc phải cấp lại quyền:
> - Khoá ký cập nhật: `~/Library/Application Support/Vorleser-Release/sparkle_ed25519_private.key`
> - Chứng chỉ ký app: keychain `~/Library/Keychains/vorleser-signing.keychain-db` (mật khẩu `vorleser`)

## Dữ liệu & quyền riêng tư

| Việc | Ở đâu |
|---|---|
| Đọc to (giọng Apple) | Trên máy |
| Dịch (khi đã tải gói Apple) | Trên máy |
| Hiểu ngữ cảnh (Apple Intelligence) | Trên máy |
| Tra từ điển | Gửi **từ** đang tra tới `de.wiktionary.org` (lưu cache 14 ngày trong `~/Library/Caches/Vorleser`) |
| Dịch khi chưa có gói Apple, hoặc giọng Google | Gửi chữ đang tra tới Google Translate |
| Sổ từ | `~/Library/Application Support/Vorleser/words.json` |
| Kiểm tra cập nhật | Tải `appcast.xml` từ GitHub mỗi ngày một lần |

App không có tài khoản, không thu thập số liệu sử dụng, không dùng API key.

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

## Debug

```bash
swift build -c release
B=.build/release/Vorleser

$B --lookup heiße Bank ging                          # in ra các nghĩa gốc đã parse
$B --preview out.png heiße --context "Ich heiße Anna" # render panel ra ảnh PNG (thêm `en`, `night`, `pixel` nếu muốn)
$B --preview-settings out.png pixel card             # render cửa sổ Cài đặt (hoặc `words`)
$B --is-german "Tôi tên là Anna" "Wie geht es dir?"  # thử bộ lọc ngôn ngữ của chế độ tự động
$B --demo Haus --switch-lang --check-layout          # mở panel thật và kiểm tra layout

log stream --predicate 'subsystem == "app.vorleser"'  # xem log khi app đang chạy
```

## Xử lý sự cố

| Triệu chứng | Cách xử lý |
|---|---|
| Bôi đen mà không có gì xảy ra | Kiểm tra quyền Trợ năng. Nếu đã bật mà vẫn không chạy: vào Cài đặt của app → **🔧 Sửa quyền** (app tự xoá mục quyền cũ rồi xin lại, bạn chỉ cần bật lại công tắc). |
| Đã bật quyền mà app vẫn báo thiếu (máy mới cài) | Thường do mở app thẳng từ thư mục **Downloads**: macOS chạy một bản sao tạm (*App Translocation*). Vorleser tự phát hiện và đề nghị **chuyển vào Applications rồi mở lại**. Bấm đồng ý là xong. |
| Phải cấp lại quyền sau mỗi lần build | Chạy `./scripts/setup-signing.sh` một lần. |
| Không bắt được chữ trong terminal hoặc một vài app | App đó không cho đọc vùng chọn, dùng `⌃⌥D` (sẽ dùng ⌘C dự phòng). |
| Bản dịch ghi nguồn „Google“ | Tải gói ngôn ngữ Apple trong Cài đặt để dịch offline. |
| Không có thẻ „🧠 Trong câu này“ | Cần câu xung quanh: bôi đen cả câu rồi bấm vào chip của từ, hoặc dùng app/trình duyệt cho đọc ngữ cảnh. |
| `MAC verification failed` khi chạy setup-signing | Đã sửa: script dùng `/usr/bin/openssl` của macOS thay cho OpenSSL 3 của Homebrew. |

## Dự định

- [ ] Tùy chỉnh phím tắt
- [ ] Ôn tập lặp lại ngắt quãng (spaced repetition)
- [ ] Tô màu der/die/das ngay trên trang web
- [ ] Thêm ngôn ngữ đích khác

## Ghi công

- Font pixel: [VT323](https://fonts.google.com/specimen/VT323) và [Tiny5](https://fonts.google.com/specimen/Tiny5), giấy phép [SIL OFL 1.1](Resources/Fonts) (file giấy phép nằm cạnh font).
- Dữ liệu từ điển: [Wiktionary tiếng Đức](https://de.wiktionary.org), giấy phép [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
- Dịch: Apple Translation / Google Translate. Giọng đọc: AVSpeechSynthesizer / Google.

## License

[MIT](LICENSE) © 2026 duclong565
