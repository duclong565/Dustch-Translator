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
    /// Whole sentence translated (shown on the context card, like Google Translate would).
    @Published private(set) var sentenceTranslations: [TargetLang: String] = [:]
    /// Each reading's own short translation (twin chips show it instead of a German definition).
    @Published private(set) var candidateTranslations: [TargetLang: [String]] = [:]
    /// Idiom from Wiktionary that matches the sentence, with its translated meaning.
    @Published private(set) var idioms: [TargetLang: (Idiom, String?)] = [:]

    /// One meaning for the context card: in-sentence translation (bracket trick) → AI → dictionary translation.
    /// The bracket trick fails mostly on auxiliaries (würde, heiße), exactly where the AI's short answer is right.
    /// The word's meaning on the context card comes only from the translated sentence (or the AI if the user enabled it).
    var contextMeaning: String? { contextMeanings[target] ?? (contextGloss?.byAI == true ? contextGloss?.meaning : nil) }
    var sentenceTranslation: String? { sentenceTranslations[target] }
    var idiom: (Idiom, String?)? { idioms[target] }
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
        return Self.hintSource(for: info, among: entries)
    }

    /// Everything shown on the panel has arrived (the panel waits for this, up to ~1 s, so it doesn't jump).
    var isSettled: Bool {
        !loadingDict && !translationPending && !contextLoading && glossingKeys.isEmpty
    }

    private var translationPending: Bool { !translatingKeys.filter { $0.hasPrefix(target.rawValue + "|") }.isEmpty }

    var translation: TranslationResult? {
        // A word with several readings: Wiktionary's own translation of the chosen one is safest.
        if isWordLike, entries.count > 1, let info {
            let curated = target == .vi ? info.vietnamese : info.english
            if !curated.isEmpty { return TranslationResult(text: curated.prefix(3).joined(separator: ", "), source: "Wiktionary") }
            if target == .vi, !info.english.isEmpty, let c = candidateTranslations[target], selected < c.count, !c[selected].isEmpty {
                return TranslationResult(text: c[selected], source: "Wiktionary")
            }
        }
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
        resolveContext()
        checkApplePack()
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
        sentenceTranslations = [:]
        candidateTranslations = [:]
        idioms = [:]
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

            // The particle itself was selected: "Ich hole dich um acht ab" + "ab" → abholen.
            if !separable, let sentence {
                let verbPOS = ["Verb", "Hilfsverb", "Modalverb"]
                for cand in ContextSense.separableVerbCandidates(particle: term, sentence: sentence) {
                    guard let verb = await Wiktionary.lookupAll(cand).entries.first(where: { verbPOS.contains($0.partOfSpeech ?? "") })
                    else { continue }
                    let compound = term.lowercased() + verb.lemma
                    if var c = await Wiktionary.lookupAll(compound).entries.first(where: { $0.partOfSpeech == "Verb" }) {
                        c.queried = term
                        c.inflectionNotes = ["trennbares Verb: \(cand) … \(term)"]
                        found.insert(c, at: 0)
                        separable = true
                    }
                    break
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
            self.resolveContext()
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

    /// Which reading fits the sentence, and what the word means there — from sources, not guesses:
    /// 1. separable verb found in the clause, 2. clear grammar, 3. the reading whose dictionary translation
    /// agrees with the word's translation inside the translated sentence, 4. on-device AI (only if enabled).
    private func resolveContext() {
        guard let sentence = context, isWordLike else { return }
        let lang = target
        guard contextGlosses[lang] == nil else { return }
        let t = text
        let term = ContextSense.dictionaryTerm(t)
        let all = entries
        let separable = separableChosen
        let sel = selected
        let sources = all.map { Self.hintSource(for: $0, among: all) }
        contextLoading = true
        tasks.append(Task { [weak self] in
            async let markedTask = ContextSense.translateMarked(word: term, sentence: sentence, target: lang)
            async let candTask = all.count > 1 ? Translator.shared.translateBatch(sources, to: lang.rawValue) : nil
            let marked = await markedTask
            let machine = (await candTask)?.map(Self.cutHint)
            // Wiktionary's hand-made translations first (sein → his, its), machine translation otherwise.
            // Few entries have Vietnamese ones, so English ones are translated to Vietnamese (reliable for short words).
            let pivots = lang == .vi ? await Self.viaEnglish(all) : Array(repeating: nil, count: all.count)
            let cands: [String]? = machine.map { m in
                m.enumerated().map { i, tr in
                    let curated = lang == .vi ? all[i].vietnamese : all[i].english
                    if !curated.isEmpty { return curated.prefix(2).joined(separator: ", ") }
                    return pivots[i] ?? tr
                }
            }
            var idiom = ContextSense.findIdiom(in: sentence, entries: all)
            var idiomMeaning: String?
            if let found = idiom {
                var german = found.note
                if german == nil { german = await Wiktionary.idiomMeaning(found.title) }
                if let german { idiomMeaning = await Translator.shared.translate(german, to: lang.rawValue)?.text }
                if idiomMeaning == nil && found.note == nil { idiom = nil } // no explanation anywhere → don't show
            }

            var pick: Int? = nil
            var how: ContextGloss.Source = .grammar
            if all.count > 1 {
                let (best, margin) = separable ? (0, 99) : ContextSense.heuristic(all, word: term, sentence: sentence)
                pick = best
                if margin < 3, let gloss = marked?.gloss, let cands {
                    // Agreement with the translated sentence beats a weak grammar guess.
                    let scores = cands.enumerated().map { i, c in
                        ContextSense.overlap(gloss, c) * 2
                            + (lang == .vi ? all[i].vietnamese : all[i].english).map { ContextSense.overlap(gloss, $0) }.reduce(0, +)
                    }
                    if let top = scores.max(), top > 0, let i = scores.firstIndex(of: top) { pick = i; how = .sentence }
                }
                if margin < 3, how != .sentence, AppSettings.shared.useAI, ContextSense.aiAvailable,
                   let g = await ContextSense.ask(word: t, sentence: sentence, candidates: all, target: lang), let i = g.index {
                    pick = i
                    how = .ai
                }
            } else if marked?.gloss != nil {
                how = .sentence
            }

            // No usable bracket gloss: find which dictionary translation the translated sentence uses.
            var meaning = marked?.gloss
            if meaning == nil, let st = marked?.sentence, !all.isEmpty {
                let entry = all[min(pick ?? sel, all.count - 1)]
                meaning = await ContextSense.meaningInTranslatedSentence(entry, sentence: st, target: lang)
                if meaning != nil, all.count == 1 { how = .sentence }
            }

            guard let self, !Task.isCancelled, self.text == t else { return }
            self.contextLoading = false
            if let marked { self.sentenceTranslations[lang] = marked.sentence }
            if let g = meaning { self.contextMeanings[lang] = g }
            if let cands { self.candidateTranslations[lang] = cands }
            if let idiom { self.idioms[lang] = (idiom, idiomMeaning) }
            let lemma = pick.map { all[$0].lemma } ?? self.info?.lemma ?? term
            self.contextGlosses[lang] = ContextGloss(lemma: lemma, meaning: meaning, byAI: how == .ai, index: pick, source: how)
            if let i = pick, self.entries.indices.contains(i), i != self.selected {
                self.selected = i
                self.refreshForSelection()
            }
        })
    }

    /// "lemma (part of speech)" / "lemma (definition)" for a reading — the hint steers the translator.
    static func hintSource(for info: WordInfo, among entries: [WordInfo]) -> String {
        let same = entries.filter { $0.lemma == info.lemma }
        if same.count > 1, Set(same.map { $0.partOfSpeech ?? "" }).count == 1, let def = info.meanings.first {
            return "\(info.lemma) (\(WordInfo.splitLabels(def).text.prefix(60)))"
        }
        if let pos = info.partOfSpeech, entries.count > 1 || pos.contains("Verb") || pos.contains("pronomen") {
            return "\(info.lemma) (\(pos))"
        }
        return info.lemma
    }

    /// Vietnamese for each reading through its curated English translations ("his, its" → "của anh ấy, của nó").
    static func viaEnglish(_ entries: [WordInfo]) async -> [String?] {
        let english = entries.map { $0.vietnamese.isEmpty && !$0.english.isEmpty ? $0.english.prefix(2).joined(separator: ", ") : "" }
        let todo = english.indices.filter { !english[$0].isEmpty }
        guard !todo.isEmpty, let out = await Translator.shared.translateBatch(todo.map { english[$0] }, from: "en", to: "vi") else {
            return Array(repeating: nil, count: entries.count)
        }
        var result = [String?](repeating: nil, count: entries.count)
        for (k, i) in todo.enumerated() where k < out.count && !out[k].isEmpty { result[i] = out[k].lowercased() }
        return result
    }

    /// "bench (seating …)" → "bench"
    nonisolated static func cutHint(_ s: String) -> String {
        guard let open = s.firstIndex(of: "(") else { return s }
        let head = s[..<open].trimmingCharacters(in: .whitespaces)
        return head.isEmpty ? s : head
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
            where WordInfo.showLabel(l) && WordInfo.labelName(l, target: lang) == l && labelTranslations[lang]?[l] == nil
                && !unknown.contains(l) && !WordInfo.isGermanPattern(l) {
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
        // The meaning *in this sentence* first: that's what the user just understood.
        let inSentence = isWordLike ? (contextMeanings[.vi] ?? contextMeaning) : nil
        let vi = translations[key(.vi, lemma)]?.text ?? contextGlosses[.vi]?.meaning
        return SavedWord(word: lemma,
                         article: info?.articles.first,
                         translation: inSentence ?? vi ?? translation?.text ?? info?.english.joined(separator: ", ") ?? "",
                         ipa: info?.ipa,
                         plural: info?.plural,
                         example: info?.examples.first,
                         sentence: isWordLike ? context : nil)
    }
}
