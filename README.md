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
- App đọc câu chứa chữ đó, rồi **dịch cả câu** (như Google Dịch) và lấy nghĩa của chữ ngay trong câu đã dịch, kết hợp từ điển Wiktionary và luật ngữ pháp (đại từ + động từ, mạo từ + giống, động từ tách…). Không đoán bằng AI. AI trên máy (Apple Intelligence) chỉ là tuỳ chọn trong Cài đặt.
- **Thành ngữ** lấy từ Wiktionary: „Er hat mir einen **Bären aufgebunden**“ → *jemandem einen Bären aufbinden* = nói dối, lừa ai.
- **Động từ tách:** „Ich **mache** das Fenster **auf**“ → *aufmachen*.
- Bôi đen kèm mạo từ (`das Haus`) hoặc `sich` (`sich freuen`) vẫn tra được.
- Câu mệnh lệnh và câu hỏi đầu câu: „**Mach** bitte die Tür **zu**“ → *zumachen* (đóng), „**Gehen** wir?“ → *gehen*.
- **Từ ghép**: `Krankenversicherungskarte` → *Krankenversicherung + Karte*, bấm từng phần để tra. **Gõ sai** thì app gợi ý: „Kuhlschrank → *Kühlschrank*?“

### 💗 Học
- **Sổ từ**: lưu từ bằng nút 🤍 trên panel.
- **Kho từ**: 1000 từ A1–C1 theo 50 chủ đề, có nghĩa và câu ví dụ tiếng Việt (do Claude soạn, mạo từ và số nhiều đối chiếu với Wiktionary). Mỗi ngày app tự chuyển từ mới sang Sổ từ (mặc định 5, chọn 2/5/10/20 hoặc tự nhập 1–50); đổi trình độ, chủ đề hoặc tắt trong tab Kho từ.
- **Widget trên màn hình nền**: bấm chuột phải vào màn hình nền → **Sửa widget** → **Vorleser**. Xoay vòng các từ trong ngày (5 đến 20 từ), đổi từ khoảng nửa giờ một lần. Có hai loại: **Từ lúc này** và **Đoán der/die/das** (bấm đoán ngay trên widget).
- **Ôn tập** bằng flashcard lật thẻ, có đọc to: nút **Nhớ rồi / Chưa nhớ**, từ nhớ rồi sẽ gặp lại sau 1, 2, 4, 8… ngày (lặp lại ngắt quãng).
- **Xuất CSV** để nhập vào Anki.

### 🎀 Tiện
- **Chụp vùng để dịch** (`⌃⌥S`): chữ trong ảnh, PDF scan, phụ đề, slide… không bôi đen được thì kéo khung quanh chữ, app nhận chữ ngay trên máy rồi mở panel như thường. Lần đầu dùng cần bật quyền **Ghi màn hình** rồi mở lại app; các tính năng khác không cần quyền này.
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
| `⌃⌥S` | Kéo khung quanh chữ không bôi đen được để tra và dịch |
| `Esc` / click ra ngoài | Đóng panel |

## Cài đặt

### Cách 1: tải bản cài sẵn (khuyên dùng)
1. Vào **[Releases](https://github.com/duclong565/Dustch-Translator/releases/latest)** và tải file `Vorleser-x.y.zip`.
2. Giải nén (Safari thường tự giải nén), rồi **kéo `Vorleser.app` vào thư mục Applications**. Nếu bạn lỡ mở app ngay trong Downloads, Vorleser sẽ tự hỏi để chuyển vào Applications giúp bạn.
3. Mở Vorleser. Lần đầu macOS sẽ chặn vì app chưa được Apple công chứng (notarize): vào **Cài đặt hệ thống → Quyền riêng tư & Bảo mật**, kéo xuống và bấm **„Vẫn mở“**. Chỉ phải làm việc này một lần.
4. Bật quyền **Trợ năng** cho Vorleser khi app hỏi. App cần quyền này để đọc chữ bạn bôi đen ở app khác.
5. Nên làm: trong Cài đặt của app, bấm **Tải gói Đức → Việt/Anh** để dịch offline, nhanh hơn và không cần mạng.

Cần **macOS 26** trở lên. Sau lần cài đầu, app **tự cập nhật** (xem phần bên dưới).

### Cách 2: build từ mã nguồn
Dành cho người phát triển, xem **[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)**.

## Dữ liệu & quyền riêng tư

| Việc | Ở đâu |
|---|---|
| Đọc to (giọng Apple) | Trên máy |
| Dịch (khi đã tải gói Apple) | Trên máy |
| Nhận chữ từ vùng chụp (`⌃⌥S`) | Trên máy, ảnh bị xoá ngay. Chữ nhận được thì tra và dịch như khi bôi đen |
| Dịch câu để hiểu ngữ cảnh | Apple (trên máy) hoặc Google |
| AI trên máy (tuỳ chọn, mặc định tắt) | Trên máy |
| Tra từ điển | Gửi **từ** đang tra tới `de.wiktionary.org` (lưu cache 14 ngày trong `~/Library/Caches/Vorleser`) |
| Dịch khi chưa có gói Apple, hoặc giọng Google | Gửi chữ đang tra tới Google Translate |
| Sổ từ | `~/Library/Application Support/Vorleser/words.json` |
| Kiểm tra cập nhật | Tải `appcast.xml` từ GitHub mỗi ngày một lần |

App không có tài khoản, không thu thập số liệu sử dụng, không dùng API key.

## Dành cho người phát triển

Kiến trúc, build, ký app, phát hành cập nhật, sao lưu khoá và các lệnh debug: **[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)**.

## Xử lý sự cố

| Triệu chứng | Cách xử lý |
|---|---|
| Bôi đen mà không có gì xảy ra | Kiểm tra quyền Trợ năng. Nếu đã bật mà vẫn không chạy: vào Cài đặt của app → **🔧 Sửa quyền** (app tự xoá mục quyền cũ rồi xin lại, bạn chỉ cần bật lại công tắc). |
| Đã bật quyền mà app vẫn báo thiếu (máy mới cài) | Thường do mở app thẳng từ thư mục **Downloads**: macOS chạy một bản sao tạm (*App Translocation*). Vorleser tự phát hiện và đề nghị **chuyển vào Applications rồi mở lại**. Bấm đồng ý là xong. |
| Không bắt được chữ trong terminal hoặc một vài app | App đó không cho đọc vùng chọn, dùng `⌃⌥D` (sẽ dùng ⌘C dự phòng), hoặc `⌃⌥S` để chụp vùng chữ. |
| Bản dịch ghi nguồn „Google“ | Tải gói ngôn ngữ Apple trong Cài đặt để dịch offline. |
| Không có thẻ „🧠 Trong câu này“ | Cần câu xung quanh: bôi đen cả câu rồi bấm vào chip của từ, hoặc dùng app/trình duyệt cho đọc ngữ cảnh. |

## Dự định

- [ ] Tùy chỉnh phím tắt
- [x] Ôn tập lặp lại ngắt quãng (spaced repetition)
- [ ] Tô màu der/die/das ngay trên trang web
- [ ] Thêm ngôn ngữ đích khác

## Ghi công

- Font pixel: [VT323](https://fonts.google.com/specimen/VT323) và [Tiny5](https://fonts.google.com/specimen/Tiny5), giấy phép [SIL OFL 1.1](Resources/Fonts) (file giấy phép nằm cạnh font).
- Dữ liệu từ điển: [Wiktionary tiếng Đức](https://de.wiktionary.org), giấy phép [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
- Dịch: Apple Translation / Google Translate. Giọng đọc: AVSpeechSynthesizer / Google.

## License

[MIT](LICENSE) © 2026 duclong565
