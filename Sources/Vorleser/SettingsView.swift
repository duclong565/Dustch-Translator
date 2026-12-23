import AVFoundation
import ServiceManagement
import SwiftUI
import Translation

enum SettingsTab: String, CaseIterable, Identifiable {
    case settings, packs, words, review
    var id: String { rawValue }
    var label: String {
        switch self {
        case .settings: return "⚙️ Cài đặt"
        case .packs: return "📚 Kho từ"
        case .words: return "💗 Sổ từ"
        case .review: return "🃏 Ôn tập"
        }
    }
}

final class SettingsRouter: ObservableObject {
    static let shared = SettingsRouter()
    @Published var tab: SettingsTab = .settings
    /// Set by the panel's "get the offline pack" button.
    @Published var requestDownload = false
}

extension Notification.Name {
    static let vorleserOpenSettings = Notification.Name("vorleserOpenSettings")
}

struct SettingsRootView: View {
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var router = SettingsRouter.shared
    private var t: Theme { settings.palette }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if t.isPixel { t.sprite(.bunny, scale: 3.5) } else { Text("🌸").font(currentUI.font(30)) }
                VStack(alignment: .leading, spacing: 0) {
                    Text(t.isPixel ? "vorleser.exe" : "Vorleser")
                        .font(t.isPixel ? .custom("VT323", size: 34) : .system(size: 22, weight: .heavy, design: .rounded))
                    Text("bôi đen là nghe, là hiểu ✨").font(currentUI.font(12, .medium))
                        .foregroundStyle(t.subtext)
                }
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.top, 34)

            HStack(spacing: 6) {
                ForEach(SettingsTab.allCases) { tab in
                    Button { router.tab = tab } label: {
                        HStack(spacing: 6) {
                            if t.isPixel {
                                t.sprite([.settings: .flower, .packs: .sparkle, .words: .heart, .review: .strawberry][tab] ?? .heart, scale: 1.5)
                                Text(String(tab.label.split(separator: " ", maxSplits: 1).last ?? ""))
                            } else {
                                Text(tab.label)
                            }
                        }
                            .font(t.isPixel ? .custom("VT323", size: 20) : .system(size: 13, weight: .bold, design: .rounded))
                            .padding(.horizontal, 14).padding(.vertical, t.isPixel ? 4 : 7)
                            .foregroundStyle(router.tab == tab ? Color.white : (t.isPixel ? t.outline : t.accent))
                            .background {
                                if t.isPixel {
                                    PixelBox(fill: router.tab == tab ? t.accent : t.accentSoft, border: t.outline, px: 2,
                                             bevel: true, shadow: router.tab != tab, pressed: router.tab == tab)
                                } else {
                                    Capsule().fill(router.tab == tab ? t.accent : t.accentSoft)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)

            Group {
                switch router.tab {
                case .settings: GeneralSettingsView()
                case .packs: PacksView()
                case .words: WordsView()
                case .review: ReviewView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .pixelButtons(t)
        }
        .frame(minWidth: 540, minHeight: 620)
        .background {
            if t.isPixel { CheckerBackground(t: t, cell: 14).ignoresSafeArea() } else { t.background.ignoresSafeArea() }
        }
        .foregroundStyle(t.text)
        .fontDesign(t.isPixel ? nil : .rounded)
        .font(t.isPixel ? .custom("VT323", size: 18) : nil)
        .tint(t.accent)
        .environment(\.colorScheme, t.scheme)
    }
}

struct Card<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    @ObservedObject private var settings = AppSettings.shared
    var body: some View {
        let t = settings.palette
        if t.isPixel {
            // Each card is a tiny window with its own title bar.
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(title).font(.custom("VT323", size: 20)).foregroundStyle(t.outline)
                    Spacer()
                    t.sprite(.close, scale: 1.5, icon: t.outline.opacity(0.5))
                }
                .padding(.horizontal, 10).frame(height: 26)
                .background(t.titleBar)
                Rectangle().fill(t.outline).frame(height: 2)
                VStack(alignment: .leading, spacing: 10) { content }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .clipShape(PixelRect(px: 2))
            .padding(2)
            .background(PixelBox(fill: t.card, border: t.outline, px: 2, shadow: true))
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(currentUI.font(13, .heavy)).foregroundStyle(t.accent)
                content
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.card))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(t.border, lineWidth: 1))
        }
    }
}

// MARK: - General settings

struct GeneralSettingsView: View {
    @ObservedObject private var settings = AppSettings.shared
    @State private var trusted = SelectionReader.isTrusted
    @State private var copied = false
    @State private var langStatus: LanguageAvailability.Status?
    @State private var downloadConfig: TranslationSession.Configuration?
    @State private var loginEnabled = SMAppService.mainApp.status == .enabled
    @State private var autoUpdate = Updater.shared.automaticallyChecks
    @State private var voices: [AVSpeechSynthesisVoice] = Speaker.germanVoices()
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()
    private var t: Theme { settings.palette }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                permissionCard
                Card(title: "🖱️ Khi bôi đen chữ") {
                    Picker("", selection: $settings.mode) {
                        ForEach(TriggerMode.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.radioGroup)
                    .labelsHidden()
                    Toggle("Tự đọc to khi panel hiện ra", isOn: $settings.autoSpeak)
                    Toggle("Chỉ tự bật với chữ tiếng Đức (bỏ qua tiếng Việt, tiếng Anh, code)", isOn: $settings.germanOnly)
                    Toggle("Dùng ⌘C dự phòng khi app không cho đọc vùng chọn", isOn: $settings.copyFallback)
                    Text("Phím tắt mọi lúc: **⌃⌥D** tra + đọc · **⌃⌥T** chỉ dịch (không đọc) · **⌃⌥S** chụp vùng để dịch · **Esc** đóng panel.")
                        .font(currentUI.font(11)).foregroundStyle(t.subtext)
                }
                Card(title: "🔊 Giọng đọc") {
                    Picker("Nguồn", selection: $settings.voiceEngine) {
                        ForEach(VoiceEngine.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if settings.voiceEngine == .apple {
                        Picker("Giọng", selection: $settings.appleVoiceID) {
                            Text("Tự chọn giọng hay nhất").tag("")
                            ForEach(voices, id: \.identifier) { v in
                                Text("\(v.name) · \(v.language) · \(qualityLabel(v.quality))").tag(v.identifier)
                            }
                        }
                        Text("Mẹo: tải giọng **Premium** (vd. Anna/Petra Premium) trong Cài đặt hệ thống → Trợ năng → Nội dung được đọc → Giọng hệ thống → Quản lý giọng → Tiếng Đức. Nghe tự nhiên hơn nhiều 💕")
                            .font(currentUI.font(11)).foregroundStyle(t.subtext)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("Giọng Google cần mạng; nếu bị chặn sẽ tự chuyển về giọng Apple.")
                            .font(currentUI.font(11)).foregroundStyle(t.subtext)
                    }
                    HStack {
                        Text("Tốc độ")
                        Slider(value: $settings.rate, in: 0.25...0.6)
                        Text(speedLabel).font(currentUI.font(11, .bold)).frame(width: 64)
                    }
                    Button("▶︎ Nghe thử") { Speaker.shared.speak("Guten Morgen! Ich hab dich lieb.") }
                }
                Card(title: "🌍 Dịch") {
                    Picker("Dịch sang", selection: $settings.target) {
                        ForEach(TargetLang.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: settings.target) { refreshLang() }
                    HStack {
                        Circle().fill(langStatus == .installed ? Color.green : Color.orange).frame(width: 8, height: 8)
                        Text(langStatusText).font(currentUI.font(12))
                        Spacer()
                        if langStatus != .installed {
                            Button("Tải gói Đức → \(settings.target == .vi ? "Việt" : "Anh")") {
                                if downloadConfig == nil {
                                    downloadConfig = .init(source: Locale.Language(identifier: "de"),
                                                           target: Locale.Language(identifier: settings.target.rawValue))
                                } else {
                                    downloadConfig?.invalidate()
                                }
                            }
                        }
                    }
                    Text("Dịch offline ngay trên máy bằng Apple Translation. Chưa tải thì tạm dùng Google (cần mạng).")
                        .font(currentUI.font(11)).foregroundStyle(t.subtext)
                    Text("Nghĩa trong câu lấy từ bản dịch cả câu + từ điển Wiktionary + luật ngữ pháp — không đoán.")
                        .font(currentUI.font(11)).foregroundStyle(t.subtext)
                    Toggle(ContextSense.aiAvailable
                           ? "Dùng thêm AI trên máy (Apple Intelligence) khi chưa chắc — thử nghiệm"
                           : "Dùng thêm AI trên máy — máy này không có Apple Intelligence",
                           isOn: $settings.useAI)
                        .disabled(!ContextSense.aiAvailable)
                }
                Card(title: "🎀 Giao diện, khởi động & cập nhật") {
                    Picker("Theme", selection: $settings.theme) {
                        ForEach(ThemeChoice.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if Updater.shared.isAvailable {
                        HStack {
                            Toggle("Tự kiểm tra bản mới mỗi ngày", isOn: $autoUpdate)
                                .onChange(of: autoUpdate) { _, on in Updater.shared.automaticallyChecks = on }
                            Spacer()
                            Button("Kiểm tra ngay") { Updater.shared.checkForUpdates() }
                        }
                    }
                    Text("Phiên bản \(Updater.version)").font(currentUI.font(11)).foregroundStyle(t.subtext)
                    Toggle("Mở Vorleser khi đăng nhập máy", isOn: $loginEnabled)
                        .onChange(of: loginEnabled) { _, on in
                            do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                            catch { loginEnabled = SMAppService.mainApp.status == .enabled }
                        }
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 22)
        }
        .scrollIndicators(.hidden)
        .translationTask(downloadConfig) { session in
            try? await session.prepareTranslation()
            await MainActor.run { refreshLang() }
        }
        .onAppear {
            refreshLang()
            voices = Speaker.germanVoices()
            startRequestedDownload()
        }
        .onChange(of: SettingsRouter.shared.requestDownload) { startRequestedDownload() }
        .onReceive(timer) { _ in trusted = SelectionReader.isTrusted }
    }

    private var permissionCard: some View {
        Card(title: trusted ? "✅ Đã có quyền Trợ năng" : "🔐 Cần quyền Trợ năng") {
            if trusted {
                Text("Vorleser đọc được chữ bạn bôi đen ở mọi app. Yay! 🎉").font(currentUI.font(12))
            } else {
                if PermissionDoctor.needsMove {
                    Text(PermissionDoctor.isTranslocated
                         ? "⚠️ macOS đang chạy Vorleser từ một **bản sao tạm** (do mở thẳng từ thư mục tải về), nên bật quyền cũng không có tác dụng. Bấm nút dưới để chuyển app vào Applications."
                         : "⚠️ Vorleser chưa nằm trong **Applications**. Chuyển vào đó để quyền Trợ năng hoạt động ổn định.")
                        .font(currentUI.font(12))
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Chuyển vào Applications và mở lại") { PermissionDoctor.moveToApplications() }
                        .pixelButtons(t, prominent: true)
                } else {
                    Text("Để đọc chữ đang bôi đen trong Chrome, Safari, Notion…, hãy bật **Vorleser** trong Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Trợ năng.")
                        .font(currentUI.font(12))
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Mở cài đặt Trợ năng") {
                            SelectionReader.promptForTrust()
                            SelectionReader.openAccessibilitySettings()
                        }
                        .pixelButtons(t, prominent: true)
                        Button("Khởi động lại app") { PermissionDoctor.relaunch() }
                    }
                    Text("**Đã bật mà vẫn báo thiếu quyền?** Mục quyền cũ không khớp với bản app này. Bấm „Sửa quyền“: Vorleser xoá mục cũ rồi xin lại — bạn chỉ cần bật lại công tắc.")
                        .font(currentUI.font(11))
                        .foregroundStyle(t.subtext)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("🔧 Sửa quyền") { PermissionDoctor.resetPermission() }
                }
                Button(copied ? "✓ Đã sao chép" : "Sao chép thông tin chẩn đoán") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(PermissionDoctor.report, forType: .string)
                    copied = true
                }
                .buttonStyle(.link)
                .font(currentUI.font(11))
            }
        }
    }

    private var speedLabel: String {
        switch settings.rate {
        case ..<0.35: return "chậm 🐢"
        case ..<0.48: return "vừa 🐰"
        default: return "nhanh 🐇"
        }
    }

    private var langStatusText: String {
        switch langStatus {
        case .installed: return "Gói ngôn ngữ đã sẵn sàng (offline)"
        case .supported: return "Chưa tải gói ngôn ngữ"
        case .unsupported: return "Cặp ngôn ngữ này Apple chưa hỗ trợ"
        default: return "Đang kiểm tra…"
        }
    }

    private func qualityLabel(_ q: AVSpeechSynthesisVoiceQuality) -> String {
        switch q {
        case .premium: return "Premium ✨"
        case .enhanced: return "Nâng cao"
        default: return "Thường"
        }
    }

    private func startRequestedDownload() {
        guard SettingsRouter.shared.requestDownload else { return }
        SettingsRouter.shared.requestDownload = false
        downloadConfig = .init(source: Locale.Language(identifier: "de"), target: Locale.Language(identifier: settings.target.rawValue))
    }

    private func refreshLang() {
        let target = settings.target.rawValue
        Task {
            let s = await Translator.shared.appleStatus(to: target, fresh: true)
            await MainActor.run { langStatus = s }
        }
    }
}

// MARK: - Saved words

struct WordsView: View {
    @ObservedObject private var vocab = VocabStore.shared
    @ObservedObject private var settings = AppSettings.shared
    @State private var query = ""
    private var t: Theme { settings.palette }

    private var filtered: [SavedWord] {
        query.isEmpty ? vocab.words : vocab.words.filter {
            $0.word.localizedCaseInsensitiveContains(query) || $0.translation.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                TextField("Tìm trong sổ từ…", text: $query).textFieldStyle(.roundedBorder)
                Button("Xuất CSV cho Anki") { vocab.exportCSV() }.disabled(vocab.words.isEmpty)
            }
            .padding(.horizontal, 22)
            if vocab.words.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    if t.isPixel { t.sprite(.bunny, scale: 5) } else { Text("🌷").font(currentUI.font(44)) }
                    Text("Sổ từ còn trống").font(currentUI.font(15, .bold))
                    Text("Bấm 🤍 trên panel tra từ để lưu từ mới vào đây.")
                        .font(currentUI.font(12)).foregroundStyle(t.subtext)
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filtered) { w in WordRow(word: w) }
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, 22)
                }
                .scrollIndicators(.hidden)
            }
        }
    }
}

struct WordRow: View {
    let word: SavedWord
    @ObservedObject private var settings = AppSettings.shared
    private var t: Theme { settings.palette }

    var body: some View {
        HStack(spacing: 10) {
            Button { Speaker.shared.speak(word.display) } label: {
                Image(systemName: "speaker.wave.2.fill").foregroundStyle(t.accent)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    if let a = word.article {
                        Text(a).font(currentUI.font(14, .bold)).foregroundStyle(t.articleColor(a))
                    }
                    Text(word.word).font(currentUI.font(15, .heavy))
                    if let p = word.plural { Text("· Pl. \(p)").font(currentUI.font(11)).foregroundStyle(t.subtext) }
                }
                Text(word.translation).font(currentUI.font(12)).foregroundStyle(t.subtext).lineLimit(2)
            }
            Spacer()
            Button {
                // A word from the lists would come back tomorrow, so deleting it also marks it as done there.
                if word.source != nil { PackStore.shared.markKnown(word) } else { VocabStore.shared.remove(word) }
            } label: {
                Image(systemName: "trash").foregroundStyle(t.subtext)
            }
            .buttonStyle(.plain)
            .help("Xoá")
        }
        .padding(10)
        .themedCard(t, fill: t.card)
    }
}

// MARK: - Flashcards

struct ReviewView: View {
    @ObservedObject private var vocab = VocabStore.shared
    @ObservedObject private var settings = AppSettings.shared
    @State private var current: SavedWord?
    @State private var flipped = false
    /// After the due cards are done, the user may keep going just for fun.
    @State private var extra = false
    @AppStorage("reviewDay") private var reviewDay = ""
    @AppStorage("reviewedToday") private var reviewedStore = 0
    private var t: Theme { settings.palette }
    private var today: String { VocabStore.dayKey }
    private var reviewed: Int { reviewDay == today ? reviewedStore : 0 }

    var body: some View {
        VStack(spacing: 16) {
            if vocab.words.isEmpty {
                Spacer()
                Text("Lưu vài từ trước rồi mình cùng ôn nha 🐰").foregroundStyle(t.subtext)
                Spacer()
            } else if current == nil {
                doneView
            } else if let w = current {
                Text(extra ? "Ôn thêm cho vui 🌷   ·   Hôm nay đã ôn: \(reviewed)"
                           : "Hôm nay đã ôn: \(reviewed) 💗   ·   Còn lại: \(vocab.dueCount)")
                    .font(currentUI.font(12, .bold)).foregroundStyle(t.subtext)
                ZStack {
                    if t.isPixel {
                        PixelBox(fill: t.card, border: t.outline, px: 3, bevel: true, shadow: true)
                    } else {
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .fill(t.card)
                            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(t.border, lineWidth: 2))
                            .shadow(color: t.accent.opacity(0.18), radius: 14, y: 6)
                    }
                    VStack(spacing: 10) {
                        if flipped {
                            // Back: the article in its colour (that's the part to remember), then the meaning.
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                if let a = w.article { Text(a).font(currentUI.font(20, .bold)).foregroundStyle(t.articleColor(a)) }
                                Text(w.word).font(currentUI.font(20, .bold))
                            }
                            Text(w.translation).font(currentUI.font(24, .bold)).multilineTextAlignment(.center)
                            if let ipa = w.ipa { Text("[\(ipa)]").font(.system(size: 13)).foregroundStyle(t.subtext) }
                            if let sentence = w.sentence {
                                // Where the word was met — the strongest memory cue.
                                Text("„" + sentence + "“").italic(!t.isPixel).font(currentUI.font(12)).foregroundStyle(t.subtext)
                                    .multilineTextAlignment(.center).lineLimit(3)
                            } else if let ex = w.example {
                                Text(ex).italic(!t.isPixel).font(currentUI.font(13, .semibold)).multilineTextAlignment(.center)
                                if let tr = w.exampleTranslation {
                                    Text(tr).font(currentUI.font(12)).foregroundStyle(t.subtext).multilineTextAlignment(.center)
                                }
                            }
                        } else {
                            // Front: no article, no hint — guess first.
                            Text(w.word).font(currentUI.font(34, .heavy))
                            Text(w.article == nil || w.pluralOnly == true ? "Nghĩa là gì nhỉ?" : "der, die hay das? Nghĩa là gì?")
                                .font(currentUI.font(12)).foregroundStyle(t.subtext)
                        }
                    }
                    .padding(24)
                    .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0))
                }
                .frame(width: 380, height: 240)
                .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0))
                .onTapGesture { flip(w) }
                HStack(spacing: 12) {
                    Button(flipped ? "🔊 Từ" : "🔊 Nghe") { Speaker.shared.speak(w.display) }
                        .help("Nghe từ")
                    if flipped {
                        if let s = w.sentence ?? w.example {
                            Button("🔊 Câu") { Speaker.shared.speak(s) }.help("Nghe câu ví dụ")
                        }
                        Button("✗ Chưa nhớ") { rate(w, false) }
                        Button("✓ Nhớ rồi") { rate(w, true) }.pixelButtons(t, prominent: true)
                    } else {
                        Button("Lật thẻ") { flip(w) }.pixelButtons(t, prominent: true)
                    }
                }
                Text(flipped ? "„Nhớ rồi“ → gặp lại sau 1, 2, 4, 8… ngày. „Chưa nhớ“ → ôn lại hôm nay."
                             : "Bấm vào thẻ để lật")
                    .font(currentUI.font(11)).foregroundStyle(t.subtext)
                if let src = w.source {
                    HStack(spacing: 8) {
                        Text("Từ kho \(src)").font(currentUI.font(11)).foregroundStyle(t.subtext)
                        Button("Biết rồi, bỏ từ này") { PackStore.shared.markKnown(w); next() }
                            .buttonStyle(.plain).font(currentUI.font(11, .bold)).foregroundStyle(t.accent)
                    }
                }
                Spacer()
            }
        }
        .padding(.top, 10)
        .onAppear { if current == nil { next() } }
    }

    /// The session has an end: all due cards done → celebrate and say when the next ones come.
    private var doneView: some View {
        VStack(spacing: 12) {
            Spacer()
            if t.isPixel {
                HStack(spacing: 6) { t.sprite(.heart, scale: 3); t.sprite(.sparkle, scale: 3); t.sprite(.heart, scale: 3) }
            } else {
                Text("🎉").font(.system(size: 54))
            }
            Text("Xong rồi!").font(currentUI.font(26, .heavy)).foregroundStyle(t.accent)
            Text(reviewed > 0 ? "Hôm nay bạn đã ôn \(reviewed) từ. Giỏi quá 💗" : "Không có từ nào cần ôn lúc này.")
                .font(currentUI.font(14, .semibold)).foregroundStyle(t.text)
            if let nextDue = vocab.words.compactMap(\.due).filter({ $0 > Date() }).min() {
                Text("Lượt ôn tiếp theo: " + nextDue.formatted(Date.RelativeFormatStyle(presentation: .named, locale: Locale(identifier: "vi"))))
                    .font(currentUI.font(12)).foregroundStyle(t.subtext)
            }
            Button("Ôn thêm cho vui 🌷") { extra = true; next() }
                .padding(.top, 6)
            Spacer()
        }
    }

    private func flip(_ w: SavedWord) {
        withAnimation(.spring(duration: 0.45)) { flipped.toggle() }
        if flipped { Speaker.shared.speak(w.display) }
    }

    private func rate(_ w: SavedWord, _ remembered: Bool) {
        vocab.rate(w, remembered: remembered)
        if reviewDay != today { reviewDay = today; reviewedStore = 0 }
        reviewedStore += 1
        next()
    }

    /// Due cards first (spaced repetition). When none are left the session ends, unless "extra" practice.
    private func next() {
        flipped = false
        let due = vocab.words.filter(\.isDue)
        if !due.isEmpty {
            // Avoid showing the same card twice in a row, unless it's the only one left (just forgotten).
            current = due.filter { $0.id != current?.id }.randomElement() ?? due.first
        } else if extra {
            current = vocab.words.filter { $0.id != current?.id }.randomElement() ?? vocab.words.first
        } else {
            current = nil
        }
    }
}

/// Theme-aware fonts for views that already observe AppSettings.
var currentUI: UIStyle { UIStyle(pixel: AppSettings.shared.palette.isPixel) }
