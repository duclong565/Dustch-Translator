import AppKit
import UniformTypeIdentifiers

extension VocabStore {
    /// CSV that Anki imports directly (header lines tell Anki the separator and that fields contain HTML).
    func exportCSV() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "so-tu-tieng-duc.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        NSApp.activate()
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var lines = ["#separator:Semicolon", "#html:true", "#columns:Front;Back"]
        for w in words {
            var back = w.translation
            if let p = w.plural { back += "<br>Pl. \(p)" }
            if let ipa = w.ipa { back += "<br>[\(ipa)]" }
            if let s = w.sentence {
                back += "<br><br>„" + s.replacingOccurrences(of: w.word, with: "<b>\(w.word)</b>") + "“"
            } else if let ex = w.example {
                back += "<br><i>\(ex)</i>"
                if let tr = w.exampleTranslation { back += "<br>\(tr)" }
            }
            lines.append(q(w.display) + ";" + q(back))
        }
        try? lines.joined(separator: "\n").write(to: dest, atomically: true, encoding: .utf8)
    }
}
