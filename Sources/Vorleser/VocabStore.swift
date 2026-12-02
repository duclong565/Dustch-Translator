import Foundation
import WidgetKit

// Shared with the iPhone app (ios/): keep this file free of AppKit/UIKit.

struct SavedWord: Codable, Identifiable, Equatable {
    var id = UUID()
    var word: String
    var article: String?
    var translation: String
    var ipa: String?
    var plural: String?
    var example: String?
    /// The sentence the word was met in — recall is much better with the original context.
    var sentence: String?
    /// Words from the built-in lists: the example's translation, where it came from, plural-only (die Eltern).
    var exampleTranslation: String?
    var source: String?
    var pluralOnly: Bool?
    var date = Date()
    /// Leitner box (0 = new/forgotten) and next review date — optional so older word lists still load.
    var box: Int?
    var due: Date?

    var isDue: Bool { (due ?? .distantPast) <= Date() }

    var display: String { [article, word].compactMap { $0 }.joined(separator: " ") }
}

/// "Sổ từ" – the little vocabulary notebook, saved as JSON in Application Support.
final class VocabStore: ObservableObject {
    static let shared = VocabStore()
    @Published private(set) var words: [SavedWord] = []

    /// Debug renders never write settings.
    static var persist = true

    /// Where the notebook lives; the widgets read the same folder (WidgetData.folder).
    static let folder: URL = {
        #if os(iOS)
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.app.vorleser.ios")
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        #else
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        #endif
        let dir = base.appendingPathComponent("Vorleser", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
    private let url = VocabStore.folder.appendingPathComponent("words.json")

    private init() {
        if let data = try? Data(contentsOf: url),
           let list = try? JSONDecoder().decode([SavedWord].self, from: data) {
            words = list
        }
    }

    /// Today as "2026-12-03" in the user's own time zone (the .iso8601 format style would use GMT).
    static var dayKey: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// "(sich) ärgern" and "ärgern" are the same entry; das Vertrauen and vertrauen are not.
    static func key(_ word: String) -> String {
        for p in ["(sich) ", "sich "] where word.hasPrefix(p) { return String(word.dropFirst(p.count)) }
        return word
    }

    func contains(_ word: String) -> Bool { words.contains { Self.key($0.word) == Self.key(word) } }

    func add(_ new: [SavedWord]) {
        words.insert(contentsOf: new, at: 0)
        save()
    }

    /// Words coming up next, for the widget to show when the notebook is short, and how many words it rotates through.
    func writePreview(_ list: [SavedWord], count: Int) {
        let file = url.deletingLastPathComponent().appendingPathComponent("upcoming.json")
        struct Item: Codable { let word: String, article: String?, translation: String, example: String?, pluralOnly: Bool? }
        let enc = JSONEncoder()
        enc.outputFormatting = .sortedKeys
        let countFile = file.deletingLastPathComponent().appendingPathComponent("widget-count.txt")
        if (try? String(contentsOf: countFile, encoding: .utf8)) != "\(count)" {
            try? "\(count)".write(to: countFile, atomically: true, encoding: .utf8)
            WidgetCenter.shared.reloadAllTimelines()
        }
        guard let data = try? enc.encode(list.map { Item(word: $0.word, article: $0.article, translation: $0.translation, example: $0.example, pluralOnly: $0.pluralOnly) }),
              data != (try? Data(contentsOf: file)) else { return }
        try? data.write(to: file, options: .atomic)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func toggle(_ w: SavedWord) {
        if contains(w.word) { remove(word: w.word) } else { words.insert(w, at: 0); save() }
    }

    func remove(word: String) {
        words.removeAll { Self.key($0.word) == Self.key(word) }
        save()
    }

    func remove(_ w: SavedWord) {
        words.removeAll { $0.id == w.id }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(words) { try? data.write(to: url, options: .atomic) }
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// The widget reads this folder; tell it which theme the app uses.
    func syncWidgetTheme(_ theme: String) {
        let file = url.deletingLastPathComponent().appendingPathComponent("widget-theme.txt")
        guard (try? String(contentsOf: file, encoding: .utf8)) != theme else { return }
        try? theme.write(to: file, atomically: true, encoding: .utf8)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Flashcard answer: remembered → longer gap (1, 2, 4, 8, 16 days); forgotten → back to today.
    func rate(_ w: SavedWord, remembered: Bool) {
        guard let i = words.firstIndex(where: { $0.id == w.id }) else { return }
        // Extra practice on a card that isn't due yet must not push it further away.
        if remembered, !words[i].isDue { return }
        let box = remembered ? min((words[i].box ?? 0) + 1, 5) : 0
        words[i].box = box
        words[i].due = remembered ? Calendar.current.date(byAdding: .day, value: 1 << (box - 1), to: Calendar.current.startOfDay(for: Date())) : Date()
        save()
    }

    var dueCount: Int { words.filter(\.isDue).count }
}
