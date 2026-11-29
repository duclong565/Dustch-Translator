import Foundation
import FoundationModels

/// Which dictionary reading fits the sentence? ("Ich heiße Anna" → heißen, "die heiße Suppe" → heiß)
struct ContextGloss: Equatable {
    var lemma: String
    var meaning: String?      // short meaning in the target language (AI only)
    var byAI: Bool
    var index: Int? = nil     // which entry the AI picked (lemmas can repeat, e.g. Bank/Bank)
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

    // MARK: Meaning in this sentence — the bracket trick

    /// Translate the whole sentence with the word wrapped in [brackets]; translators keep the brackets around
    /// the matching words, so "im [Schloss] der Haustür" → "trong [ổ khóa] của cửa" tells us what it means *here*.
    /// Returns nil when the brackets get lost or the result doesn't look like a short gloss.
    static func meaningInSentence(word: String, sentence: String, target: TargetLang) async -> String? {
        let ns = sentence as NSString
        let pattern = "(?<![\\p{L}])" + NSRegularExpression.escapedPattern(for: word) + "(?![\\p{L}])"
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = re.firstMatch(in: sentence, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let marked = ns.replacingCharacters(in: m.range, with: "[" + ns.substring(with: m.range) + "]")
        guard let out = await Translator.shared.translate(marked, to: target.rawValue)?.text,
              let open = out.firstIndex(of: "["), let close = out[open...].firstIndex(of: "]") else { return nil }
        let gloss = out[out.index(after: open)..<close].trimmingCharacters(in: .whitespaces)
        guard !gloss.isEmpty, gloss.count <= 40, gloss.split(separator: " ").count <= 5,
              gloss.rangeOfCharacter(from: .letters) != nil else { return nil }
        // Untranslated German back is no gloss (English cognates like Bank → bank are fine).
        if target == .vi, gloss.lowercased() == word.lowercased() { return nil }
        return gloss.prefix(1).lowercased() + gloss.dropFirst()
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
