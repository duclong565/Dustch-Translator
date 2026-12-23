import Foundation
import Vision

/// German text from an image, for places where text can't be selected (scans, videos, slides).
enum ScreenText {
    /// On-device OCR, one string per line. The very first call on a Mac takes ~25 s, later ones ~0.1 s.
    static func recognize(_ url: URL) async throws -> [String] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = [Locale.Language(identifier: "de-DE")]
        request.usesLanguageCorrection = true
        return try await request.perform(on: url).compactMap { $0.topCandidates(1).first?.string }
    }

    /// Lines → running text, undoing hyphenation: "vor-" + "legen" → "vorlegen", but "Vor-" + "und Nachname" stays.
    static func join(_ lines: [String]) -> String {
        lines.reduce(into: "") { text, line in
            guard text.range(of: #"\p{L}-$"#, options: .regularExpression) != nil, let first = line.first, first.isLetter,
                  line.range(of: #"^(und|oder|bzw|sowie)\b"#, options: .regularExpression) == nil else {
                text += text.isEmpty ? line : " " + line
                return
            }
            if first.isLowercase { text.removeLast() }
            text += line
        }
    }
}
