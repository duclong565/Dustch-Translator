import AppKit
import Vision

/// German text from an image, for places where text can't be selected (scans, videos, slides).
enum ScreenText {
    static func openPermissionSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    /// The system's own crosshair. Returns a temporary PNG the caller deletes, nil when cancelled.
    static func captureRegion() async -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("vorleser-\(UUID().uuidString).png")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-i", "-s", "-x", url.path]
        await withCheckedContinuation { done in
            p.terminationHandler = { _ in done.resume() }
            do { try p.run() } catch {
                vlog.error("screencapture failed to start: \(error.localizedDescription, privacy: .public)")
                done.resume() // the handler never runs if launch fails
            }
        }
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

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
