import AppKit
import SwiftUI

struct LookupView: View {
    @ObservedObject var model: LookupModel
    @ObservedObject var layout: PanelLayout
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var speaker = Speaker.shared
    @ObservedObject private var vocab = VocabStore.shared
    var onClose: () -> Void

    private var t: Theme { settings.palette }

    var body: some View {
        Group {
            if let h = layout.maxHeight {
                ScrollView { content }.frame(height: h).scrollIndicators(.automatic)
            } else {
                content
            }
        }
        .frame(width: 370, alignment: .leading)
        .background(t.background)
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(t.border, lineWidth: 1.5))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .fontDesign(.rounded)
        .foregroundStyle(t.text)
        .environment(\.colorScheme, t.scheme)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if model.isWordLike {
                wordFacts
                contextCard
                alternatives
            }
            translationCard
            if !model.sentenceWords.isEmpty { wordChips }
            if model.isWordLike { dictionarySection }
            footer
        }
        .padding(14)
        .frame(width: 370, alignment: .leading)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            if model.canGoBack {
                CuteIconButton(symbol: "chevron.left", help: "Quay lại câu") { model.goBack() }
            }
            VStack(alignment: .leading, spacing: 2) {
                if model.isWordLike {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if let info = model.info, !info.articles.isEmpty {
                            Text(info.articles.joined(separator: "/"))
                                .font(.system(size: 20, weight: .bold, design: .rounded))
                                .foregroundStyle(t.articleColor(info.articles[0]))
                        }
                        Text(model.info?.lemma ?? model.text)
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                            .textSelection(.enabled)
                            .lineLimit(2)
                    }
                    if let info = model.info, info.isInflected {
                        Text("“\(info.queried)” = " + (info.inflectionNote.map { WordInfo.grammarNote($0, target: settings.target) }
                                                          ?? (settings.target == .vi ? "dạng chia của \(info.lemma)" : "form of \(info.lemma)")))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(t.subtext)
                            .lineLimit(2)
                    }
                } else {
                    Text(model.text)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .textSelection(.enabled)
                        .lineLimit(5)
                }
            }
            Spacer(minLength: 4)
            HStack(spacing: 5) {
                let speakText = model.isWordLike ? speakableWord : model.text
                CuteIconButton(symbol: "speaker.wave.2.fill", help: "Đọc",
                               active: speaker.isSpeaking && speaker.speakingText == speakText,
                               animate: speaker.isSpeaking && speaker.speakingText == speakText) {
                    speaker.toggle(speakText)
                }
                CuteIconButton(symbol: "tortoise.fill", help: "Đọc chậm") {
                    speaker.speak(speakText, slow: true)
                }
                if model.isWordLike {
                    let saved = vocab.contains(model.info?.lemma ?? model.text)
                    CuteIconButton(symbol: saved ? "heart.fill" : "heart", help: saved ? "Bỏ khỏi sổ từ" : "Lưu vào sổ từ",
                                   active: saved) {
                        vocab.toggle(model.savedWord())
                    }
                }
                CuteIconButton(symbol: model.pinned ? "pin.fill" : "pin", help: "Ghim panel", active: model.pinned) {
                    model.pinned.toggle()
                }
                CuteIconButton(symbol: "xmark", help: "Đóng (Esc)", action: onClose)
            }
        }
    }

    /// Say the article with the noun ("das Haus") — that's how you should learn it.
    private var speakableWord: String {
        guard let info = model.info else { return model.text }
        if let a = info.articles.first, !info.isInflected { return "\(a) \(info.lemma)" }
        return info.isInflected ? info.queried : info.lemma
    }

    @ViewBuilder private var wordFacts: some View {
        if let info = model.info {
            let facts: [String] = [
                info.ipa.map { "[\($0)]" },
                info.hyphenation,
                info.plural.map { "Pl. die \($0)" },
                info.verbForms,
                info.adjectiveForms,
            ].compactMap { $0 }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    if let pos = WordInfo.posLabel(info.partOfSpeech, target: settings.target) {
                        Pill(text: pos, color: t.accent, filled: true)
                    }
                    ForEach(info.articles, id: \.self) { a in
                        Pill(text: genderName(a), color: t.articleColor(a))
                    }
                }
                if !facts.isEmpty {
                    Text(facts.joined(separator: "  ·  "))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(t.subtext)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let plural = info.plural {
                    Button { speaker.speak("die \(plural)") } label: {
                        Label(settings.target == .vi ? "nghe số nhiều" : "hear plural", systemImage: "speaker.wave.1")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(t.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Context ("Ich heiße Anna" → heißen, not heiß)

    @ViewBuilder private var contextCard: some View {
        if let sentence = model.context, model.contextLoading || model.contextGloss != nil {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    sectionTitle("🧠 Trong câu này")
                    Spacer()
                    if let g = model.contextGloss {
                        Text(g.byAI ? "✨ AI trên máy" : "📐 đoán theo ngữ pháp")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(t.subtext)
                    }
                }
                Text(highlighted(sentence, word: model.text))
                    .font(.system(size: 12))
                    .italic()
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                if model.contextLoading && model.contextGloss == nil {
                    HStack(spacing: 6) { BouncingHearts(); Text("Đang hiểu ngữ cảnh…").font(.system(size: 11)).foregroundStyle(t.subtext) }
                } else if let g = model.contextGloss {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(model.text).font(.system(size: 13, weight: .bold))
                        if g.lemma.lowercased() != model.text.lowercased() {
                            Image(systemName: "arrow.right").font(.system(size: 9, weight: .bold)).foregroundStyle(t.accent)
                            Text(g.lemma).font(.system(size: 13, weight: .bold)).foregroundStyle(t.accent)
                        }
                        if let m = g.meaning {
                            Text("· " + m).font(.system(size: 13, weight: .semibold))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(t.accentSoft.opacity(0.55)))
        }
    }

    /// Sentence with the looked-up word in bold pink.
    private func highlighted(_ sentence: String, word: String) -> AttributedString {
        var a = AttributedString("„" + sentence + "“")
        if let r = a.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) {
            a[r].font = .system(size: 12, weight: .heavy).italic()
            a[r].foregroundColor = t.accent
        }
        return a
    }

    /// Other readings of the same form, e.g. heiße = heißen (verb) | heiß (adjective).
    @ViewBuilder private var alternatives: some View {
        if model.entries.count > 1 {
            VStack(alignment: .leading, spacing: 5) {
                sectionTitle("🔀 „\(model.text)“ có \(model.entries.count) nghĩa gốc — bấm để xem")
                FlowLayout(spacing: 5) {
                    ForEach(Array(model.entries.enumerated()), id: \.offset) { i, e in
                        let on = i == model.selected
                        Button { model.selectEntry(i) } label: {
                            HStack(spacing: 4) {
                                if let a = e.articles.first { Text(a).foregroundStyle(on ? Color.white : t.articleColor(a)) }
                                Text(e.lemma).fontWeight(.heavy)
                                // Same lemma twice (Bank) → tell them apart by plural.
                                if model.entries.filter({ $0.lemma == e.lemma }).count > 1, let pl = e.plural {
                                    Text("(Pl. \(pl))").fontWeight(.medium)
                                }
                                if let pos = WordInfo.posLabel(e.partOfSpeech, target: settings.target) {
                                    Text("· " + pos).fontWeight(.medium)
                                }
                            }
                            .font(.system(size: 11))
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .foregroundStyle(on ? Color.white : t.text)
                            .background(Capsule().fill(on ? t.accent : t.card))
                            .overlay(Capsule().strokeBorder(on ? t.accent : t.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func genderName(_ article: String) -> String {
        let vi = ["der": "giống đực ♂", "die": "giống cái ♀", "das": "giống trung ⚪︎"]
        let en = ["der": "masculine", "die": "feminine", "das": "neuter"]
        return (settings.target == .vi ? vi[article] : en[article]) ?? article
    }

    // MARK: Translation

    private var translationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "translate")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(t.accent)
                ForEach(TargetLang.allCases) { lang in
                    langPill(lang)
                }
                Spacer(minLength: 0)
                if let src = model.translation?.source {
                    Text(src).font(.system(size: 9, weight: .bold)).foregroundStyle(t.subtext.opacity(0.8))
                }
            }
            if let info = model.info, info.lemma.lowercased() != model.text.lowercased(), model.translation != nil {
                Text("Nghĩa từ điển của „\(info.lemma)“")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(t.subtext)
            }
            HStack(alignment: .top, spacing: 6) {
                if model.translating {
                    HStack(spacing: 6) { BouncingHearts(); Text("Đang dịch…").font(.system(size: 12)).foregroundStyle(t.subtext) }
                } else if let tr = model.translation {
                    Text(tr.text)
                        .font(.system(size: 16, weight: .semibold))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    // Hear the translation too (vi-VN / en-US voice).
                    let lang = settings.target == .vi ? "vi-VN" : "en-US"
                    Button { speaker.toggle(tr.text, lang: lang) } label: {
                        Image(systemName: speaker.speakingText == tr.text ? "speaker.wave.2.fill" : "speaker.wave.1")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(t.subtext)
                    }
                    .buttonStyle(.plain)
                    .help("Nghe bản dịch")
                } else {
                    Text("Chưa dịch được 🥺 — kiểm tra mạng hoặc mở Cài đặt để tải gói ngôn ngữ Apple (offline).")
                        .font(.system(size: 12))
                        .foregroundStyle(t.subtext)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(t.card))
    }

    private func langPill(_ lang: TargetLang) -> some View {
        let selected = settings.target == lang
        return Button { model.switchTarget(lang) } label: {
            Text(lang == .vi ? "🇻🇳 Tiếng Việt" : "🇬🇧 English")
                .font(.system(size: 11, weight: .bold))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .foregroundStyle(selected ? Color.white : t.accent)
                .background(Capsule().fill(selected ? t.accent : t.accentSoft))
        }
        .buttonStyle(.plain)
        .help(lang == .vi ? "Dịch sang tiếng Việt" : "Translate to English")
    }

    // MARK: Dictionary

    @ViewBuilder private var dictionarySection: some View {
        if model.loadingDict {
            HStack(spacing: 6) { BouncingHearts(); Text("Đang tra từ điển…").font(.system(size: 12)).foregroundStyle(t.subtext) }
        } else if let info = model.info {
            if !info.meanings.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        sectionTitle(settings.target == .vi ? "📖 Nghĩa" : "📖 Meanings")
                        if model.glossing { BouncingHearts() }
                    }
                    ForEach(Array(info.meanings.prefix(4).enumerated()), id: \.offset) { i, raw in
                        let (labels, m) = WordInfo.splitLabels(raw)
                        let gloss = i < model.meaningGlosses.count ? model.meaningGlosses[i] : ""
                        HStack(alignment: .top, spacing: 6) {
                            Text("\(i + 1)")
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundStyle(.white)
                                .frame(width: 17, height: 17)
                                .background(Circle().fill(t.accent.opacity(0.85)))
                            VStack(alignment: .leading, spacing: 2) {
                                if !labels.isEmpty {
                                    HStack(spacing: 3) {
                                        ForEach(labels, id: \.self) { l in
                                            Text(WordInfo.labelName(l, target: settings.target))
                                                .font(.system(size: 9, weight: .bold))
                                                .padding(.horizontal, 5).padding(.vertical, 1)
                                                .foregroundStyle(t.accent)
                                                .background(Capsule().fill(t.accentSoft))
                                        }
                                    }
                                }
                                // Reader's language first; the German original underneath for learning.
                                if !gloss.isEmpty {
                                    Text(gloss)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .textSelection(.enabled)
                                        .lineLimit(3)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Text(m)
                                    .font(.system(size: gloss.isEmpty ? 12 : 10.5))
                                    .foregroundStyle(gloss.isEmpty ? t.text : t.subtext)
                                    .textSelection(.enabled)
                                    .lineLimit(gloss.isEmpty ? 3 : 2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            if !info.examples.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    sectionTitle(settings.target == .vi ? "✏️ Ví dụ" : "✏️ Examples")
                    ForEach(Array(info.examples.prefix(2).enumerated()), id: \.offset) { i, ex in
                        let exGloss = i < model.exampleGlossList.count ? model.exampleGlossList[i] : ""
                        Button { speaker.toggle(ex) } label: {
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: speaker.speakingText == ex ? "speaker.wave.2.fill" : "play.circle.fill")
                                    .foregroundStyle(t.accent)
                                    .font(.system(size: 12))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(ex).font(.system(size: 12)).italic()
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if !exGloss.isEmpty {
                                        Text(exGloss)
                                            .font(.system(size: 11))
                                            .foregroundStyle(t.subtext)
                                            .multilineTextAlignment(.leading)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            let others = settings.target == .vi ? info.english : info.vietnamese
            if !others.isEmpty {
                Text((settings.target == .vi ? "🇬🇧 " : "🇻🇳 ") + others.joined(separator: ", "))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(t.subtext)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text(model.networkFailed ? "📡 Không có mạng — không tra được từ điển (bản dịch vẫn dùng được nếu đã tải gói Apple)."
                                     : "Không thấy trong Wiktionary 🌷")
                .font(.system(size: 11)).foregroundStyle(t.subtext)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func sectionTitle(_ s: String) -> some View {
        Text(s).font(.system(size: 11, weight: .heavy)).foregroundStyle(t.accent)
    }

    // MARK: Footer

    private var wordChips: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("👆 Bấm một từ để tra")
            FlowLayout(spacing: 5) {
                ForEach(Array(model.sentenceWords.enumerated()), id: \.offset) { _, w in
                    Button {
                        speaker.speak(w)
                        model.drillDown(w)
                    } label: {
                        Text(w)
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .foregroundStyle(t.text)
                            .background(Capsule().fill(t.card))
                            .overlay(Capsule().strokeBorder(t.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if model.isWordLike {
                linkButton("Wiktionary", url: model.info?.wiktionaryURL ?? URL(string: "https://de.wiktionary.org/wiki/" + enc(model.text)))
                linkButton("DWDS", url: URL(string: "https://www.dwds.de/wb/" + enc(model.info?.lemma ?? model.text)))
            }
            linkButton("GG Dịch", url: URL(string: "https://translate.google.com/?sl=de&tl=\(settings.target.rawValue)&op=translate&text=" + enc(model.text)))
            Spacer()
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(model.text, forType: .string)
            } label: {
                Image(systemName: "doc.on.doc").font(.system(size: 11))
            }
            .buttonStyle(.plain)
            .foregroundStyle(t.subtext)
            .help("Copy")
        }
        .font(.system(size: 11, weight: .semibold))
    }

    private func linkButton(_ title: String, url: URL?) -> some View {
        Button {
            if let url { NSWorkspace.shared.open(url) }
        } label: {
            HStack(spacing: 2) { Text(title); Image(systemName: "arrow.up.right").font(.system(size: 8, weight: .bold)) }
        }
        .buttonStyle(.plain)
        .foregroundStyle(t.subtext)
    }

    private func enc(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "&?=#/"))) ?? s
    }
}

/// Wrapping row layout for the word chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 5

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 340
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > maxW, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
        return CGSize(width: maxW, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}
