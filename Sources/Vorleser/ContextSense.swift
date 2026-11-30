import Foundation
import FoundationModels

/// Which dictionary reading fits the sentence? ("Ich heiße Anna" → heißen, "die heiße Suppe" → heiß)
struct ContextGloss: Equatable {
    enum Source { case grammar, sentence, ai }
    var lemma: String
    var meaning: String?      // the word's translation inside the translated sentence
    var byAI: Bool
    var index: Int? = nil     // which entry was picked (lemmas can repeat, e.g. Bank/Bank)
    var source: Source = .grammar
}

enum ContextSense {
    static var aiAvailable: Bool {
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var cache: [String: ContextGloss] = [:]
    nonisolated(unsafe) private static var warm: LanguageModelSession?

    /// Load the on-device model ahead of time (first answer drops from ~2.5s to <1s).
    static func prewarm() {
        guard aiAvailable else { return }
        let s = LanguageModelSession()
        s.prewarm()
        lock.withLock { warm = s }
    }

    // MARK: Grammar heuristics (instant, offline, no AI)

    private static let pronounPerson: [String: [String]] = [
        "ich": ["1. Person Singular"],
        "du": ["2. Person Singular"],
        "er": ["3. Person Singular"], "es": ["3. Person Singular"], "man": ["3. Person Singular"],
        "sie": ["3. Person Singular", "3. Person Plural"],
        "wir": ["1. Person Plural"],
        "ihr": ["2. Person Plural"],
    ]

    private static let determiners: Set<String> = [
        "der", "die", "das", "den", "dem", "des", "ein", "eine", "einen", "einem", "einer", "eines",
        "kein", "keine", "keinen", "keinem", "keiner", "keines", "mein", "meine", "meinen", "meinem", "meiner",
        "dein", "deine", "deinen", "deinem", "deiner", "sein", "seine", "seinen", "seinem", "seiner",
        "unser", "unsere", "unseren", "unserem", "unserer", "euer", "eure", "euren", "eurem", "eurer",
        "ihre", "ihren", "ihrem", "ihrer", "diese", "dieser", "dieses", "diesen", "diesem",
        "sehr", "so", "zu", "ganz", "ziemlich", "viel", "viele",
        "im", "am", "zum", "zur", "vom", "beim", "ins", "ans",
    ]

    /// Article/contraction → genders it can introduce (soft hint: der Kiefer / die Kiefer).
    private static let articleGenders: [String: Set<String>] = [
        "der": ["m", "f"], "die": ["f"], "das": ["n"], "den": ["m"], "dem": ["m", "n"], "des": ["m", "n"],
        "ein": ["m", "n"], "eine": ["f"], "einen": ["m"], "einem": ["m", "n"], "einer": ["f"], "eines": ["m", "n"],
        "im": ["m", "n"], "am": ["m", "n"], "zum": ["m", "n"], "zur": ["f"], "vom": ["m", "n"], "beim": ["m", "n"], "ins": ["n"],
    ]

    private static func tokens(_ s: String) -> [String] {
        s.split(whereSeparator: { $0.isWhitespace }).map {
            $0.trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.symbols)).lowercased()
        }.filter { !$0.isEmpty }
    }

    /// Index of the best entry using simple grammar clues around the word.
    static func heuristicIndex(_ entries: [WordInfo], word: String, sentence: String) -> Int {
        heuristic(entries, word: word, sentence: sentence).index
    }

    /// Best entry + how sure we are (margin over the runner-up). Margin ≥ 3 = grammar is clear.
    static func heuristic(_ entries: [WordInfo], word: String, sentence: String) -> (index: Int, margin: Int) {
        guard entries.count > 1 else { return (0, 0) }
        let toks = tokens(sentence)
        let w = word.lowercased()
        guard let i = toks.firstIndex(of: w) else { return (0, 0) }
        let endsWithBang = sentence.trimmingCharacters(in: .whitespaces).hasSuffix("!")
        let rawWords = sentence.split(whereSeparator: { $0.isWhitespace })
            .map { $0.trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.symbols)) }.filter { !$0.isEmpty }
        let rawNext: String? = i + 1 < rawWords.count ? rawWords[i + 1] : nil
        let prev = i > 0 ? toks[i - 1] : nil
        let next = i + 1 < toks.count ? toks[i + 1] : nil
        let sentenceInitial = i == 0
        let verbs: Set<String> = ["Verb", "Hilfsverb", "Modalverb"]

        func score(_ e: WordInfo) -> Int {
            var s = 0
            let pos = e.partOfSpeech ?? ""
            for p in [prev, next].compactMap({ $0 }) {
                if let persons = pronounPerson[p], verbs.contains(pos) {
                    s += 2
                    if e.inflectionNotes.contains(where: { n in persons.contains { n.contains($0) } }) { s += 3 }
                }
            }
            if let p = prev, determiners.contains(p) {
                if pos == "Adjektiv" || pos == "Substantiv" { s += 3 }
                if verbs.contains(pos) { s -= 1 }
            }
            // "sucht sein Handy": possessive right before a (capitalised) noun.
            if pos.contains("Possessivpronomen"), let n = next, let raw = rawNext, raw.first?.isUppercase == true, !n.isEmpty { s += 4 }
            // Article/contraction agrees with the noun's gender (eine alte Kiefer → die Kiefer).
            if pos == "Substantiv", !e.genders.isEmpty {
                let near = [prev, i >= 2 ? toks[i - 2] : nil, i >= 3 ? toks[i - 3] : nil].compactMap { $0 }
                if let art = near.first(where: { articleGenders[$0] != nil }), let g = articleGenders[art] {
                    s += e.genders.contains(where: g.contains) ? 2 : -1
                }
            }
            // Capitalised in the middle of a sentence → noun.
            if !sentenceInitial, word.first?.isUppercase == true, pos == "Substantiv" { s += 3 }
            // German main clauses open with the verb in questions and commands: "Gehen wir?", "Mach …!"
            if sentenceInitial, verbs.contains(pos) {
                s += 1
                if endsWithBang || e.inflectionNotes.contains(where: { $0.contains("Imperativ") }) { s += 2 }
            }
            return s
        }
        let scores = entries.map(score)
        let best = scores.max() ?? 0
        let idx = scores.firstIndex(of: best) ?? 0
        let runnerUp = scores.enumerated().filter { $0.offset != idx }.map(\.element).max() ?? best
        return (idx, best - runnerUp)
    }

    // MARK: Lookup helpers

    /// "das Haus" → "Haus", "sich freuen" → "freuen": what to look up in the dictionary.
    static func dictionaryTerm(_ t: String) -> String {
        let parts = t.split(separator: " ").map(String.init)
        // "am besten" → "besten" (superlative of gut) as well.
        let strip: Set<String> = ["der", "die", "das", "den", "dem", "des", "ein", "eine", "einen", "einem", "einer", "eines", "sich", "am"]
        if parts.count >= 2, strip.contains(parts[0].lowercased()) { return parts.dropFirst().joined(separator: " ") }
        return t
    }

    private static let separablePrefixes: Set<String> = [
        "ab", "an", "auf", "aus", "bei", "ein", "fest", "fort", "her", "heraus", "herein", "herunter", "hin",
        "hinaus", "hinein", "los", "mit", "nach", "vor", "voran", "vorbei", "weg", "weiter", "zu", "zurück",
        "zusammen", "um", "statt", "teil", "fern", "heim", "wieder", "kennen", "spazieren", "frei", "hoch",
    ]

    /// "Ich mache das Fenster auf." + "mache" → "auf" (the particle closing the clause).
    static func separableParticle(word: String, sentence: String) -> String? {
        let raw = sentence.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let strip = CharacterSet.punctuationCharacters.union(.symbols)
        guard let i = raw.firstIndex(where: { $0.trimmingCharacters(in: strip).lowercased() == word.lowercased() }),
              i + 1 < raw.count else { return nil }
        var last: String?
        for tok in raw[(i + 1)...] {
            let clean = tok.trimmingCharacters(in: strip).lowercased()
            if !clean.isEmpty { last = clean }
            if let c = tok.last, ",.;:!?".contains(c) { break }
        }
        guard let p = last, separablePrefixes.contains(p) else { return nil }
        return p
    }

    /// The other direction: the user selected the particle itself ("Ich hole dich um acht [ab].").
    /// Returns the words that may be its verb, most likely first (V2 position, then imperative V1).
    static func separableVerbCandidates(particle: String, sentence: String) -> [String] {
        let p = particle.lowercased()
        guard separablePrefixes.contains(p) else { return [] }
        let raw = sentence.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let strip = CharacterSet.punctuationCharacters.union(.symbols)
        func clean(_ s: String) -> String { s.trimmingCharacters(in: strip) }
        func endsClause(_ s: String) -> Bool { s.last.map { ",.;:!?".contains($0) } ?? false }
        // The particle must close its clause, otherwise it's a preposition ("Ich warte auf dich").
        guard let i = raw.indices.first(where: { clean(raw[$0]).lowercased() == p && ($0 == raw.count - 1 || endsClause(raw[$0])) })
        else { return [] }
        var start = i
        while start > 0, !endsClause(raw[start - 1]) { start -= 1 }
        let clause = raw[start..<i].map(clean).filter { !$0.isEmpty }
        let skip: Set<String> = ["ich", "du", "er", "sie", "es", "wir", "ihr", "man", "und", "aber", "dann", "denn",
                                 "oder", "der", "die", "das", "den", "dem", "ein", "eine", "einen", "mich", "dich", "uns"]
        var order: [String] = []
        for k in [1, 0, 2] where k < clause.count { order.append(clause[k]) }
        order += clause
        var seen = Set<String>()
        return order.filter { w in
            let l = w.lowercased()
            return !skip.contains(l) && (w.first?.isLowercase == true || w == clause.first) && seen.insert(l).inserted
        }.prefix(3).map { $0 }
    }

    // MARK: Meaning in this sentence — the bracket trick

    struct MarkedTranslation {
        var sentence: String   // the whole sentence, translated (what Google Translate would show)
        var gloss: String?     // the bracketed word's translation, if the brackets survived
    }

    /// Translate the sentence with the word wrapped in [brackets]: one request gives both the sentence
    /// translation and what the word means *here* ("im [Schloss] der Haustür" → "ở [ổ khóa] cửa trước").
    static func translateMarked(word: String, sentence: String, target: TargetLang) async -> MarkedTranslation? {
        let ns = sentence as NSString
        let pattern = "(?<![\\p{L}])" + NSRegularExpression.escapedPattern(for: word) + "(?![\\p{L}])"
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = re.firstMatch(in: sentence, range: NSRange(location: 0, length: ns.length)) else {
            return await Translator.shared.translate(sentence, to: target.rawValue).map { MarkedTranslation(sentence: $0.text, gloss: nil) }
        }
        let marked = ns.replacingCharacters(in: m.range, with: "[" + ns.substring(with: m.range) + "]")
        // Brackets can derail a translator ("Die [Lage]…" → "Điền địa phương…"), so the sentence line uses the
        // plain translation, and the bracketed gloss only counts if the plain translation says the same words.
        async let plainTask = Translator.shared.translate(sentence, to: target.rawValue)
        async let markedTask = Translator.shared.translate(marked, to: target.rawValue)
        let (plainR, markedR) = await (plainTask, markedTask)
        guard let out = markedR?.text ?? plainR?.text else { return nil }
        let plain = plainR?.text ?? out.replacingOccurrences(of: "[", with: "").replacingOccurrences(of: "]", with: "")
        guard let open = out.firstIndex(of: "["), let close = out[open...].firstIndex(of: "]") else {
            return MarkedTranslation(sentence: plain, gloss: nil)
        }
        let gloss = out[out.index(after: open)..<close].trimmingCharacters(in: .whitespaces)
        let glossWords = gloss.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init).filter { $0.count >= 2 }
        let plainLower = plain.lowercased()
        let agrees = !glossWords.isEmpty && glossWords.filter { plainLower.contains($0) }.count * 2 >= glossWords.count
        let ok = agrees && !gloss.isEmpty && gloss.count <= 40 && gloss.split(separator: " ").count <= 5
            && gloss.rangeOfCharacter(from: .letters) != nil
            && !(target == .vi && gloss.lowercased() == word.lowercased())
        return MarkedTranslation(sentence: plain, gloss: ok ? gloss.prefix(1).lowercased() + gloss.dropFirst() : nil)
    }

    /// When the bracket trick fails: which of the dictionary's own translations of this reading does the
    /// translated sentence actually use? ("deadline, period, respite" vs "The deadline for … ends" → "deadline").
    static func meaningInTranslatedSentence(_ entry: WordInfo, sentence: String, target: TargetLang) async -> String? {
        var cands = (target == .vi ? entry.vietnamese : entry.english).prefix(10).map { $0 }
        if target == .vi, !entry.english.isEmpty,
           let out = await Translator.shared.translateBatch(Array(entry.english.prefix(10)), from: "en", to: "vi") {
            cands += out
        }
        let filler: Set<String> = ["to", "sth", "something", "someone", "somebody", "sb", "oneself", "one's", "a", "an", "the"]
        func tokens(_ s: String) -> [String] {
            s.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)
        }
        let sent = tokens(sentence)
        guard !sent.isEmpty else { return nil }
        var best: (text: String, len: Int)?
        for raw in cands {
            let c = LookupModel.cutHint(raw).trimmingCharacters(in: .whitespaces)
            let words = tokens(c).filter { !filler.contains($0) }
            guard !words.isEmpty, words.count <= 4, words.joined().count >= 3 else { continue }
            let hit: Bool
            if target == .vi {
                // Vietnamese syllables only mean something together: require the phrase as written.
                hit = sent.count >= words.count && (0...(sent.count - words.count)).contains { Array(sent[$0..<($0 + words.count)]) == words }
            } else {
                // English phrasal verbs split around the object: "pick you up" still uses "pick up".
                hit = words.allSatisfy(sent.contains)
            }
            if hit, words.count > (best?.len ?? 0) { best = (words.joined(separator: " "), words.count) }
        }
        return best?.text
    }

    /// Words two translations share ("băng ghế" vs "ghế dài" → 1). Used to pick the reading whose
    /// dictionary translation agrees with what the word means in the translated sentence.
    static func overlap(_ a: String, _ b: String) -> Int {
        func words(_ s: String) -> Set<String> {
            Set(s.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init).filter { $0.count >= 2 })
        }
        return words(a).intersection(words(b)).count
    }

    // MARK: Idioms (Wiktionary's Redewendungen), no guessing

    private static let idiomFiller: Set<String> = [
        "jemand", "jemanden", "jemandem", "jemandes", "etwas", "sich", "irgendwo", "irgendwie",
        "der", "die", "das", "den", "dem", "des", "ein", "eine", "einen", "einem", "einer", "eines",
        "sein", "haben", "werden", "ist", "sind", "war", "hat", "im", "am", "zum", "zur", "in", "an", "auf", "zu", "mit", "von",
    ]

    /// An idiom listed on one of the entries whose words all occur in the sentence
    /// ("Er hat mir einen Bären aufgebunden." ↔ "jemandem einen Bären aufbinden").
    static func findIdiom(in sentence: String, entries: [WordInfo]) -> Idiom? {
        let toks = tokens(sentence)
        let lowered = " " + toks.joined(separator: " ") + " "
        var best: (Idiom, Int)?
        for idiom in entries.flatMap(\.idioms) {
            let words = tokens(idiom.title)
            let content = words.filter { !idiomFiller.contains($0) }
            guard !content.isEmpty else { continue }
            // Short idioms ("in einem Zug") must appear literally.
            if content.count < 2 {
                if lowered.contains(" " + words.joined(separator: " ") + " "), best == nil || best!.1 < words.count {
                    best = (idiom, words.count)
                }
                continue
            }
            let matched = content.allSatisfy { w in
                toks.contains { t in
                    t == w || (w.count >= 4 && t.hasPrefix(String(w.prefix(4))))       // Bären/Bär
                        || (w.count >= 5 && t.contains(String(w.dropLast(2).suffix(4)))) // stems inside participles
                        || (w.count >= 6 && w.hasSuffix("en") && t.count >= 6
                            && t.hasPrefix(String(w.prefix(3))) && t.contains("ge"))    // aufbinden ↔ aufgebunden
                }
            }
            if matched, best == nil || best!.1 < content.count { best = (idiom, content.count) }
        }
        return best?.0
    }

    // MARK: On-device AI (Apple Intelligence)

    /// Ask the on-device model which reading fits + its short meaning in this sentence.
    /// Numbered options with a one-line German definition work far better than free-form lemmas.
    static func ask(word: String, sentence: String, candidates: [WordInfo], target: TargetLang) async -> ContextGloss? {
        guard aiAvailable else { return nil }
        let cacheKey = "\(target.rawValue)|\(word)|\(sentence)"
        if let c = lock.withLock({ cache[cacheKey] }) { return c }
        let vi = target == .vi
        let label = vi ? "VI" : "EN"
        let instructions = """
        You help \(vi ? "Vietnamese" : "English-speaking") people learn German. You get a German sentence, one word \
        from it, and the possible dictionary forms of that word.
        Decide which dictionary form the word has in THIS sentence and what it means here.
        Answer in exactly this format, nothing else:
        OPTION: <number of the matching dictionary form>
        \(label): <\(vi ? "nghĩa tiếng Việt ngắn gọn (tối đa 6 từ) của từ này trong câu" : "short English meaning (max 6 words) of the word in this sentence")>

        Example:
        Sentence: Morgen fährt sie mit dem Zug nach Berlin.
        Word: fährt
        Possible dictionary forms:
        1. fahren (Verb): sich mit einem Fahrzeug fortbewegen
        OPTION: 1
        \(label): \(vi ? "đi (bằng tàu/xe)" : "travels (by train)")
        """
        let options: [String] = candidates.isEmpty
            ? ["\(word)"]
            : candidates.map { c in
                var o = "\(c.lemma) (\(c.partOfSpeech ?? "?"))"
                if let m = c.meanings.first { o += ": " + String(m.prefix(90)) }
                return o
            }
        let list = options.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        let prompt = "Sentence: \(sentence)\nWord: \(word)\nPossible dictionary forms:\n\(list)"
        do {
            let session = LanguageModelSession(instructions: instructions)
            let r = try await session.respond(to: prompt, options: GenerationOptions(temperature: 0))
            var option: Int?
            var meaning: String?
            for line in r.content.components(separatedBy: "\n") {
                let l = line.trimmingCharacters(in: .whitespaces)
                if l.uppercased().hasPrefix("OPTION:") {
                    option = Int(l.dropFirst(7).trimmingCharacters(in: .whitespaces).prefix(while: \.isNumber))
                } else if l.uppercased().hasPrefix("\(label):") {
                    meaning = String(l.dropFirst(label.count + 1)).trimmingCharacters(in: .whitespaces)
                }
            }
            // A Vietnamese "meaning" that repeats the German word isn't a translation.
            // (English is exempt: cognates like Bank → bank are fine.)
            if let m = meaning, m.isEmpty || (vi && word.count > 3 && m.lowercased().contains(word.lowercased())) { meaning = nil }
            let idx = option.map { $0 - 1 }
            let lemma: String
            if candidates.isEmpty { lemma = word }
            else if let i = idx, candidates.indices.contains(i) { lemma = candidates[i].lemma }
            else { return nil }
            vlog.notice("AI context: \(word, privacy: .public) → option \(option ?? -1, privacy: .public)")
            let g = ContextGloss(lemma: lemma, meaning: meaning, byAI: true, index: idx)
            lock.withLock {
                if cache.count > 200 { cache.removeAll() }
                cache[cacheKey] = g
            }
            return g
        } catch {
            vlog.notice("AI context failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// Sentence of `text` that contains `word` (texts can be whole paragraphs).
    static func sentence(containing word: String, in text: String) -> String? {
        var sentences: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { s, _, _, _ in
            if let s { sentences.append(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
        let w = word.lowercased()
        let hit = sentences.first { tokens($0).contains(w) } ?? sentences.first { $0.lowercased().contains(w) }
        guard let hit, hit.count <= 400, tokens(hit).count > 1 else { return nil }
        return hit
    }
}
