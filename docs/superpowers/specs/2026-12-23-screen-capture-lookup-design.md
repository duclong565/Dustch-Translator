# Chụp vùng màn hình để tra và dịch

Trạng thái: hướng làm và phạm vi đã được duyệt ngày 2026-12-23.

## Mục đích

Có lúc không bôi đen được chữ (PDF scan, ảnh, phụ đề, slide, trang chặn bôi đen), nên Vorleser không tra được.
Bấm `⌃⌥S`, kéo khung quanh chữ, app nhận chữ ngay trên máy rồi mở panel như khi bôi đen.

## Các cách đã cân nhắc

- **A. `screencapture -i` + Apple Vision (đã chọn):** ít code, khung chọn quen thuộc, có sẵn Esc. Cần quyền Ghi màn hình.
- **B. Tự vẽ khung + ScreenCaptureKit:** theo được theme và dịch đè lên ảnh được, nhưng nhiều code hơn mà vẫn cần quyền đó.
- **C. Đọc ảnh từ clipboard:** không cần quyền Ghi màn hình, nhưng thêm một bước và ghi đè clipboard. Để sau.

## Phạm vi bản đầu

- Phím `⌃⌥S` và mục menu „Chụp vùng để dịch“.
- OCR tiếng Đức trên máy bằng Vision; chữ nhận được đi qua `SelectionReader.normalize` rồi `AppDelegate.present`.
- Người dùng chủ động chụp nên không qua bộ lọc `looksGerman`, giống `⌃⌥D`.
- Đọc to theo cài đặt `autoSpeak`.
- Khi `⌃⌥D` / `⌃⌥T` không thấy chữ bôi đen, thông báo có thêm nút „Chụp vùng này“.
- Cập nhật README và docs/DEVELOPMENT.md.

Để sau: sửa chữ OCR sai, đọc ảnh từ clipboard, tuỳ chỉnh phím.
Không làm: dịch đè lên ảnh, dịch phụ đề liên tục, bản iPhone.

## Hành vi

| Tình huống | Xử lý |
|---|---|
| Bấm Esc khi đang chọn | Thoát, không báo lỗi |
| Không thấy chữ | „🙈 Không thấy chữ, thử kéo khung sát chữ hơn nhé“ |
| Quá 800 ký tự | Báo chọn vùng nhỏ hơn |
| Chưa có quyền Ghi màn hình | Giải thích, có nút mở đúng trang Cài đặt hệ thống |
| Bấm phím lần nữa khi đang chụp | Bỏ qua |

- Trong lúc chụp, tạm bỏ qua thao tác kéo chuột của `SelectionWatcher`, để không đọc vùng chọn hay gửi `⌘C`.
- Nối từ bị ngắt dòng: `vor-` / `legen` thành `vorlegen`. Giữ gạch nối trong `Vor-` / `und Nachname`.
- Chỉ xin quyền ở lần chụp đầu, không xin lúc mở app.

## Quyền riêng tư

Ảnh chỉ được xử lý trên máy; file tạm bị xoá ngay, kể cả khi lỗi. Không ghi nội dung chữ vào log.
Chữ nhận được đi theo luồng hiện có: lưu vào „Gần đây“, và có thể gửi tới Google khi chưa có gói dịch Apple
hoặc khi dùng giọng Google.

## Nghiệm thu

1. Chụp `Kühlschrank` ra **der Kühlschrank** và nghĩa.
2. Chụp „Ich heiße Anna und wohne in Berlin.“, bấm `heiße` ra **heißen**.
   (Câu có hơn 3 từ, vì panel chỉ hiện các từ để bấm khi văn bản dài hơn 3 từ hoặc 40 ký tự.)
3. `vor-` / `legen` thành `vorlegen`; `Vor-` / `und Nachname` thành `Vor- und Nachname`.
4. Panel hiện trong vòng 1 giây sau khi thả chuột.
5. Clipboard không đổi, không có panel thừa, không còn file ảnh.
6. Chạy đúng trên màn hình phụ.
7. Từ chối quyền Ghi màn hình thì tính năng bôi đen vẫn chạy bình thường.

## Chưa kiểm chứng

- Luồng xin quyền thật trên app đã cài, và macOS có hỏi lại định kỳ không.
- `⌃⌥S` có trùng phím với app khác không.
- Chất lượng OCR trên PDF scan mờ, chữ nghiêng và phụ đề thật. Chữ 9pt trên màn hình thường có sai vài từ khi thử.
