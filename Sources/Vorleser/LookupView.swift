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
    private var ui: UIStyle { UIStyle(pixel: t.isPixel) }

    var body: some View {
        Group {
            if t.isPixel {
                PixelWindow(t: t, title: windowTitle,
                            minimized: model.compact, onMinimize: { model.compact.toggle() },
                            pinned: model.pinned, onPin: { model.pinned.toggle() },
                            onClose: onClose) {
                    scrollable(chromeHeight: 52)
                }
            } else {
                scrollable(chromeHeight: 0)
                    .background(t.background)
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(t.border, lineWidth: 1.5))
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        }
        .fontDesign(t.isPixel ? nil : .rounded) // fontDesign would turn the pixel fonts back into system fonts
        .foregroundStyle(t.text)
        .environment(\.colorScheme, t.scheme)
    }

    /// "heißen.exe" in the title bar, because why not.
    private var windowTitle: String {
        let base = model.isWordLike ? (model.info?.lemma ?? model.text) : "vorleser"
        let clean = base.lowercased().replacingOccurrences(of: " ", with: "_")
        return String(clean.prefix(18)) + ".exe"
    }

    @ViewBuilder private func scrollable(chromeHeight: CGFloat) -> some View {
        if let h = layout.maxHeight {
            ScrollView { content }.frame(width: 370, height: max(120, h - chromeHeight)).scrollIndicators(.automatic)
        } else {
            content.frame(width: 370, alignment: .leading)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if model.isWordLike {
                wordFacts
                if !model.compact {
                    contextCard
                    alternatives
                }
            }
            translationCard
            if !model.compact {
                if !model.sentenceWords.isEmpty { wordChips }
                if model.isWordLike { dictionarySection }
            }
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
                                .font(ui.font(20, .bold))
                                .foregroundStyle(t.articleColor(info.articles[0]))
                        }
                        let title = displayLemma
                        Text(title)
                            .font(ui.font(24, .heavy))
                            .textSelection(.enabled)
                            // One long compound (Krankenversicherungskarte): shrink to fit instead of cutting mid-word.
                            .lineLimit(title.contains(" ") ? 2 : 1)
                            .minimumScaleFactor(0.3)
                    }
                } else {
                    Text(model.text)
                        .font(ui.font(15, .semibold))
                        .textSelection(.enabled)
                        .lineLimit(8)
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
                if model.isWordLike, model.info != nil || model.translation != nil {
                    let saved = vocab.contains(model.info?.lemma ?? model.text)
                    CuteIconButton(symbol: saved ? "heart.fill" : "heart", help: saved ? "Bỏ khỏi sổ từ" : "Lưu vào sổ từ",
                                   active: saved) {
                        vocab.toggle(model.savedWord())
                    }
                }
                if !t.isPixel {
                    CuteIconButton(symbol: model.pinned ? "pin.fill" : "pin", help: "Ghim panel", active: model.pinned) {
                        model.pinned.toggle()
                    }
                    CuteIconButton(symbol: "xmark", help: "Đóng (Esc)", action: onClose)
                }
            }
        }
    }

    /// "sich freuen" keeps its "sich": reflexive verbs are learnt with it.
    private var displayLemma: String {
        let lemma = model.info?.lemma ?? model.text
        if model.text.lowercased().hasPrefix("sich "), !lemma.lowercased().hasPrefix("sich ") { return "sich " + lemma }
        return lemma
    }

    /// "“heiße” = 1st person singular present" — up to two readings ("ngôi 1 / ngôi 3 …").
    @ViewBuilder private var inflectionLine: some View {
        if let info = model.info, info.isInflected {
            let raw = Array(info.inflectionNotes.prefix(2))
            let notes = raw.map { WordInfo.grammarNote($0, target: settings.target) }
            let body: String = {
                if raw.first == "Komparativ" { return L("so sánh hơn của \(info.lemma)", "comparative of \(info.lemma)") }
                if raw.first == "Superlativ" { return L("so sánh nhất của \(info.lemma)", "superlative of \(info.lemma)") }
                return notes.isEmpty ? L("dạng chia của \(info.lemma)", "form of \(info.lemma)") : notes.joined(separator: " / ")
            }()
            Text("“\(info.queried)” = \(body)")
                .font(ui.font(11, .medium))
                .foregroundStyle(t.subtext)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// UI text follows the translation language, so the English mode is English throughout.
    private func L(_ vi: String, _ en: String) -> String { settings.target == .vi ? vi : en }

    /// Say the article with the noun ("das Haus") — that's how you should learn it.
    private var speakableWord: String {
        guard let info = model.info else { return model.text }
        if let a = info.articles.first, !info.isInflected { return "\(a) \(info.lemma)" }
        return info.isInflected ? info.queried : info.lemma
    }

    @ViewBuilder private var wordFacts: some View {
        if let info = model.info {
            let facts: [String] = [
                info.hyphenation,
                info.plural.map { "Pl. die \($0)" },
                info.verbForms,
                info.adjectiveForms,
            ].compactMap { $0 }
            VStack(alignment: .leading, spacing: 6) {
                inflectionLine
                HStack(spacing: 6) {
                    if let pos = WordInfo.posLabel(info.partOfSpeech, target: settings.target) {
                        Pill(text: pos, color: t.accent, filled: true)
                    }
                    ForEach(info.articles, id: \.self) { a in
                        Pill(text: genderName(a), color: t.articleColor(a))
                    }
                }
                if !facts.isEmpty || info.ipa != nil {
                    FlowLayout(spacing: 4) {
                        if let ipa = info.ipa {
                            // Pixel fonts lack IPA glyphs (ɪ̯, n̩) — always use the system font for pronunciation.
                            Text("[\(ipa)]").font(.system(size: 12.5, weight: .medium)).foregroundStyle(t.subtext)
                                .textSelection(.enabled)
                            if !facts.isEmpty { Text("·").font(ui.font(12)).foregroundStyle(t.subtext.opacity(0.6)) }
                        }
                        ForEach(Array(facts.enumerated()), id: \.offset) { i, f in
                            Text(i < facts.count - 1 ? f + "  ·" : f)
                                .font(ui.font(12, .medium))
                                .foregroundStyle(t.subtext)
                                .textSelection(.enabled)
                        }
                    }
                }
                if let plural = info.plural {
                    Button { speaker.speak("die \(plural)") } label: {
                        Label(L("nghe số nhiều", "hear plural"), systemImage: "speaker.wave.1")
                            .font(ui.font(10, .semibold))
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
                    sectionTitle(L("🧠 Trong câu này", "🧠 In this sentence"))
                    Spacer()
                    if let g = model.contextGloss {
                        Text(sourceBadge(g))
                            .font(ui.font(9, .bold))
                            .foregroundStyle(t.subtext)
                    }
                }
                Text(highlighted(sentence, word: model.text))
                    .font(ui.font(12))
                    .italic(!t.isPixel)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                // The whole sentence translated — what Google Translate shows; always the most reliable line.
                if let st = model.sentenceTranslation {
                    Text("→ " + st)
                        .font(ui.font(12))
                        .foregroundStyle(t.subtext)
                        .lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let (idiom, meaning) = model.idiom {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L("📜 Thành ngữ: ", "📜 Idiom: ") + idiom.title)
                            .font(ui.font(12, .bold))
                            .foregroundStyle(t.accent)
                        if let m = meaning ?? idiom.note {
                            Text("= " + m).font(ui.font(12, .semibold)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                if model.contextLoading && model.contextGloss == nil {
                    HStack(spacing: 6) { BouncingHearts(); Text(L("Đang hiểu ngữ cảnh…", "Reading the sentence…")).font(ui.font(11)).foregroundStyle(t.subtext) }
                } else if let g = model.contextGloss, g.lemma.lowercased() != model.text.lowercased() {
                    // The meaning itself is the big answer in the translation box below.
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(model.text).font(ui.font(13, .bold))
                        Image(systemName: "arrow.right").font(ui.font(9, .bold)).foregroundStyle(t.accent)
                        Text(g.lemma).font(ui.font(13, .bold)).foregroundStyle(t.accent)
                    }
                }
            }
            .padding(10)
            .themedCard(t, fill: t.isPixel ? t.card : t.accentSoft.opacity(0.55), tail: .right)
        }
    }

    private func sourceBadge(_ g: ContextGloss) -> String {
        switch g.source {
        case .ai: return L("✨ AI trên máy", "✨ on-device AI")
        case .sentence: return L("🌐 theo bản dịch câu", "🌐 from the translated sentence")
        case .grammar: return L("📐 theo ngữ pháp", "📐 by grammar")
        }
    }

    /// Sentence with the looked-up word in bold pink.
    private func highlighted(_ sentence: String, word: String) -> AttributedString {
        var a = AttributedString("„" + sentence + "“")
        if let r = a.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) {
            if t.isPixel {
                a[r].backgroundColor = t.accentSoft
            } else {
                a[r].font = .system(size: 12, weight: .heavy).italic(!t.isPixel)
            }
            a[r].foregroundColor = t.accent
        }
        return a
    }

    /// Other readings of the same form, e.g. heiße = heißen (verb) | heiß (adjective).
    @ViewBuilder private var alternatives: some View {
        if model.entries.count > 1 {
            VStack(alignment: .leading, spacing: 5) {
                sectionTitle(L("🔀 „\(model.text)“ có \(model.entries.count) nghĩa gốc — bấm để xem", "🔀 „\(model.text)“ has \(model.entries.count) base forms — tap one"))
                FlowLayout(spacing: 5) {
                    ForEach(Array(model.entries.enumerated()), id: \.offset) { i, e in
                        let on = i == model.selected
                        Button { model.selectEntry(i) } label: {
                            HStack(spacing: 4) {
                                if let a = e.articles.first { Text(a).foregroundStyle(on ? Color.white : t.articleColor(a)) }
                                Text(e.lemma).fontWeight(.heavy)
                                // Same lemma twice (Bank) → tell them apart by plural.
                                let twins = model.entries.filter { $0.lemma == e.lemma }
                                if twins.count > 1 {
                                    let plurals = Set(twins.map { $0.plural ?? "" })
                                    if plurals.count == twins.count, let pl = e.plural {
                                        Text("(Pl. \(pl))").fontWeight(.medium)
                                    } else if let tr = model.candidateTranslations[settings.target], i < tr.count, !tr[i].isEmpty {
                                        Text("(" + tr[i] + ")").fontWeight(.medium)
                                    } else if let m = e.meanings.first {
                                        // Same plural too (die Leiter = ladder / ladder in a stocking): first words of the meaning.
                                        Text("(" + WordInfo.splitLabels(m).text.split(separator: " ").prefix(3).joined(separator: " ") + "…)")
                                            .fontWeight(.medium)
                                    }
                                }
                                if let pos = WordInfo.posLabel(e.partOfSpeech, target: settings.target) {
                                    Text("· " + pos).fontWeight(.medium)
                                }
                            }
                            .font(ui.font(11))
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .foregroundStyle(on ? Color.white : t.text)
                            .themedChip(t, fill: on ? t.accent : t.card, stroke: t.isPixel ? t.outline : (on ? t.accent : t.border))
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

    /// The word's meaning in the selected sentence — the main answer whenever we have one.
    private var inSentence: String? { model.isWordLike ? model.contextMeaning : nil }

    private var translationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                if !t.isPixel {
                    Image(systemName: "translate")
                        .font(ui.font(11, .bold))
                        .foregroundStyle(t.accent)
                }
                ForEach(TargetLang.allCases) { lang in
                    langPill(lang)
                }
                Spacer(minLength: 0)
                if let src = model.translation?.source {
                    Text(src).font(ui.font(9, .bold)).foregroundStyle(t.subtext.opacity(0.8))
                }
            }
            if model.applePackMissing, model.translation?.source != "Apple" {
                Button {
                    SettingsRouter.shared.requestDownload = true
                    NotificationCenter.default.post(name: .vorleserOpenSettings, object: nil)
                } label: {
                    Text(L("⬇︎ Tải gói dịch offline (nhanh, không cần mạng)", "⬇︎ Get the offline pack (faster, works offline)"))
                        .font(ui.font(10, .semibold))
                        .foregroundStyle(t.accent)
                }
                .buttonStyle(.plain)
            }
            if inSentence != nil {
                Text(L("Nghĩa trong câu này", "Meaning in this sentence"))
                    .font(ui.font(10, .semibold))
                    .foregroundStyle(t.subtext)
            } else if model.context != nil, model.isWordLike, model.translation != nil {
                Text(L("Nghĩa chung của từ", "General meaning"))
                    .font(ui.font(10, .semibold))
                    .foregroundStyle(t.subtext)
            } else if let info = model.info, info.lemma.lowercased() != model.text.lowercased(), model.translation != nil {
                Text(L("Nghĩa từ điển của „\(info.lemma)“", "Dictionary meaning of „\(info.lemma)“"))
                    .font(ui.font(10, .semibold))
                    .foregroundStyle(t.subtext)
            }
            HStack(alignment: .top, spacing: 6) {
                if model.translating {
                    HStack(spacing: 6) { BouncingHearts(); Text(L("Đang dịch…", "Translating…")).font(ui.font(12)).foregroundStyle(t.subtext) }
                } else if let main = inSentence ?? model.translation?.text {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(main)
                            .font(ui.font(16, .semibold))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                        // One clear answer on top; the word's general meaning stays as a small footnote.
                        if inSentence != nil, let general = model.translation?.text,
                           general.lowercased() != main.lowercased() {
                            Text(L("Nghĩa chung: ", "In general: ") + general)
                                .font(ui.font(11))
                                .foregroundStyle(t.subtext)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                    // Hear the translation too (vi-VN / en-US voice).
                    let lang = settings.target == .vi ? "vi-VN" : "en-US"
                    Button { speaker.toggle(main, lang: lang) } label: {
                        smallIcon(speaker.speakingText == main ? "speaker.wave.2.fill" : "speaker.wave.1", color: t.subtext)
                    }
                    .buttonStyle(.plain)
                    .help("Nghe bản dịch")
                } else {
                    Text(L("Chưa dịch được 🥺 — kiểm tra mạng, hoặc tải gói dịch offline bên dưới.",
                           "Couldn't translate 🥺 — check the network, or get the offline pack below."))
                        .font(ui.font(12))
                        .foregroundStyle(t.subtext)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(10)
        .themedCard(t, fill: t.isPixel ? t.accentSoft : t.card, tail: .left)
        .modifier(MascotBeside(t: t))
    }

    private func langPill(_ lang: TargetLang) -> some View {
        let selected = settings.target == lang
        return Button { model.switchTarget(lang) } label: {
            Text(lang == .vi ? "🇻🇳 Tiếng Việt" : "🇬🇧 English")
                .font(ui.font(11, .bold))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .foregroundStyle(selected ? Color.white : t.accent)
                .themedChip(t, fill: selected ? t.accent : (t.isPixel ? t.card : t.accentSoft), stroke: t.isPixel ? t.outline : nil)
        }
        .buttonStyle(.plain)
        .help(lang == .vi ? "Dịch sang tiếng Việt" : "Translate to English")
    }

    // MARK: Dictionary

    @ViewBuilder private var dictionarySection: some View {
        if model.loadingDict {
            HStack(spacing: 6) { BouncingHearts(); Text(L("Đang tra từ điển…", "Looking it up…")).font(ui.font(12)).foregroundStyle(t.subtext) }
        } else if let info = model.info {
            if !info.compoundParts.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    sectionTitle(L("🧩 Từ ghép — bấm từng phần để tra", "🧩 Compound — tap a part"))
                    HStack(spacing: 4) {
                        ForEach(Array(info.compoundParts.enumerated()), id: \.offset) { i, part in
                            if i > 0 { Text("+").font(ui.font(13, .bold)).foregroundStyle(t.subtext) }
                            Button { speaker.speak(part); model.drillDown(part) } label: {
                                Text(part).font(ui.font(12, .semibold)).padding(.horizontal, 8).padding(.vertical, 4)
                                    .foregroundStyle(t.text)
                                    .themedChip(t, fill: t.card, stroke: t.isPixel ? t.outline : t.border)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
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
                                .font(t.isPixel ? .custom("Tiny5", size: 11) : ui.font(10, .heavy))
                                .foregroundStyle(.white)
                                .frame(width: 17, height: 17)
                                .background {
                                    if t.isPixel { PixelBox(fill: t.accent, border: t.outline, px: 1.5, shadow: false) }
                                    else { Circle().fill(t.accent.opacity(0.85)) }
                                }
                            VStack(alignment: .leading, spacing: 2) {
                                if !labels.isEmpty {
                                    FlowLayout(spacing: 3) {
                                        ForEach(labels.filter(WordInfo.showLabel), id: \.self) { l in
                                            Text(model.labelText(l))
                                                .font(ui.font(9, .bold))
                                                .fixedSize()
                                                .padding(.horizontal, 5).padding(.top, t.isPixel ? 3 : 1).padding(.bottom, 1)
                                                .foregroundStyle(t.accent)
                                                .themedChip(t, fill: t.accentSoft, stroke: t.isPixel ? t.accent : nil)
                                        }
                                    }
                                }
                                // Reader's language first; the German original underneath for learning.
                                if !gloss.isEmpty {
                                    Text(gloss)
                                        .font(ui.font(12.5, .semibold))
                                        .textSelection(.enabled)
                                        .lineLimit(3)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Text(m)
                                    .font(ui.font(gloss.isEmpty ? 12 : 10.5))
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
                                smallIcon(speaker.speakingText == ex ? "speaker.wave.2.fill" : "play.circle.fill", color: t.accent)
                                    .padding(.top, t.isPixel ? 4 : 0)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(ex).font(ui.font(12)).italic(!t.isPixel)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if !exGloss.isEmpty {
                                        Text(exGloss)
                                            .font(ui.font(11))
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
                    .font(ui.font(11, .medium))
                    .foregroundStyle(t.subtext)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            if !model.suggestions.isEmpty {
                HStack(spacing: 6) {
                    Text(L("Ý bạn là:", "Did you mean:")).font(ui.font(11, .semibold)).foregroundStyle(t.subtext)
                    ForEach(model.suggestions, id: \.self) { g in
                        Button {
                            speaker.speak(g)
                            model.drillDown(g)
                        } label: {
                            Text(g).font(ui.font(12, .semibold)).padding(.horizontal, 8).padding(.vertical, 3)
                                .foregroundStyle(t.text)
                                .themedChip(t, fill: t.card, stroke: t.isPixel ? t.outline : t.border)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Text(model.networkFailed ? L("📡 Không có mạng — không tra được từ điển (bản dịch vẫn dùng được nếu đã tải gói Apple).",
                                         "📡 Offline — no dictionary (translation still works with the Apple pack).")
                                     : L("Không thấy trong Wiktionary 🌷", "Not in Wiktionary 🌷"))
                .font(ui.font(11)).foregroundStyle(t.subtext)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Section heading. In Pixel the leading emoji becomes a pixel sprite.
    @ViewBuilder private func sectionTitle(_ s: String) -> some View {
        if t.isPixel {
            let parts = s.split(separator: " ", maxSplits: 1)
            let hasEmoji = parts.first.map { $0.unicodeScalars.first?.properties.isEmojiPresentation == true || $0.unicodeScalars.first?.properties.isEmoji == true && !$0.first!.isLetter } ?? false
            let text = hasEmoji && parts.count == 2 ? String(parts[1]) : s
            HStack(spacing: 5) {
                t.sprite(sectionSprite(text), scale: 1.5)
                Text(text).font(ui.label(11)).foregroundStyle(t.outline)
            }
        } else {
            Text(s).font(ui.label(11)).foregroundStyle(t.accent)
        }
    }

    private func sectionSprite(_ title: String) -> Sprite {
        let options: [Sprite] = [.heart, .flower, .strawberry, .sparkle]
        let stable = title.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return options[stable % options.count]
    }

    /// SF Symbol normally, pixel sprite in the Pixel theme.
    @ViewBuilder private func smallIcon(_ symbol: String, color: Color) -> some View {
        if t.isPixel {
            switch symbol {
            case "doc.on.doc": t.sprite(Sprite(rows: ["IIII..", "I..I..", "I.IIII", "I.I..I", "III..I", "..IIII"], outline: false), scale: 2, icon: color)
            case "play.circle.fill": t.sprite(Sprite(rows: ["I...", "II..", "III.", "IIII", "III.", "II..", "I..."], outline: false), scale: 1.5, icon: color)
            default: t.sprite(.speaker, scale: 1.5, icon: color)
            }
        } else {
            Image(systemName: symbol).font(ui.font(12, .semibold)).foregroundStyle(color)
        }
    }

    // MARK: Footer

    private var wordChips: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle(L("👆 Bấm một từ để tra", "👆 Tap a word to look it up"))
            FlowLayout(spacing: 5) {
                ForEach(Array(model.sentenceWords.enumerated()), id: \.offset) { _, w in
                    Button {
                        speaker.speak(w)
                        model.drillDown(w)
                    } label: {
                        Text(w)
                            .font(ui.font(12, .semibold))
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .foregroundStyle(t.text)
                            .themedChip(t, fill: t.card, stroke: t.isPixel ? t.outline : t.border)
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
            linkButton(L("GG Dịch", "Google Translate"), url: URL(string: "https://translate.google.com/?sl=de&tl=\(settings.target.rawValue)&op=translate&text=" + enc(model.text)))
            Spacer()
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(model.text, forType: .string)
            } label: {
                smallIcon("doc.on.doc", color: t.subtext)
            }
            .buttonStyle(.plain)
            .foregroundStyle(t.subtext)
            .help("Copy")
        }
        .font(ui.font(11, .semibold))
    }

    private func linkButton(_ title: String, url: URL?) -> some View {
        Button {
            if let url { NSWorkspace.shared.open(url) }
        } label: {
            HStack(spacing: 2) {
                Text(title)
                if t.isPixel { Text("»") } else { Image(systemName: "arrow.up.right").font(ui.font(8, .bold)) }
            }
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

/// Pixel theme: the reading bunny sits next to the translation bubble.
struct MascotBeside: ViewModifier {
    let t: Theme
    func body(content: Content) -> some View {
        if t.isPixel {
            HStack(alignment: .bottom, spacing: 4) {
                t.sprite(.bunny, scale: 3)
                    .padding(.bottom, 2)
                content
            }
        } else {
            content
        }
    }
}
