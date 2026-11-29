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
    /// Which reading fits the sentence, per target language (AI meaning is language-specific).
    @Published private(set) var contextGlosses: [TargetLang: ContextGloss] = [:]
    @Published private(set) var contextLoading = false
    /// Translations keyed by "lang|source text" — source is the lemma for words, the text for sentences.
    @Published private(set) var translations: [String: TranslationResult] = [:]
    @Published private(set) var translatingKeys: Set<String> = []
    /// Dictionary meanings glossed into the target language, keyed by "lang|lemma".
    @Published private(set) var glosses: [String: [String]] = [:]
    @Published private(set) var exampleGlosses: [String: [String]] = [:]
    @Published var pinned = false
    /// Pixel theme "–" button: show only word + translation.
    @Published var compact = false
    @Published private var backStack: [Frame] = []

    private var tasks: [Task<Void, Never>] = []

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
    private var translationSource: String {
        guard isWordLike, let info else { return text }
        let homonym = entries.filter { $0.lemma == info.lemma }.count > 1
        if homonym, let def = info.meanings.first {
            let short = def.replacingOccurrences(of: #"^\([^)]*\)\s*"#, with: "", options: .regularExpression)
            return "\(info.lemma) (\(short.prefix(60)))"
        }
        return info.lemma
    }

    var translation: TranslationResult? {
        translations[key(target, translationSource)] ?? translations[key(target, text)]
    }
    var translating: Bool { translation == nil && !translatingKeys.filter { $0.hasPrefix(target.rawValue + "|") }.isEmpty }
    /// Keyed per entry index too: homonyms (Bank/Bank) share a lemma but not their meanings.
    private var glossKey: String? { info.map { key(target, "#\(selected)|\($0.lemma)") } }
    var meaningGlosses: [String] { glossKey.flatMap { glosses[$0] } ?? [] }
    var exampleGlossList: [String] { glossKey.flatMap { exampleGlosses[$0] } ?? [] }
    var glossing: Bool { glossKey.map { glossingKeys.contains($0) } ?? false }
    @Published private var glossingKeys: Set<String> = []

    var sentenceWords: [String] {
        guard !isWordLike else { return [] }
        let words = text.split(whereSeparator: { $0.isWhitespace }).compactMap { SelectionReader.normalize(String($0)) }
        return words.count <= 30 ? words : []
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
        translations = [:]
        translatingKeys = []
        glosses = [:]
        exampleGlosses = [:]
        glossingKeys = []
        networkFailed = false
        loadingDict = isWordLike

        translate(t, to: target) // instant feedback; replaced by the lemma translation when known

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

            // "das Haus" → keep only neuter readings (drops "der Hau").
            if let article = t.split(separator: " ").first.map({ $0.lowercased() }), ["der", "die", "das"].contains(article) {
                let matching = found.filter { $0.articles.contains(article) }
                if !matching.isEmpty { found = matching }
            }

            guard let self, !Task.isCancelled, self.text == t else { return }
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
        let candidates = entries
        contextLoading = true
        tasks.append(Task { [weak self] in
            let g = await ContextSense.ask(word: t, sentence: sentence, candidates: candidates, target: lang)
            guard let self, !Task.isCancelled, self.text == t else { return }
            self.contextLoading = false
            guard let g else {
                if let info = self.info, self.entries.count > 1 {
                    self.contextGlosses[lang] = ContextGloss(lemma: info.lemma, meaning: nil, byAI: false)
                }
                return
            }
            self.contextGlosses[lang] = g
            if let i = g.index ?? self.entries.firstIndex(where: { $0.lemma.lowercased() == g.lemma.lowercased() }),
               self.entries.indices.contains(i), i != self.selected {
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
            // "Căn nhà" → "căn nhà": German nouns are capitalised, the translation shouldn't be.
            self.translations[k] = wordLike
                ? TranslationResult(text: r.text.prefix(1).lowercased() + r.text.dropFirst(), source: r.source)
                : r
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
        glossingKeys.insert(k)
        tasks.append(Task { [weak self] in
            let gl = await Translator.shared.translateBatch(meanings + examples, to: lang.rawValue)
            guard let self, !Task.isCancelled, self.text == t else { return }
            self.glossingKeys.remove(k)
            guard let gl else { return }
            self.glosses[k] = Array(gl.prefix(meanings.count))
            self.exampleGlosses[k] = Array(gl.dropFirst(meanings.count))
        })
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
