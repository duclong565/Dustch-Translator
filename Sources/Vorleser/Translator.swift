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
        } else if let g = await google(text, from: from, to: to) {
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
        let results = await withTaskGroup(of: (Int, String?).self) { group in
            for (i, t) in texts.enumerated() {
                group.addTask { (i, await self.translate(t, from: from, to: to)?.text) }
            }
            var out = Array(repeating: "", count: texts.count)
            for await (i, r) in group { out[i] = r ?? "" }
            return out
        }
        return results.allSatisfy(\.isEmpty) ? nil : results
    }

    private func google(_ text: String, from: String, to: String) async -> String? {
        var c = URLComponents(string: "https://translate.googleapis.com/translate_a/single")!
        c.queryItems = [
            .init(name: "client", value: "gtx"),
            .init(name: "sl", value: from),
            .init(name: "tl", value: to),
            .init(name: "dt", value: "t"),
            .init(name: "dj", value: "1"),
            .init(name: "q", value: text),
        ]
        guard let url = c.url else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 6)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sentences = json["sentences"] as? [[String: Any]] else { return nil }
        let joined = sentences.compactMap { $0["trans"] as? String }.joined()
        return joined.isEmpty ? nil : joined
    }
}
