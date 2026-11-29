import Foundation
import Translation

struct TranslationResult {
    let text: String
    let source: String // "Apple" or "Google"
}

/// Apple on-device translation first, Google's free endpoint as fallback.
final class Translator {
    static let shared = Translator()
    private var sessions: [String: TranslationSession] = [:]
    private let lock = NSLock()
    private var cache: [String: TranslationResult] = [:]
    private var statusCache: [String: (LanguageAvailability.Status, Date)] = [:]

    /// Status is an XPC round-trip; cache it for a minute (the settings screen forces a refresh).
    func appleStatus(from: String = "de", to: String, fresh: Bool = false) async -> LanguageAvailability.Status {
        // Test hook: behave like a Mac that hasn't downloaded Apple's language packs yet.
        if ProcessInfo.processInfo.arguments.contains("--no-apple") { return .supported }
        let key = "\(from)>\(to)"
        if !fresh, let (s, at) = lock.withLock({ statusCache[key] }), Date().timeIntervalSince(at) < 60 { return s }
        let s = await LanguageAvailability().status(from: Locale.Language(identifier: from),
                                                    to: Locale.Language(identifier: to))
        lock.withLock { statusCache[key] = (s, Date()) }
        return s
    }

    private func cached(_ k: String) -> TranslationResult? { lock.withLock { cache[k] } }
    private func store(_ r: TranslationResult, _ k: String) {
        lock.withLock {
            if cache.count > 500 { cache.removeAll() }
            cache[k] = r
        }
    }

    private func session(from: String, to: String) -> TranslationSession {
        let key = "\(from)>\(to)"
        return lock.withLock {
            if let s = sessions[key] { return s }
            let s = TranslationSession(installedSource: Locale.Language(identifier: from),
                                       target: Locale.Language(identifier: to))
            sessions[key] = s
            return s
        }
    }

    func translate(_ text: String, from: String = "de", to: String) async -> TranslationResult? {
        let k = "\(from)>\(to)|\(text)"
        if let c = cached(k) { return c }
        var result: TranslationResult?
        if await appleStatus(from: from, to: to) == .installed,
           let r = try? await session(from: from, to: to).translate(text) {
            result = TranslationResult(text: r.targetText, source: "Apple")
        } else if let g = await googleBatch([text], from: from, to: to)?.first, !g.isEmpty {
            result = TranslationResult(text: g, source: "Google")
        }
        if let result { store(result, k) }
        return result
    }

    /// Batch-translate dictionary meanings/examples. Apple on-device if installed, else Google in parallel.
    /// Failed items come back as "".
    func translateBatch(_ texts: [String], from: String = "de", to: String) async -> [String]? {
        guard !texts.isEmpty else { return nil }
        if await appleStatus(from: from, to: to) == .installed {
            let reqs = texts.enumerated().map { TranslationSession.Request(sourceText: $1, clientIdentifier: String($0)) }
            if let rs = try? await session(from: from, to: to).translations(from: reqs) {
                var out = Array(repeating: "", count: texts.count)
                for r in rs {
                    if let id = r.clientIdentifier, let i = Int(id), i < out.count { out[i] = r.targetText }
                }
                return out
            }
        }
        // One Google request for all meanings + examples (per-item requests got rate-limited).
        var out = texts.map { cached("\(from)>\(to)|\($0)")?.text ?? "" }
        let missing = texts.indices.filter { out[$0].isEmpty }
        if !missing.isEmpty, let got = await googleBatch(missing.map { texts[$0] }, from: from, to: to) {
            for (k, i) in missing.enumerated() where k < got.count && !got[k].isEmpty {
                out[i] = got[k]
                store(TranslationResult(text: got[k], source: "Google"), "\(from)>\(to)|\(texts[i])")
            }
        }
        return out.allSatisfy(\.isEmpty) ? nil : out
    }

    /// Free Google endpoints, used when the Apple language pack isn't installed.
    /// Two endpoints + retry with back-off, because either one may answer 429 (rate limit) for a while.
    func googleBatch(_ texts: [String], from: String, to: String) async -> [String]? {
        guard !texts.isEmpty else { return [] }
        for attempt in 0..<3 {
            if let r = await dictChrome(texts, from: from, to: to) { return r }
            if let r = await gtx(texts, from: from, to: to) { return r }
            if attempt < 2 { try? await Task.sleep(for: .milliseconds(attempt == 0 ? 400 : 1200)) }
        }
        vlog.notice("translate: Google unavailable (rate limited?)")
        return nil
    }

    /// clients5 "dict-chrome-ex": several `q` in one request → JSON array of translations.
    private func dictChrome(_ texts: [String], from: String, to: String) async -> [String]? {
        var c = URLComponents(string: "https://clients5.google.com/translate_a/t")!
        c.queryItems = [.init(name: "client", value: "dict-chrome-ex"), .init(name: "sl", value: from), .init(name: "tl", value: to)]
            + texts.map { .init(name: "q", value: $0) }
        guard let url = c.url, let data = await fetch(url),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [Any], arr.count == texts.count else { return nil }
        let out = arr.map { item -> String in
            if let s = item as? String { return s }
            if let a = item as? [Any], let s = a.first as? String { return s }
            return ""
        }
        return out.allSatisfy(\.isEmpty) ? nil : out
    }

    /// translate_a/single "gtx": texts joined by newlines, split back afterwards.
    private func gtx(_ texts: [String], from: String, to: String) async -> [String]? {
        var c = URLComponents(string: "https://translate.googleapis.com/translate_a/single")!
        c.queryItems = [
            .init(name: "client", value: "gtx"), .init(name: "sl", value: from), .init(name: "tl", value: to),
            .init(name: "dt", value: "t"), .init(name: "dj", value: "1"),
            .init(name: "q", value: texts.map { $0.replacingOccurrences(of: "\n", with: " ") }.joined(separator: "\n")),
        ]
        guard let url = c.url, let data = await fetch(url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sentences = json["sentences"] as? [[String: Any]] else { return nil }
        let joined = sentences.compactMap { $0["trans"] as? String }.joined()
        let parts = joined.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == texts.count else { return texts.count == 1 && !joined.isEmpty ? [joined] : nil }
        return parts
    }

    /// GET with a short timeout; nil unless HTTP 200.
    private func fetch(_ url: URL) async -> Data? {
        let req = URLRequest(url: url, timeoutInterval: 6)
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }
}
