import SwiftUI

struct ReviewScreen: View {
    @ObservedObject private var vocab = VocabStore.shared
    @Environment(\.palette) private var p
    @State private var currentID: UUID?
    @State private var flipped = false
    @State private var extra = false
    @AppStorage("reviewDay") private var reviewDay = ""
    @AppStorage("reviewedToday") private var reviewedStore = 0
    private var reviewed: Int { reviewDay == VocabStore.dayKey ? reviewedStore : 0 }
    /// Looked up fresh each time: the word may have been deleted in another tab.
    private var current: SavedWord? { vocab.words.first { $0.id == currentID } }

    var body: some View {
        VStack(spacing: 18) {
            if let w = current {
                Text(extra ? "Ôn thêm cho vui 🌷" : "Đã ôn \(reviewed) 💗  Còn lại \(vocab.dueCount)")
                    .font(p.font(14, .bold)).foregroundStyle(p.sub)
                Button { flip(w) } label: { face(w) }.buttonStyle(.plain)
                    .accessibilityHint(flipped ? "Chạm để úp thẻ" : "Chạm để lật thẻ")
                controls(w)
            } else {
                done
            }
        }
        .padding(20)
        .screen(p)
        .onAppear { if current == nil { next() } }
        .onChange(of: vocab.words.map(\.id)) { if current == nil { next() } }
    }

    private func face(_ w: SavedWord) -> some View {
        VStack(spacing: 12) {
            if flipped {
                WordTitle(article: w.article, word: w.word, size: 26)
                if let pl = w.plural, w.pluralOnly != true { Text("Số nhiều: \(pl)").font(p.font(13, .semibold)).foregroundStyle(p.sub) }
                Text(w.translation).font(p.font(30, .heavy))
                if let s = w.sentence ?? w.example {
                    Text(s).font(p.font(17, .semibold)).padding(.top, 8)
                    if w.sentence == nil, let tr = w.exampleTranslation { Text(tr).font(p.font(15, .regular)).foregroundStyle(p.sub) }
                }
            } else {
                Text(w.word).font(p.font(40, .heavy)).minimumScaleFactor(0.4).lineLimit(1)
                Text(w.article == nil || w.pluralOnly == true ? "Nghĩa là gì nhỉ?" : "der, die hay das? Nghĩa là gì?")
                    .font(p.font(15, .semibold)).foregroundStyle(p.sub)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .card(p, padding: 20)
        .contentShape(Rectangle())
    }

    @ViewBuilder private func controls(_ w: SavedWord) -> some View {
        HStack(spacing: 12) {
            Button { Speaker.shared.speak(w.display) } label: { Label(flipped ? "Từ" : "Nghe", systemImage: "speaker.wave.2.fill") }
            if flipped, let s = w.sentence ?? w.example {
                Button { Speaker.shared.speak(s) } label: { Label("Câu", systemImage: "text.bubble.fill") }
            }
        }
        .buttonStyle(BigButton(p: p))
        if flipped {
            HStack(spacing: 12) {
                Button("Chưa nhớ") { rate(w, false) }.buttonStyle(BigButton(p: p))
                Button("Nhớ rồi") { rate(w, true) }.buttonStyle(BigButton(p: p, filled: true))
            }
            if w.source != nil {
                Button("Biết rồi, bỏ từ này") { currentID = nil; PackStore.shared.markKnown(w); next() }
                    .font(p.font(14, .bold)).foregroundStyle(p.die).frame(minHeight: 44)
            }
        } else {
            Button("Lật thẻ") { flip(w) }.buttonStyle(BigButton(p: p, filled: true))
        }
    }

    private var done: some View {
        VStack(spacing: 14) {
            Spacer()
            Text(vocab.words.isEmpty ? "🌱" : "🎉").font(.system(size: 64))
            Text(vocab.words.isEmpty ? "Chưa có từ nào" : "Xong rồi!").font(p.font(30, .heavy)).foregroundStyle(p.die)
            Text(vocab.words.isEmpty ? "Mở Kho từ để chọn trình độ và bật từ mới mỗi ngày."
                 : reviewed > 0 ? "Hôm nay bạn đã ôn \(reviewed) lượt. Giỏi quá 💗" : "Không có từ nào cần ôn lúc này.")
                .font(p.font(16, .semibold)).multilineTextAlignment(.center)
            if let d = vocab.words.compactMap(\.due).filter({ $0 > Date() }).min() {
                Text("Lượt ôn tiếp theo: " + d.formatted(Date.RelativeFormatStyle(presentation: .named, locale: Locale(identifier: "vi"))))
                    .font(p.font(14, .regular)).foregroundStyle(p.sub)
            }
            Spacer()
            if !vocab.words.isEmpty { Button("Ôn thêm cho vui 🌷") { extra = true; next() }.buttonStyle(BigButton(p: p)) }
        }
    }

    private func flip(_ w: SavedWord) {
        withAnimation(.spring(duration: 0.3)) { flipped.toggle() }
        if flipped { Speaker.shared.speak(w.display) }
    }

    private func rate(_ w: SavedWord, _ remembered: Bool) {
        vocab.rate(w, remembered: remembered)
        if reviewDay != VocabStore.dayKey { reviewDay = VocabStore.dayKey; reviewedStore = 0 }
        reviewedStore += 1
        next()
    }

    private func next() {
        flipped = false
        let due = vocab.words.filter(\.isDue)
        if !due.isEmpty {
            extra = false
            currentID = (due.filter { $0.id != currentID }.randomElement() ?? due.first)?.id
        } else {
            currentID = extra ? (vocab.words.filter { $0.id != currentID }.randomElement() ?? vocab.words.first)?.id : nil
        }
    }
}
