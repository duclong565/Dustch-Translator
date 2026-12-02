import Foundation

// Shared with the iPhone app (ios/): keep this file free of AppKit/UIKit.

struct PackWord: Codable, Identifiable, Equatable {
    var word: String
    var article: String?
    var plural: String?
    var type: String
    var meaning_vi: String
    var example_de: String
    var example_vi: String
    var plural_only: Bool?
    var id: String { VocabStore.key(word) }
}

struct PackTopic: Codable, Identifiable {
    var level: String
    var topic: String
    var topic_vi: String
    var words: [PackWord]
    var id: String { level + "/" + topic }
}

/// "Kho từ": the built-in A1–C1 word lists. They stay out of the notebook; a couple of words a day move over.
final class PackStore: ObservableObject {
    static let shared = PackStore()
    static let levels = ["A1", "A2", "B1", "B2", "C1"]
    static let perDayRange = 1...50
    /// Don't pile new words on top of an unreviewed backlog: three days' worth, at least 10.
    var maxWaiting: Int { max(10, perDay * 3) }
    var isWaiting: Bool { daily && VocabStore.shared.dueCount >= maxWaiting }

    private let d = UserDefaults.standard
    @Published var level: String { didSet { if VocabStore.persist { d.set(level, forKey: "packLevel"); changed() } } }
    @Published var perDay: Int { didSet { if VocabStore.persist { d.set(perDay, forKey: "packPerDay"); changed() } } }
    @Published var daily: Bool { didSet { if VocabStore.persist { d.set(daily, forKey: "packDaily"); changed() } } }
    @Published private(set) var skippedTopics: Set<String>
    @Published private(set) var known: Set<String>
    private var cache: [String: [PackTopic]] = [:]

    private init() {
        level = d.string(forKey: "packLevel") ?? "A1"
        perDay = min(max(d.object(forKey: "packPerDay") as? Int ?? 5, Self.perDayRange.lowerBound), Self.perDayRange.upperBound)
        daily = d.object(forKey: "packDaily") as? Bool ?? true
        skippedTopics = Set(d.stringArray(forKey: "packSkippedTopics") ?? [])
        known = Set(d.stringArray(forKey: "packKnown") ?? [])
    }

    func topics(_ level: String) -> [PackTopic] {
        if let c = cache[level] { return c }
        let dirs = [Bundle.main.resourceURL, URL(fileURLWithPath: FileManager.default.currentDirectoryPath + "/Resources")]
        for dir in dirs.compactMap({ $0 }) {
            guard let data = try? Data(contentsOf: dir.appendingPathComponent("Packs/\(level).json")) else { continue }
            do {
                let list = try JSONDecoder().decode([PackTopic].self, from: data)
                cache[level] = list
                return list
            } catch { vlog.error("packs: \(level, privacy: .public) unreadable: \(error.localizedDescription, privacy: .public)") }
        }
        return []
    }

    // MARK: State of a word

    func isKnown(_ w: PackWord) -> Bool { known.contains(w.id) }
    func isOn(_ t: PackTopic) -> Bool { !skippedTopics.contains(t.id) }
    func learned(_ t: PackTopic) -> Int { t.words.filter { isKnown($0) || VocabStore.shared.contains($0.word) }.count }

    func setTopic(_ t: PackTopic, on: Bool) {
        if on { skippedTopics.remove(t.id) } else { skippedTopics.insert(t.id) }
        d.set(Array(skippedTopics), forKey: "packSkippedTopics")
        changed()
    }

    func toggleKnown(_ w: PackWord) {
        if known.remove(w.id) == nil { known.insert(w.id) }
        d.set(Array(known), forKey: "packKnown")
        changed()
    }

    /// "Biết rồi" on a review card: leaves the notebook, and another word may take today's place.
    func markKnown(_ w: SavedWord) {
        known.insert(VocabStore.key(w.word))
        d.set(Array(known), forKey: "packKnown")
        if d.string(forKey: "packDay") == Self.today, Calendar.current.isDateInToday(w.date) { d.set(max(0, d.integer(forKey: "packAdded") - 1), forKey: "packAdded") }
        VocabStore.shared.remove(w)
        changed()
    }

    func learn(_ w: PackWord, in t: PackTopic) {
        guard !VocabStore.shared.contains(w.word) else { return }
        VocabStore.shared.add([Self.saved(w, t)])
        changed()
    }

    // MARK: Daily words

    private static var today: String { VocabStore.dayKey }

    static func saved(_ w: PackWord, _ t: PackTopic) -> SavedWord {
        SavedWord(word: w.word, article: w.article, translation: w.meaning_vi, plural: w.plural, example: w.example_de,
                  exampleTranslation: w.example_vi, source: "\(t.level) · \(t.topic_vi)", pluralOnly: w.plural_only)
    }

    /// Next words: one from each topic in turn, so a day isn't all furniture.
    func upcoming(_ n: Int) -> [SavedWord] {
        let queues = topics(level).filter(isOn).map { t in
            (t, learned(t), t.words.filter { !isKnown($0) && !VocabStore.shared.contains($0.word) })
        }
        .filter { !$0.2.isEmpty }
        // Topics with the fewest learned words first; stable for equal counts.
        .enumerated().sorted { ($0.element.1, $0.offset) < ($1.element.1, $1.offset) }.map(\.element)
        var out: [SavedWord] = []
        var i = 0
        while out.count < n, queues.contains(where: { i < $0.2.count }) {
            for q in queues where i < q.2.count && out.count < n { out.append(Self.saved(q.2[i], q.0)) }
            i += 1
        }
        return out
    }

    /// Moves today's new words into the notebook. Words the user saved today count first.
    func refill() {
        if daily {
            if d.string(forKey: "packDay") != Self.today { d.set(Self.today, forKey: "packDay"); d.set(0, forKey: "packAdded") }
            let added = d.integer(forKey: "packAdded")
            let own = VocabStore.shared.words.filter { $0.source == nil && Calendar.current.isDateInToday($0.date) }.count
            let room = min(perDay - added - own, maxWaiting - VocabStore.shared.dueCount)
            if room > 0 {
                let new = upcoming(room)
                if !new.isEmpty {
                    d.set(added + new.count, forKey: "packAdded")
                    VocabStore.shared.add(new)
                    vlog.notice("packs: added \(new.count, privacy: .public) new words from \(self.level, privacy: .public)")
                }
            }
        }
        // The widget rotates through the day's words: at least 5, at most 20.
        let count = min(max(5, perDay), 20)
        VocabStore.shared.writePreview(daily ? upcoming(count) : [], count: daily ? count : 5)
    }

    private func changed() {
        objectWillChange.send()
        refill()
    }
}
