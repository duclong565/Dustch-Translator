import AppKit
import Foundation
import UniformTypeIdentifiers

struct SavedWord: Codable, Identifiable, Equatable {
    var id = UUID()
    var word: String
    var article: String?
    var translation: String
    var ipa: String?
    var plural: String?
    var example: String?
    var date = Date()

    var display: String { [article, word].compactMap { $0 }.joined(separator: " ") }
}

/// "Sổ từ" – the little vocabulary notebook, saved as JSON in Application Support.
final class VocabStore: ObservableObject {
    static let shared = VocabStore()
    @Published private(set) var words: [SavedWord] = []

    private let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Vorleser", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("words.json")
    }()

    private init() {
        if let data = try? Data(contentsOf: url),
           let list = try? JSONDecoder().decode([SavedWord].self, from: data) {
            words = list
        }
    }

    func contains(_ word: String) -> Bool { words.contains { $0.word.lowercased() == word.lowercased() } }

    func toggle(_ w: SavedWord) {
        if contains(w.word) { remove(word: w.word) } else { words.insert(w, at: 0); save() }
    }

    func remove(word: String) {
        words.removeAll { $0.word.lowercased() == word.lowercased() }
        save()
    }

    func remove(_ w: SavedWord) {
        words.removeAll { $0.id == w.id }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(words) { try? data.write(to: url, options: .atomic) }
    }

    /// CSV that Anki imports directly (Front;Back).
    func exportCSV() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "so-tu-tieng-duc.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        NSApp.activate()
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var lines = ["Front;Back"]
        for w in words {
            var back = w.translation
            if let p = w.plural { back += "<br>Pl. \(p)" }
            if let ipa = w.ipa { back += "<br>[\(ipa)]" }
            if let ex = w.example { back += "<br><i>\(ex)</i>" }
            lines.append(q(w.display) + ";" + q(back))
        }
        try? lines.joined(separator: "\n").write(to: dest, atomically: true, encoding: .utf8)
    }
}
