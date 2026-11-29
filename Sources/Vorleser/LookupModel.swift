import AppKit
import Foundation

@MainActor
final class LookupModel: ObservableObject {
    private struct Frame { let text: String; let context: String? }

    @Published private(set) var text = ""
    /// Sentence the word came from (chip drill-down or text around the selection).
    @Published private(set) var context: String?
    /// All dictionary readings, e.g. "heiße" → [heißen, heiß].
    @Published private(set) var entries: [WordInfo] = []
    @Published private(set) var selected = 0
    @Published private(set) var loadingDict = false
    /// Wiktionary unreachable (offline) — different message from "not found".
    @Published private(set) var networkFailed = false
    /// "Kuhlschrank" → ["Kühlschrank"] when nothing was found.
    @Published private(set) var suggestions: [String] = []
    /// Which reading fits the sentence, per target language (AI meaning is language-specific).
    @Published private(set) var contextGlosses: [TargetLang: ContextGloss] = [:]
    @Published private(set) var contextLoading = false
    /// What the word means in this sentence, from a real translator (bracket trick) — shown on the context card.
    @Published private(set) var contextMeanings: [TargetLang: String] = [:]
    @Published private var contextMeaningPending = false

    /// One meaning for the context card: in-sentence translation (bracket trick) → AI → dictionary translation.
    /// The bracket trick fails mostly on auxiliaries (würde, heiße), exactly where the AI's short answer is right.
    var contextMeaning: String? { contextMeanings[target] ?? contextGloss?.meaning ?? translation?.text }
    /// Translations keyed by "lang|source text" — source is the lemma for words, the text for sentences.
    @Published private(set) var translations: [String: TranslationResult] = [:]
    @Published private(set) var translatingKeys: Set<String> = []
    /// Dictionary meanings glossed into the target language, keyed by "lang|lemma".
    @Published private(set) var glosses: [String: [String]] = [:]
    @Published private(set) var exampleGlosses: [String: [String]] = [:]
    /// Translated Wiktionary usage labels that aren't in our built-in list.
    @Published private(set) var labelTranslations: [TargetLang: [String: String]] = [:]

    func labelText(_ l: String) -> String {
        let known = WordInfo.labelName(l, target: target)
        return known != l ? known : (labelTranslations[target]?[l] ?? l)
    }
    @Published var pinned = false
    /// Pixel theme "–" button: show only word + translation.
    @Published var compact = false
    @Published private var backStack: [Frame] = []

    private var tasks: [Task<Void, Never>] = []
    /// A separable verb was found from the clause ("mache … auf") — that reading wins outright.
    private var separableChosen = false

    // MARK: Derived state

    var target: TargetLang { AppSettings.shared.target }
    var info: WordInfo? { entries.indices.contains(selected) ? entries[selected] : nil }
    var canGoBack: Bool { !backStack.isEmpty }
    var contextGloss: ContextGloss? { contextGlosses[target] }

    /// Single word or a short phrase → dictionary lookup makes sense.
    var isWordLike: Bool {
        let words = text.split(separator: " ")
        return words.count <= 3 && text.count <= 40
    }

    /// What we translate: the dictionary form for words ("heiße" → "heißen"), the text itself otherwise.
    /// Homonyms (Bank = bench / bank) get their definition attached so the translation picks the right sense.
    /// The hint in brackets steers the translator and is cut from the result:
    /// same lemma + same part of speech (Bank/Bank) → definition; otherwise the part of speech
    /// ("sein (Possessivpronomen)" → "his", "einkaufen (Verb)" → "mua sắm", not "cửa hàng").
    private var translationSource: String {
        guard isWordLike, let info else { return text }
        let same = entries.filter { $0.lemma == info.lemma }
        if same.count > 1, Set(same.map { $0.partOfSpeech ?? "" }).count == 1, let def = info.meanings.first {
            let short = WordInfo.splitLabels(def).text
            return "\(info.lemma) (\(short.prefix(60)))"
        }
        if let pos = info.partOfSpeech, entries.count > 1 || pos.contains("Verb") || pos.contains("pronomen") {
            return "\(info.lemma) (\(pos))"
        }
        return info.lemma
    }

    /// Everything shown on the panel has arrived (the panel waits for this, up to ~1 s, so it doesn't jump).
    var isSettled: Bool {
        !loadingDict && !translationPending && !contextLoading && !contextMeaningPending && glossingKeys.isEmpty
    }

    private var translationPending: Bool { !translatingKeys.filter { $0.hasPrefix(target.rawValue + "|") }.isEmpty }

    var translation: TranslationResult? {
        if let t = translations[key(target, translationSource)] ?? translations[key(target, text)] { return t }
        // Translators down (no Apple pack + Google rate-limited): Wiktionary's own translations still help.
        guard !translationPending, let info else { return nil }
        let list = target == .vi ? info.vietnamese : info.english
        return list.isEmpty ? nil : TranslationResult(text: list.prefix(3).joined(separator: ", "), source: "Wiktionary")
    }
    var translating: Bool { translations[key(target, translationSource)] == nil && translations[key(target, text)] == nil && translationPending }

    /// Apple's offline pack for this language isn't downloaded yet (offer it on the panel).
    @Published private(set) var applePackMissing = false
    /// Keyed per entry index too: homonyms (Bank/Bank) share a lemma but not their meanings.
    private var glossKey: String? { info.map { key(target, "#\(selected)|\($0.lemma)") } }
    var meaningGlosses: [String] { glossKey.flatMap { glosses[$0] } ?? [] }
    var exampleGlossList: [String] { glossKey.flatMap { exampleGlosses[$0] } ?? [] }
    var glossing: Bool { glossKey.map { glossingKeys.contains($0) } ?? false }
    @Published private var glossingKeys: Set<String> = []

    var sentenceWords: [String] {
        guard !isWordLike else { return [] }
        let words = text.split(whereSeparator: { $0.isWhitespace }).compactMap { SelectionReader.normalize(String($0)) }
        return words.count <= 80 ? words : []
    }

    private func key(_ lang: TargetLang, _ s: String) -> String { "\(lang.rawValue)|\(s)" }

    // MARK: Navigation

    func start(_ t: String, context: String? = nil) {
        backStack.removeAll()
        load(t, context: context)
    }

    func drillDown(_ word: String) {
        backStack.append(Frame(text: text, context: context))
        load(word, context: ContextSense.sentence(containing: word, in: text) ?? text)
    }

    func goBack() {
        if let prev = backStack.popLast() { load(prev.text, context: prev.context) }
    }

    /// Switch the translation language (remembered for next time).
    func switchTarget(_ lang: TargetLang) {
        guard lang != AppSettings.shared.target else { return }
        AppSettings.shared.target = lang
        objectWillChange.send()
        refreshForSelection()
        askContext()
        checkApplePack()
        fetchContextMeaning()
    }

    /// Pick another reading ("Nghĩa khác").
    func selectEntry(_ i: Int) {
        guard entries.indices.contains(i), i != selected else { return }
        selected = i
        refreshForSelection()
    }

    // MARK: Loading

    func load(_ t: String, context ctx: String? = nil) {
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        text = t
        context = (ctx?.lowercased() == t.lowercased()) ? nil : ctx
        entries = []
        selected = 0
        contextGlosses = [:]
        contextLoading = false
        contextMeanings = [:]
        contextMeaningPending = false
        translations = [:]
        translatingKeys = []
        glosses = [:]
        exampleGlosses = [:]
        glossingKeys = []
        networkFailed = false
        suggestions = []
        loadingDict = isWordLike

        translate(t, to: target) // instant feedback; replaced by the lemma translation when known
        checkApplePack()
        fetchContextMeaning()

        guard isWordLike else { return }
        let term = ContextSense.dictionaryTerm(t)
        let sentence = context
        tasks.append(Task { [weak self] in
            let result = await Wiktionary.lookupAll(term)
            var found = result.entries
            var separable = false

            // Separable verb: "Ich mache das Fenster auf" → aufmachen, not machen.
            if let sentence, let particle = ContextSense.separableParticle(word: term, sentence: sentence),
               let verb = found.first(where: { ["Verb", "Hilfsverb", "Modalverb"].contains($0.partOfSpeech ?? "") }) {
                let compound = particle + verb.lemma
                if var c = await Wiktionary.lookupAll(compound).entries.first(where: { $0.partOfSpeech == "Verb" }) {
                    c.queried = term
                    c.inflectionNotes = ["trennbares Verb: \(term) … \(particle)"] + verb.inflectionNotes
                    found.insert(c, at: 0)
                    separable = true
                }
            }

            // Rare links (Haus → Hau genitive, haus → hausen imperative) only add noise — unless the
            // sentence needs them ("Mach … zu" relies on the imperative of machen).
            func only(_ e: WordInfo, _ s: String) -> Bool { !e.inflectionNotes.isEmpty && e.inflectionNotes.allSatisfy { $0.contains(s) } }
            if found.count > 1 {
                let kept = found.filter { e in !(only(e, "Genitiv") || (sentence == nil && only(e, "Imperativ"))) }
                if !kept.isEmpty { found = kept }
            }

            // "das Haus" → keep only neuter readings (drops "der Hau").
            if let article = t.split(separator: " ").first.map({ $0.lowercased() }), ["der", "die", "das"].contains(article) {
                let matching = found.filter { $0.articles.contains(article) }
                if !matching.isEmpty { found = matching }
            }

            // Nothing found: a typo (Kuhlschrank → Kühlschrank) or a compound (Krankenversicherungskarte)?
            var guesses: [String] = []
            if found.isEmpty, !result.networkFailed, !term.contains(" ") {
                guesses = Self.spellingGuesses(term)
                let isTypo = guesses.first.map { Self.editDistance($0.lowercased(), term.lowercased()) <= 2 } ?? false
                if !isTypo, let compound = await Wiktionary.splitCompound(term) { found = [compound] }
            }

            guard let self, !Task.isCancelled, self.text == t else { return }
            self.separableChosen = separable
            if found.isEmpty { self.suggestions = guesses }
            self.entries = found
            self.networkFailed = result.networkFailed
            self.loadingDict = false
            if let sentence, found.count > 1, !separable {
                self.selected = ContextSense.heuristicIndex(found, word: term, sentence: sentence)
            }
            self.refreshForSelection()
            self.askContext()
        })
    }

    private func fetchContextMeaning() {
        guard isWordLike, let sentence = context, contextMeanings[target] == nil else { return }
        let lang = target
        let t = text
        let word = ContextSense.dictionaryTerm(t)
        contextMeaningPending = true
        tasks.append(Task { [weak self] in
            let m = await ContextSense.meaningInSentence(word: word, sentence: sentence, target: lang)
            guard let self, !Task.isCancelled, self.text == t else { return }
            self.contextMeaningPending = false
            if let m { self.contextMeanings[lang] = m }
        })
    }

    private func checkApplePack() {
        let lang = target
        tasks.append(Task { [weak self] in
            let status = await Translator.shared.appleStatus(to: lang.rawValue)
            guard let self, !Task.isCancelled else { return }
            self.applePackMissing = status == .supported
        })
    }

    private func refreshForSelection() {
        translate(translationSource, to: target)
        gloss(to: target)
    }

    /// Ask on-device AI which reading fits the sentence (and its meaning there).
    private func askContext() {
        guard let sentence = context, isWordLike, !entries.isEmpty || !loadingDict else { return }
        let lang = target
        guard contextGlosses[lang] == nil else { return }
        guard ContextSense.aiAvailable else {
            // No AI: show what the grammar heuristics picked.
            if let info, entries.count > 1 { contextGlosses[lang] = ContextGloss(lemma: info.lemma, meaning: nil, byAI: false) }
            return
        }
        let t = text
        let term = ContextSense.dictionaryTerm(t)
        let all = entries
        // Grammar's pick goes first: the small model leans towards option 1, so let that bias point the right way.
        let (best, margin) = separableChosen ? (0, 99) : ContextSense.heuristic(all, word: term, sentence: sentence)
        let confident = all.count > 1 && margin >= 3
        let order = [best] + all.indices.filter { $0 != best }
        let candidates = order.map { all[$0] }
        contextLoading = true
        tasks.append(Task { [weak self] in
            var g = await ContextSense.ask(word: t, sentence: sentence, candidates: candidates, target: lang)
            var picked = g?.index.map { order.indices.contains($0) ? order[$0] : best }
            // Clear grammar beats the model: keep our pick and only ask what it means here.
            if confident, let p = picked, p != best {
                vlog.notice("context: AI picked \(all[p].lemma, privacy: .public), grammar is sure of \(all[best].lemma, privacy: .public)")
                let m = await ContextSense.ask(word: t, sentence: sentence, candidates: [all[best]], target: lang)
                g = ContextGloss(lemma: all[best].lemma, meaning: m?.meaning, byAI: m != nil, index: 0)
                picked = best
            }
            guard let self, !Task.isCancelled, self.text == t else { return }
            self.contextLoading = false
            guard var g else {
                if let info = self.info, self.entries.count > 1 {
                    self.contextGlosses[lang] = ContextGloss(lemma: info.lemma, meaning: nil, byAI: false)
                }
                return
            }
            g.index = picked
            self.contextGlosses[lang] = g
            if let i = picked, self.entries.indices.contains(i), i != self.selected {
                self.selected = i
                self.refreshForSelection()
            }
        })
    }

    private func translate(_ source: String, to lang: TargetLang) {
        let k = key(lang, source)
        guard translations[k] == nil, !translatingKeys.contains(k) else { return }
        let t = text
        let wordLike = isWordLike
        translatingKeys.insert(k)
        tasks.append(Task { [weak self] in
            let r = await Translator.shared.translate(source, to: lang.rawValue)
            guard let self, !Task.isCancelled, self.text == t else { return }
            self.translatingKeys.remove(k)
            guard let r, !r.text.isEmpty else { return }
            var text = r.text
            // Homonym hint "Bank (Sitzgelegenheit…)" → show only "bench", not the translated hint.
            if wordLike, source.contains(" ("), let open = text.firstIndex(of: "(") {
                let head = text[..<open].trimmingCharacters(in: .whitespaces)
                if !head.isEmpty { text = head }
            }
            // "Căn nhà" → "căn nhà": German nouns are capitalised, the translation shouldn't be.
            if wordLike { text = text.prefix(1).lowercased() + text.dropFirst() }
            self.translations[k] = TranslationResult(text: text, source: r.source)
        })
    }

    /// Gloss the German definitions into the target language (on-device only).
    /// Translate the German definitions + examples into the reader's language.
    private func gloss(to lang: TargetLang) {
        guard let info, !(info.meanings.isEmpty && info.examples.isEmpty) else { return }
        let k = key(lang, "#\(selected)|\(info.lemma)")
        guard glosses[k] == nil, !glossingKeys.contains(k) else { return }
        let t = text
        // Translate only the definition text; usage labels "(trans., geh.)" are mapped locally.
        let meanings = info.meanings.prefix(4).map { WordInfo.splitLabels($0).text }
        let examples = Array(info.examples.prefix(2))
        // Usage labels we have no translation for (Architektur, Taxonomie…) ride along in the same request.
        var unknown: [String] = []
        for m in info.meanings.prefix(4) {
            for l in WordInfo.splitLabels(m).labels
            where WordInfo.showLabel(l) && WordInfo.labelName(l, target: lang) == l && labelTranslations[lang]?[l] == nil && !unknown.contains(l) {
                unknown.append(l)
            }
        }
        glossingKeys.insert(k)
        tasks.append(Task { [weak self] in
            let gl = await Translator.shared.translateBatch(meanings + examples + unknown, to: lang.rawValue)
            guard let self, !Task.isCancelled, self.text == t else { return }
            self.glossingKeys.remove(k)
            guard let gl else { return }
            self.glosses[k] = Array(gl.prefix(meanings.count))
            self.exampleGlosses[k] = Array(gl.dropFirst(meanings.count).prefix(examples.count))
            for (i, l) in unknown.enumerated() where meanings.count + examples.count + i < gl.count {
                let tr = gl[meanings.count + examples.count + i]
                if !tr.isEmpty { self.labelTranslations[lang, default: [:]][l] = tr.lowercased() }
            }
        })
    }

    static func editDistance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        guard !a.isEmpty else { return b.count }
        guard !b.isEmpty else { return a.count }
        var row = Array(0...b.count)
        for i in 1...a.count {
            var prev = row[0]
            row[0] = i
            for j in 1...b.count {
                let cur = row[j]
                row[j] = min(row[j] + 1, row[j - 1] + 1, prev + (a[i - 1] == b[j - 1] ? 0 : 1))
                prev = cur
            }
        }
        return row[b.count]
    }

    static func spellingGuesses(_ word: String) -> [String] {
        let sc = NSSpellChecker.shared
        let guesses = sc.guesses(forWordRange: NSRange(location: 0, length: (word as NSString).length), in: word,
                                 language: "de", inSpellDocumentWithTag: 0) ?? []
        return Array(guesses.filter { $0.lowercased() != word.lowercased() }.prefix(3))
    }

    func savedWord() -> SavedWord {
        let lemma = info?.lemma ?? text
        let vi = translations[key(.vi, lemma)]?.text ?? contextGlosses[.vi]?.meaning
        return SavedWord(word: lemma,
                         article: info?.articles.first,
                         translation: vi ?? translation?.text ?? info?.english.joined(separator: ", ") ?? "",
                         ipa: info?.ipa,
                         plural: info?.plural,
                         example: info?.examples.first)
    }
}
