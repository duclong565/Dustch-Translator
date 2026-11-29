import Foundation

/// Everything we pull out of a German Wiktionary entry.
struct Idiom: Equatable {
    var title: String
    var note: String?   // inline explanation after "–", if Wiktionary gives one
}

struct WordInfo: Equatable {
    var lemma: String
    var queried: String
    var inflectionNotes: [String] = [] // e.g. ["1. Person Singular Präsens", …]
    var inflectionNote: String? { inflectionNotes.first }
    var partOfSpeech: String?        // German name, e.g. "Substantiv"
    var genders: [String] = []       // "m", "f", "n"
    var plural: String?
    var genitive: String?
    var ipa: String?
    var hyphenation: String?
    var verbForms: String?           // "geht · ging · ist gegangen"
    var adjectiveForms: String?      // "schöner · am schönsten"
    var meanings: [String] = []
    var examples: [String] = []
    var english: [String] = []
    var vietnamese: [String] = []
    var isProperNoun = false
    /// Redewendungen / Sprichwörter listed on the entry ("jemandem einen Bären aufbinden").
    var idioms: [Idiom] = []
    /// Compound split when the whole word has no entry: ["Krankenversicherung", "Karte"].
    var compoundParts: [String] = []

    var articles: [String] {
        genders.map { ["m": "der", "f": "die", "n": "das"][$0] ?? "" }.filter { !$0.isEmpty }
    }

    var isInflected: Bool { lemma.lowercased() != queried.lowercased() }

    var wiktionaryURL: URL? {
        URL(string: "https://de.wiktionary.org/wiki/" + (lemma.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? lemma))
    }
}

enum Wiktionary {
    struct LookupResult {
        var entries: [WordInfo]
        var networkFailed: Bool
    }

    private static let store = WikitextStore()

    /// Every dictionary reading of a word form, e.g. "heiße" → [heißen (Verb), heiß (Adjektiv)],
    /// "Gehen" → [das Gehen, gehen]. Pages are fetched in parallel and cached on disk.
    static func lookupAll(_ raw: String) async -> LookupResult {
        let word = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else { return LookupResult(entries: [], networkFailed: false) }
        if let cached = await store.result(for: word) { return LookupResult(entries: cached, networkFailed: false) }

        var titles = [word]
        let cap = word.prefix(1).uppercased() + word.dropFirst()
        let low = word.lowercased()
        for c in [cap, low] where !titles.contains(c) { titles.append(c) }

        // 1. All spellings in parallel.
        let pages = await fetchMany(titles)
        let networkFailed = pages.allSatisfy { if case .failed = $0 { return true }; return false }

        // 2. Collect lemma blocks and inflection links (in page order).
        enum Job { case lemma(WordInfo); case link(base: String, kind: String, notes: [String], ipa: String?, queried: String) }
        var jobs: [Job] = []
        let exactFound: Bool = { if case .page(let t) = pages[0], germanSection(t) != nil { return true }; return false }()
        for (n, (title, page)) in zip(titles, pages).enumerated() {
            guard case .page(let text) = page, let section = germanSection(text) else { continue }
            for block in blocks(of: section).prefix(6) {
                if isInflected(block) {
                    // Other spellings only add real entries (gehen for "Gehen"), not obscure inflections
                    // ("Heiße" → das Heiße) — unless the exact spelling has no page at all, or this is the
                    // lowercase spelling of a capitalised word: "Mach" at the start of a sentence is "mach" → machen.
                    let lowercaseOfCapitalised = title == low && word != low
                    if n > 0 && exactFound && !lowercaseOfCapitalised { continue }
                    let joined = block.joined(separator: "\n")
                    guard let base = firstMatch(#"\{\{Grundformverweis[^|]*\|([^}|]+)"#, in: joined) else { continue }
                    jobs.append(.link(base: base, kind: pos(of: block), notes: notes(block),
                                      ipa: firstMatch(#"\{\{Lautschrift\|([^}|]+)"#, in: joined), queried: title))
                } else {
                    jobs.append(.lemma(parse(block, title: title)))
                }
            }
        }

        // 3. Fetch all lemma pages the inflections point to, in parallel.
        var bases: [String] = []
        for j in jobs { if case .link(let b, _, _, _, _) = j, !bases.contains(b) { bases.append(b) } }
        let basePages = Dictionary(uniqueKeysWithValues: zip(bases, await fetchMany(bases)))

        var out: [WordInfo] = []
        for j in jobs {
            switch j {
            case .lemma(let info):
                out.append(info)
            case .link(let base, let kind, let notes, let ipa, let queried):
                guard case .page(let text)? = basePages[base], let baseSection = germanSection(text) else { continue }
                let lemmaBlocks = blocks(of: baseSection).filter { !isInflected($0) }
                guard let chosen = lemmaBlocks.first(where: { compatible(kind, pos(of: $0)) }) ?? lemmaBlocks.first else { continue }
                var info = parse(chosen, title: base)
                info.queried = queried
                info.inflectionNotes = notes
                if info.ipa == nil { info.ipa = ipa }
                out.append(info)
            }
        }

        // 4. Merge duplicates: inflection links to the same lemma, or the same page reached via two spellings.
        var merged: [WordInfo] = []
        for e in out {
            if let i = merged.firstIndex(where: { $0.lemma == e.lemma && $0.partOfSpeech == e.partOfSpeech &&
                                                  (!e.inflectionNotes.isEmpty || $0.meanings == e.meanings) }) {
                merged[i].inflectionNotes += e.inflectionNotes.filter { !merged[i].inflectionNotes.contains($0) }
            } else {
                merged.append(e)
            }
        }
        let result = Array(rank(merged, word: word).prefix(5))
        if !networkFailed { await store.setResult(result, for: word) }
        return LookupResult(entries: result, networkFailed: networkFailed && result.isEmpty)
    }

    // MARK: Ranking (no frequency list, so: cheap signals of "rare" vs "what a learner means")

    private static let properNouns: Set<String> = ["Nachname", "Vorname", "Familienname", "Toponym", "Eigenname", "Ortsname"]
    private static let technical = ["Physik", "Chemie", "Weinbau", "Geologie", "Technik", "Fachsprache", "fachsprachlich",
                                    "Medizin", "Biologie", "Botanik", "Zoologie", "Bergbau", "Jägersprache", "Seemannssprache",
                                    "Mathematik", "Astronomie", "Militär", "Heraldik", "Informatik", "Linguistik",
                                    "veraltet", "selten", "kurz für", "Abkürzung"]

    static func rank(_ entries: [WordInfo], word: String) -> [WordInfo] {
        func proper(_ e: WordInfo) -> Bool { e.isProperNoun || properNouns.contains(e.partOfSpeech ?? "") }
        let hasCommon = entries.contains { !proper($0) }
        let list = hasCommon ? entries.filter { !proper($0) } : entries
        func score(_ e: WordInfo, _ i: Int) -> Int {
            var s = -i // page order breaks ties
            let notes = e.inflectionNotes
            if !notes.isEmpty, notes.allSatisfy({ $0.contains("Imperativ") }) { s -= 6 } // haus → hausen
            if !notes.isEmpty, notes.allSatisfy({ $0.hasPrefix("Genitiv") }) { s -= 6 }  // Haus → Hau
            if notes.contains(where: { $0.contains("Komparativ") || $0.contains("Superlativ") }) { s += 6 } // besser → gut
            if let m = e.meanings.first, m.hasPrefix("("), let close = m.firstIndex(of: ")"),
               technical.contains(where: { m[..<close].contains($0) }) { s -= 5 } // Mach (Physik)
            return s
        }
        return list.enumerated().map { ($0.element, score($0.element, $0.offset)) }
            .sorted { $0.1 > $1.1 }.map(\.0)
    }

    /// "Krankenversicherungskarte" has no page → find the longest known noun at the end ("Karte")
    /// and the known word before it ("Krankenversicherung", dropping the linking -s-).
    static func splitCompound(_ word: String) async -> WordInfo? {
        guard word.count >= 8, !word.contains(" "), word.first?.isUppercase == true else { return nil }
        let chars = Array(word)
        var heads: [String] = []
        for len in stride(from: chars.count - 3, through: 3, by: -1) {
            let suf = String(chars[(chars.count - len)...])
            heads.append(suf.prefix(1).uppercased() + suf.dropFirst())
        }
        heads = Array(heads.prefix(26)) // all plausible heads; fetched in parallel, cached on disk afterwards
        for (h, page) in zip(heads, await fetchMany(heads)) {
            guard case .page(let text) = page, let sec = germanSection(text),
                  let block = blocks(of: sec).first(where: { !isInflected($0) && pos(of: $0) == "Substantiv" }) else { continue }
            let head = parse(block, title: h)
            let rawPrefix = String(word.dropLast(h.count))
            // Linking elements: Versicherung·s·karte, Straße·n·bahn, Kind·er·garten
            var options = [rawPrefix]
            for fuge in ["s", "es", "n", "en", "er", "e"] where rawPrefix.hasSuffix(fuge) && rawPrefix.count > fuge.count + 2 {
                options.append(String(rawPrefix.dropLast(fuge.count)))
            }
            let prefixPages = await fetchMany(options)
            let known = zip(options, prefixPages).first { if case .page(let t) = $0.1, germanSection(t) != nil { return true }; return false }?.0
            var info = WordInfo(lemma: word, queried: word)
            info.partOfSpeech = "Substantiv"
            info.genders = head.genders
            if let pl = head.plural { info.plural = rawPrefix + pl.lowercased() }
            info.compoundParts = [known ?? rawPrefix, head.lemma]
            info.meanings = head.meanings.prefix(2).map { "\(head.lemma): \($0)" }
            return info
        }
        return nil
    }

    /// First meaning of an idiom's own page ("jemanden anlügen, täuschen").
    static func idiomMeaning(_ title: String) async -> String? {
        guard case .page(let text) = await store.page(title), let sec = germanSection(text),
              let block = blocks(of: sec).first else { return nil }
        return parse(block, title: title).meanings.first
    }

    /// First reading only (debug CLI).
    static func lookup(_ raw: String) async -> WordInfo? { await lookupAll(raw).entries.first }

    private static func fetchMany(_ titles: [String]) async -> [WikitextStore.Page] {
        await withTaskGroup(of: (Int, WikitextStore.Page).self) { group in
            for (i, t) in titles.enumerated() { group.addTask { (i, await store.page(t)) } }
            var out = Array(repeating: WikitextStore.Page.missing, count: titles.count)
            for await (i, p) in group { out[i] = p }
            return out
        }
    }

    // MARK: Parsing

    /// Returns the `== X ({{Sprache|Deutsch}}) ==` section.
    static func germanSection(_ text: String) -> String? {
        let lines = text.components(separatedBy: "\n")
        guard let start = lines.firstIndex(where: { $0.hasPrefix("== ") && $0.contains("{{Sprache|Deutsch}}") }) else { return nil }
        var out: [String] = []
        for line in lines[(start + 1)...] {
            if line.hasPrefix("== ") { break }
            out.append(line)
        }
        return out.joined(separator: "\n")
    }

    // MARK: Blocks (=== {{Wortart|…}} ===)

    static func blocks(of section: String) -> [[String]] {
        var blocks: [[String]] = []
        for line in section.components(separatedBy: "\n") {
            if line.hasPrefix("=== ") && line.contains("Wortart") { blocks.append([line]) }
            else if !blocks.isEmpty { blocks[blocks.count - 1].append(line) }
        }
        return blocks
    }

    private static let inflectedKinds = ["Konjugierte Form", "Deklinierte Form", "Komparativ", "Superlativ", "Partizip I", "Partizip II"]

    private static func isInflected(_ b: [String]) -> Bool {
        b.contains { $0.contains("{{Grundformverweis") } || inflectedKinds.contains { b[0].contains("Wortart|\($0)") }
    }

    private static func pos(of b: [String]) -> String {
        firstMatch(#"\{\{Wortart\|([^|}]+)"#, in: b[0]) ?? ""
    }

    /// Does a lemma block of part-of-speech `pos` fit an inflection of `kind`?
    private static func compatible(_ kind: String, _ pos: String) -> Bool {
        let verbs = ["Verb", "Hilfsverb", "Modalverb"]
        switch kind {
        case "Konjugierte Form", "Partizip I", "Partizip II": return verbs.contains(pos)
        case "Komparativ", "Superlativ": return pos == "Adjektiv" || pos == "Adverb"
        case "Deklinierte Form": return !verbs.contains(pos)
        default: return true
        }
    }

    /// "Grammatische Merkmale", shortened: "1. Person Singular Präsens".
    private static func notes(_ b: [String]) -> [String] {
        var out: [String] = []
        for line in subsection("Grammatische Merkmale", in: b, bullet: "*") {
            let n = clean(line.replacingOccurrences(of: "*", with: ""))
                .replacingOccurrences(of: "Indikativ ", with: "")
                .replacingOccurrences(of: "Aktiv ", with: "")
                .replacingOccurrences(of: #"\s*des (Verbs|Substantivs|Adjektivs|Pronomens|Artikels|Numerales)\b.*$"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            let plain = simplifyNote(n)
            if !plain.isEmpty, !out.contains(plain) { out.append(plain) }
        }
        return out
    }

    /// Leading "(Geologie, veraltet)" of a meaning, as plain text.
    private static func splitLabelsText(_ m: String) -> String {
        guard m.hasPrefix("("), let close = m.firstIndex(of: ")") else { return "" }
        return String(m[..<close])
    }

    /// "Genitiv Singular Maskulinum der starken Flexion des Positivs" → "Genitiv Singular Maskulinum",
    /// "Prädikative und adverbielle Form des Komparativs" → "Komparativ".
    static func simplifyNote(_ n: String) -> String {
        if n.contains("Komparativ") { return "Komparativ" }
        if n.contains("Superlativ") { return "Superlativ" }
        return n
            .replacingOccurrences(of: #"\s*der (starken|schwachen|gemischten) (Flexion|Deklination).*$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s*des Positivs.*$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s*\([^)]*\)\s*$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    /// Parse one lemma block.
    static func parse(_ block: [String], title: String) -> WordInfo {
        var info = WordInfo(lemma: title, queried: title)
        let header = block[0]
        info.partOfSpeech = firstMatch(#"\{\{Wortart\|([^|}]+)"#, in: header)
        // "Substantiv, {{mf}}, {{Wortart|Nachname}}" → a surname, not a noun a learner wants.
        info.isProperNoun = properNouns.contains { header.contains("Wortart|\($0)") }

        // Genders from header ({{m}}, {{f}}, {{n}})
        for g in ["m", "f", "n"] where header.contains("{{\(g)}}") { info.genders.append(g) }

        // Overview template (Deutsch Substantiv/Verb/Adjektiv Übersicht)
        let ov = overview(block)
        for key in ["Genus", "Genus 1", "Genus 2", "Genus 3"] {
            if let g = ov[key], ["m", "f", "n"].contains(g), !info.genders.contains(g) { info.genders.append(g) }
        }
        info.plural = ov["Nominativ Plural"] ?? ov["Nominativ Plural 1"]
        if info.plural == "—" || info.plural == "-" { info.plural = nil }
        info.genitive = ov["Genitiv Singular"] ?? ov["Genitiv Singular 1"]

        if let praet = ov["Präteritum_ich"], let p2 = ov["Partizip II"] {
            let aux = (ov["Hilfsverb"] ?? ov["Hilfsverb1"] ?? "haben") == "sein" ? "ist" : "hat"
            let er = ov["Präsens_er, sie, es"]
            info.verbForms = [er, praet, "\(aux) \(p2)"].compactMap { $0 }.joined(separator: " · ")
        }
        if let k = ov["Komparativ"], let s = ov["Superlativ"], k != "—" {
            info.adjectiveForms = "\(k) · am \(s)"
        }

        info.ipa = firstMatch(#"\{\{Lautschrift\|([^}|]+)"#, in: block.joined(separator: "\n"))
        if let h = subsection("Worttrennung", in: block).first {
            let firstPart = clean(h).components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces)
            if let fp = firstPart, fp.contains("·") { info.hyphenation = fp }
        }

        // Everyday senses first: sensitive, technical and archaic ones move to the end (heiß, Bank, Morgen).
        let sensitive = ["sexuell", "geil", "paarungsbereit", "Geschlechtsverkehr", "vulgär", "derb", "obszön"]
        func learnerPenalty(_ m: String) -> Int {
            var p = 0
            if sensitive.contains(where: { m.localizedCaseInsensitiveContains($0) }) { p += 3 }
            let labels = splitLabelsText(m)
            if technical.contains(where: { labels.contains($0) }) { p += 2 }
            return p
        }
        let all = subsection("Bedeutungen", in: block)
            .filter { !$0.hasPrefix("::") }
            .map { clean(stripNumber($0)) }
            // Regional preamble "Deutschland sonst Südafrika (KwaZulu-Natal): …" → just the meaning.
            .map { $0.replacingOccurrences(of: #"^[^:]{0,60}\b(Deutschland|Österreich|Schweiz|Südafrika|sonst)\b[^:]{0,40}:\s*"#,
                                            with: "", options: .regularExpression) }
            .map { $0.replacingOccurrences(of: #"^[\s),;:.]+"#, with: "", options: .regularExpression) }
            .filter { !$0.isEmpty }
        // Keep Wiktionary's order (re-sorting by labels pushed "pine tree" and "lock" down);
        // only sensitive senses are dropped, when at least two everyday ones remain.
        var ordered = all
        let everyday = all.filter { learnerPenalty($0) < 3 }
        if everyday.count >= 2 { ordered = everyday }
        info.meanings = Array(ordered.prefix(5))

        for section in ["Redewendungen", "Sprichwörter"] {
            for line in subsection(section, in: block) {
                guard let title = firstMatch(#"\[\[([^\]|]+)"#, in: line) else { continue }
                var note: String?
                if let dash = line.range(of: " – ") { note = clean(String(line[dash.upperBound...])) }
                info.idioms.append(Idiom(title: clean(title), note: note?.isEmpty == true ? nil : note))
            }
        }

        // Prefer examples for meanings [1]/[2] so they match what's shown first.
        let exampleLines = subsection("Beispiele", in: block)
        let early = exampleLines.filter { $0.range(of: #"^:+\s*\[(1|2)[\]a-z,–-]"#, options: .regularExpression) != nil }
        func tidy(_ lines: [String]) -> [String] {
            lines.map { clean(stripNumber($0)) }.filter { !$0.isEmpty && $0.count <= 140 }.sorted { $0.count < $1.count }
        }
        var ex = tidy(early)
        for e in tidy(exampleLines) where !ex.contains(e) { ex.append(e) }
        info.examples = Array(ex.prefix(3))

        info.english = translations("en", in: block)
        info.vietnamese = translations("vi", in: block)
        return info
    }

    private static func overview(_ block: [String]) -> [String: String] {
        guard let start = block.firstIndex(where: { $0.hasPrefix("{{Deutsch ") && $0.contains("Übersicht") }) else { return [:] }
        var dict: [String: String] = [:]
        for line in block[(start + 1)...] {
            if line.hasPrefix("}}") { break }
            guard line.hasPrefix("|"), let eq = line.firstIndex(of: "=") else { continue }
            let key = String(line[line.index(after: line.startIndex)..<eq]).trimmingCharacters(in: .whitespaces)
            let value = clean(String(line[line.index(after: eq)...]))
            if dict[key] == nil, !value.isEmpty { dict[key] = value }
        }
        return dict
    }

    /// Lines belonging to `{{Name}}` up to the next non-indented line.
    private static func subsection(_ name: String, in block: [String], bullet: String = ":") -> [String] {
        guard let i = block.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "{{\(name)}}" }) else { return [] }
        var out: [String] = []
        for line in block[(i + 1)...] {
            if line.trimmingCharacters(in: .whitespaces).isEmpty { if out.isEmpty { continue } else { break } }
            guard line.hasPrefix(":") || line.hasPrefix("*") else { break }
            if line.hasPrefix(bullet) { out.append(line) }
        }
        return out
    }

    private static func translations(_ lang: String, in block: [String]) -> [String] {
        var words: [String] = []
        for line in block where line.hasPrefix("*{{\(lang)}}:") {
            for w in allMatches(#"\{\{Ü\|\#(lang)\|([^}|]+)"#, in: line) {
                let cw = clean(w)
                if !cw.isEmpty && !words.contains(cw) { words.append(cw) }
            }
        }
        return Array(words.prefix(4))
    }

    private static func stripNumber(_ line: String) -> String {
        line.replacingOccurrences(of: #"^:+\s*(\[[^\]]*\])?\s*"#, with: "", options: .regularExpression)
    }

    /// Turn wikitext into readable plain text.
    static func clean(_ s: String) -> String {
        var t = s
        t = t.replacingOccurrences(of: #"<ref[^>]*/>"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"<ref[^>]*>.*?</ref>"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"<ref[^>]*>.*$"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        // {{K|ugs.|…}} → (ugs.)
        t = replace(#"\{\{K\|([^}]*)\}\}"#, in: t) { groups in
            let inner = groups[1].replacingOccurrences(of: #"\[\[(?:[^\]|]*\|)?([^\]]*)\]\]"#, with: "$1", options: .regularExpression)
            let all = inner.split(separator: "|").map {
                $0.replacingOccurrences(of: "[[", with: "").replacingOccurrences(of: "]]", with: "")
            }
            var parts = all.filter { !$0.contains("=") }
            // Named params: ft= is free text; Prä=/Kas= mean "+ preposition + case".
            let named = Dictionary(all.compactMap { p -> (String, String)? in
                guard let eq = p.firstIndex(of: "=") else { return nil }
                return (String(p[..<eq]), String(p[p.index(after: eq)...]))
            }, uniquingKeysWith: { a, _ in a })
            if let ft = named["ft"], !ft.isEmpty { parts.append(ft) }
            else if let pr = named["Prä"], let kas = named["Kas"] { parts.append("\(pr) + \(kas)") }
            return parts.isEmpty ? "" : "(" + parts.joined(separator: ", ") + ")"
        }
        t = replace(#"\{\{Ü\|[^|}]*\|([^}|]*)[^}]*\}\}"#, in: t) { $0[1] }
        for _ in 0..<3 {
            t = t.replacingOccurrences(of: #"\{\{[^{}]*\}\}"#, with: "", options: .regularExpression)
        }
        t = t.replacingOccurrences(of: #"\[\[(?:[^\]|]*\|)?([^\]]*)\]\]"#, with: "$1", options: .regularExpression)
        t = t.replacingOccurrences(of: "[[", with: "").replacingOccurrences(of: "]]", with: "")
        t = t.replacingOccurrences(of: "'''", with: "")
        t = t.replacingOccurrences(of: "''", with: "")
        t = t.replacingOccurrences(of: "&nbsp;", with: " ")
        t = t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\s+([,.;:])"#, with: "$1", options: .regularExpression)
        t = t.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ",;:")))
        return t
    }

    // MARK: Regex helpers

    private static func firstMatch(_ pattern: String, in s: String) -> String? {
        allMatches(pattern, in: s).first?.trimmingCharacters(in: .whitespaces)
    }

    private static func allMatches(_ pattern: String, in s: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            m.numberOfRanges > 1 && m.range(at: 1).location != NSNotFound ? ns.substring(with: m.range(at: 1)) : nil
        }
    }

    private static func replace(_ pattern: String, in s: String, with transform: ([String]) -> String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return s }
        let ns = s as NSString
        var result = ""
        var last = 0
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            result += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let groups = (0..<m.numberOfRanges).map { i -> String in
                let r = m.range(at: i)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
            result += transform(groups)
            last = m.range.location + m.range.length
        }
        result += ns.substring(from: last)
        return result
    }
}

extension WordInfo {
    static func posLabel(_ pos: String?, target: TargetLang) -> String? {
        guard let pos else { return nil }
        let vi: [String: String] = [
            "Substantiv": "Danh từ", "Verb": "Động từ", "Adjektiv": "Tính từ", "Adverb": "Trạng từ",
            "Präposition": "Giới từ", "Konjunktion": "Liên từ", "Subjunktion": "Liên từ phụ",
            "Personalpronomen": "Đại từ nhân xưng", "Pronomen": "Đại từ", "Possessivpronomen": "Đại từ sở hữu",
            "Artikel": "Mạo từ", "Bestimmter Artikel": "Mạo từ xác định", "Interjektion": "Thán từ",
            "Numerale": "Số từ", "Kardinalzahl": "Số đếm", "Partikel": "Tiểu từ", "Hilfsverb": "Trợ động từ",
            "Modalverb": "Động từ khuyết thiếu", "Eigenname": "Tên riêng", "Toponym": "Địa danh",
            "Abkürzung": "Viết tắt", "Redewendung": "Thành ngữ", "Grußformel": "Lời chào",
        ]
        let en: [String: String] = [
            "Substantiv": "Noun", "Verb": "Verb", "Adjektiv": "Adjective", "Adverb": "Adverb",
            "Präposition": "Preposition", "Konjunktion": "Conjunction", "Pronomen": "Pronoun",
            "Personalpronomen": "Personal pronoun", "Artikel": "Article", "Interjektion": "Interjection",
            "Numerale": "Numeral", "Partikel": "Particle", "Modalverb": "Modal verb", "Eigenname": "Proper noun",
            "Possessivpronomen": "Possessive pronoun", "Subjunktion": "Subordinating conjunction", "Hilfsverb": "Auxiliary verb",
            "Bestimmter Artikel": "Definite article", "Kardinalzahl": "Number", "Toponym": "Place name", "Abkürzung": "Abbreviation",
            "Redewendung": "Idiom", "Grußformel": "Greeting", "Reflexivpronomen": "Reflexive pronoun", "Demonstrativpronomen": "Demonstrative",
            "Relativpronomen": "Relative pronoun", "Interrogativpronomen": "Question word", "Indefinitpronomen": "Indefinite pronoun",
        ]
        return (target == .vi ? vi[pos] : en[pos]) ?? pos
    }
}

extension WordInfo {
    /// "(trans., geh.) jemanden …" → (["trans.", "geh."], "jemanden …")
    static func splitLabels(_ meaning: String) -> (labels: [String], text: String) {
        guard meaning.hasPrefix("("), let close = meaning.firstIndex(of: ")") else { return ([], meaning) }
        let inner = meaning[meaning.index(after: meaning.startIndex)..<close]
        let rest = meaning[meaning.index(after: close)...].trimmingCharacters(in: .whitespaces)
        guard !rest.isEmpty else { return ([], meaning) }
        let labels = inner.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return (labels, rest)
    }

    /// Wiktionary usage labels in the reader's language.
    static func labelName(_ l: String, target: TargetLang) -> String {
        let map: [String: (vi: String, en: String)] = [
            "trans.": ("ngoại động từ", "transitive"), "transitiv": ("ngoại động từ", "transitive"),
            "intrans.": ("nội động từ", "intransitive"), "intransitiv": ("nội động từ", "intransitive"),
            "refl.": ("phản thân", "reflexive"), "reflexiv": ("phản thân", "reflexive"),
            "ugs.": ("khẩu ngữ", "colloquial"), "umgangssprachlich": ("khẩu ngữ", "colloquial"),
            "geh.": ("trang trọng", "formal"), "gehoben": ("trang trọng", "formal"),
            "veraltend": ("ít dùng", "dated"), "veraltet": ("cổ", "obsolete"),
            "dialektal": ("phương ngữ", "dialect"), "regional": ("vùng miền", "regional"),
            "salopp": ("suồng sã", "slang"), "derb": ("thô tục", "vulgar"), "vulgär": ("thô tục", "vulgar"),
            "abwertend": ("miệt thị", "pejorative"), "scherzhaft": ("đùa", "humorous"),
            "übertragen": ("nghĩa bóng", "figurative"), "figurativ": ("nghĩa bóng", "figurative"),
            "fachsprachlich": ("chuyên ngành", "technical"), "Finanzwesen": ("tài chính", "finance"),
            "Recht": ("luật", "law"), "Medizin": ("y học", "medicine"), "Sport": ("thể thao", "sports"),
            "österr.": ("Áo", "Austria"), "österreichisch": ("Áo", "Austria"),
            "schweiz.": ("Thụy Sĩ", "Switzerland"), "schweizerisch": ("Thụy Sĩ", "Switzerland"),
            "süddt.": ("Nam Đức", "S. Germany"), "norddt.": ("Bắc Đức", "N. Germany"),
            "allgemein": ("chung", "general"), "Plural": ("số nhiều", "plural"), "selten": ("hiếm", "rare"),
            "unpersönlich": ("vô nhân xưng", "impersonal"), "Hilfsverb": ("trợ động từ", "auxiliary"),
            "veraltete Bedeutung": ("nghĩa cổ", "archaic"),
            "Physik": ("vật lý", "physics"), "Chemie": ("hoá học", "chemistry"), "kurz für": ("viết tắt", "short for"),
            "Weinbau": ("làm rượu vang", "winemaking"), "Geologie": ("địa chất", "geology"), "Technik": ("kỹ thuật", "technology"),
            "Biologie": ("sinh học", "biology"), "Botanik": ("thực vật", "botany"), "Zoologie": ("động vật", "zoology"),
            "Mathematik": ("toán", "maths"), "Musik": ("âm nhạc", "music"), "Militär": ("quân sự", "military"),
            "Religion": ("tôn giáo", "religion"), "Wirtschaft": ("kinh tế", "economics"), "Politik": ("chính trị", "politics"),
            "Gastronomie": ("ẩm thực", "food"), "Informatik": ("tin học", "computing"), "Seefahrt": ("hàng hải", "nautical"),
            "Jägersprache": ("thợ săn", "hunting"), "Bergbau": ("khai mỏ", "mining"), "Astronomie": ("thiên văn", "astronomy"),
            "Kindersprache": ("trẻ em", "child speech"), "Jugendsprache": ("giới trẻ", "youth slang"),
            "landschaftlich": ("vùng miền", "regional"), "süddeutsch": ("Nam Đức", "S. German"), "norddeutsch": ("Bắc Đức", "N. German"),
            "Singular": ("số ít", "singular"), "kein Plural": ("không có số nhiều", "no plural"), "meist": ("thường", "usually"),
            "auch": ("cũng", "also"), "mit Dativ": ("+ Dativ", "+ dative"), "mit Akkusativ": ("+ Akkusativ", "+ accusative"),
            "sein": ("Perfekt với sein", "perfect with sein"), "haben": ("Perfekt với haben", "perfect with haben"),
            "Deutschland": ("Đức", "Germany"), "Österreich": ("Áo", "Austria"), "Schweiz": ("Thụy Sĩ", "Switzerland"),
        ]
        guard let m = map[l] else { return l }
        return target == .vi ? m.vi : m.en
    }

    /// "zu + Dativ", "jemanden etwas heißen", "mit Akkusativ": grammar patterns a learner must see in German.
    static func isGermanPattern(_ l: String) -> Bool {
        l.contains("+") || ["jemand", "etwas", "sich ", "Dativ", "Akkusativ", "Genitiv", "Nominativ"].contains { l.contains($0) }
            || l.split(separator: " ").count >= 3
    }

    /// Unknown short abbreviations ("Bedva.") and long junk mean nothing to a learner — hide them.
    static func showLabel(_ l: String) -> Bool {
        if labelName(l, target: .vi) != l { return true }
        if l.hasSuffix(".") && l.count <= 8 { return false }
        return l.count <= 24
    }
}

extension WordInfo {
    /// "1. Person Singular Präsens" → "ngôi 1 số ít · hiện tại" (or English).
    static func grammarNote(_ note: String, target: TargetLang) -> String {
        let vi = target == .vi
        var t = note.replacingOccurrences(of: #"(\d)\. Person"#, with: vi ? "ngôi $1" : "$1st person", options: .regularExpression)
        if !vi {
            t = t.replacingOccurrences(of: "1st person", with: "1st person")
                .replacingOccurrences(of: "2st person", with: "2nd person")
                .replacingOccurrences(of: "3st person", with: "3rd person")
        }
        let terms: [(String, String, String)] = [
            ("Konjunktiv Präteritum", "giả định II", "subjunctive II"), ("Konjunktiv Präsens", "giả định I", "subjunctive I"),
            ("Maskulinum", "giống đực", "masculine"), ("Femininum", "giống cái", "feminine"),
            ("der Nebensatzkonjugation", "(mệnh đề phụ)", "(subordinate clause)"),
            ("Partizip Perfekt", "phân từ II", "past participle"), (" von ", " của ", " of "),
            ("Konjunktiv II", "giả định II", "subjunctive II"), ("Konjunktiv I", "giả định I", "subjunctive I"),
            ("Partizip II", "phân từ II", "past participle"), ("Partizip I", "phân từ I", "present participle"),
            ("Singular", "số ít", "singular"), ("Plural", "số nhiều", "plural"),
            ("Präsens", "hiện tại", "present"), ("Präteritum", "quá khứ", "past"), ("Perfekt", "hoàn thành", "perfect"),
            ("Imperativ", "mệnh lệnh", "imperative"), ("Infinitiv", "nguyên mẫu", "infinitive"),
            ("Nominativ", "chủ cách", "nominative"), ("Akkusativ", "đối cách", "accusative"),
            ("Dativ", "tặng cách", "dative"), ("Genitiv", "sở hữu cách", "genitive"),
            ("Maskulin", "giống đực", "masculine"), ("Feminin", "giống cái", "feminine"), ("Neutrum", "giống trung", "neuter"),
            ("aller Genera", "mọi giống", "all genders"), ("Komparativ", "so sánh hơn", "comparative"),
            ("Superlativ", "so sánh nhất", "superlative"), ("Positiv", "nguyên cấp", "positive"),
            ("trennbares Verb", "động từ tách", "separable verb"),
        ]
        for (de, v, e) in terms { t = t.replacingOccurrences(of: de, with: vi ? v : e) }
        return t
    }
}

/// Wikitext cache: memory + ~/Library/Caches/Vorleser/wiki (14 days), so repeat lookups are instant and work offline.
actor WikitextStore {
    enum Page { case page(String), missing, failed }

    private var memory: [String: Page] = [:]
    private var results: [String: [WordInfo]] = [:]
    private let dir: URL = {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Vorleser/wiki", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    private let ttl: TimeInterval = 14 * 24 * 3600

    func result(for word: String) -> [WordInfo]? { results[word] }
    func setResult(_ r: [WordInfo], for word: String) {
        if results.count > 300 { results.removeAll() }
        results[word] = r
    }

    func page(_ title: String) async -> Page {
        if let m = memory[title] { return m }
        let file = dir.appendingPathComponent(Data(title.utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_") + ".txt")
        if let attrs = try? FileManager.default.attributesOfItem(atPath: file.path),
           let date = attrs[.modificationDate] as? Date, Date().timeIntervalSince(date) < ttl,
           let text = try? String(contentsOf: file, encoding: .utf8) {
            let p: Page = text.isEmpty ? .missing : .page(text)
            memory[title] = p
            return p
        }
        let p = await Self.download(title)
        switch p {
        case .page(let text): try? text.write(to: file, atomically: true, encoding: .utf8)
        case .missing: try? "".write(to: file, atomically: true, encoding: .utf8)
        case .failed: return p // don't cache network errors
        }
        if memory.count > 400 { memory.removeAll() }
        memory[title] = p
        return p
    }

    private static func download(_ title: String) async -> Page {
        var c = URLComponents(string: "https://de.wiktionary.org/w/api.php")!
        c.queryItems = [
            .init(name: "action", value: "parse"),
            .init(name: "page", value: title),
            .init(name: "prop", value: "wikitext"),
            .init(name: "format", value: "json"),
            .init(name: "formatversion", value: "2"),
            .init(name: "redirects", value: "1"),
        ]
        guard let url = c.url else { return .missing }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("Vorleser/1.0 (macOS German reading helper)", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: req) else { return .failed }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return .failed }
        guard let parse = json["parse"] as? [String: Any], let wikitext = parse["wikitext"] as? String else {
            return .missing // {"error": {"code": "missingtitle"}}
        }
        return .page(wikitext)
    }
}
