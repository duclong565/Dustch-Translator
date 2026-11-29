import AVFoundation
import Foundation

/// Text-to-speech: Apple voices (offline) or Google Translate voice.
final class Speaker: NSObject, ObservableObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    static let shared = Speaker()

    @Published private(set) var isSpeaking = false
    @Published private(set) var speakingText: String?

    private let synth = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var queue: [Data] = []
    private var googleTask: Task<Void, Never>?
    private var playbackRate: Float = 1

    override init() {
        super.init()
        synth.delegate = self
    }

    func toggle(_ text: String, lang: String = "de-DE", slow: Bool = false) {
        if isSpeaking && speakingText == text { stop() } else { speak(text, lang: lang, slow: slow) }
    }

    func speak(_ text: String, lang: String = "de-DE", slow: Bool = false) {
        stop()
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        speakingText = text
        isSpeaking = true
        vlog.notice("speak engine=\(AppSettings.shared.voiceEngine.rawValue, privacy: .public) lang=\(lang, privacy: .public) len=\(clean.count, privacy: .public)")
        switch AppSettings.shared.voiceEngine {
        case .apple: speakApple(clean, lang: lang, slow: slow)
        case .google: speakGoogle(clean, lang: lang, slow: slow)
        }
    }

    func stop() {
        googleTask?.cancel()
        googleTask = nil
        queue.removeAll()
        player?.stop()
        player = nil
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        isSpeaking = false
        speakingText = nil
    }

    // MARK: Apple

    private func speakApple(_ text: String, lang: String, slow: Bool) {
        let u = AVSpeechUtterance(string: text)
        u.voice = Self.bestVoice(for: lang)
        let base = Float(AppSettings.shared.rate)
        u.rate = slow ? max(AVSpeechUtteranceMinimumSpeechRate, base * 0.6) : base
        u.preUtteranceDelay = 0
        synth.speak(u)
    }

    static func germanVoices() -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("de") }
            .sorted { a, b in
                if a.quality.rawValue != b.quality.rawValue { return a.quality.rawValue > b.quality.rawValue }
                return a.name < b.name
            }
    }

    static func bestVoice(for lang: String) -> AVSpeechSynthesisVoice? {
        let chosen = AppSettings.shared.appleVoiceID
        if lang.hasPrefix("de"), !chosen.isEmpty, let v = AVSpeechSynthesisVoice(identifier: chosen) {
            return v
        }
        let candidates = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == lang }
            // Skip novelty voices (Bad News, Bubbles…) which are flagged as having no personal voice traits.
            .filter { !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted { score($0) > score($1) }
        return candidates.first ?? AVSpeechSynthesisVoice(language: lang)
    }

    /// Premium > enhanced > compact Siri-style voices > super-compact > Eloquence robots.
    private static func score(_ v: AVSpeechSynthesisVoice) -> Int {
        var s = v.quality.rawValue * 10
        if v.identifier.contains("eloquence") { s -= 5 }
        if v.identifier.contains("super-compact") { s -= 2 }
        return s
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.isSpeaking = false; self.speakingText = nil }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { if !self.synth.isSpeaking && self.player == nil { self.isSpeaking = false } }
    }

    // MARK: Google

    private func speakGoogle(_ text: String, lang: String, slow: Bool) {
        let tl = String(lang.prefix(2))
        let chunks = Self.chunk(text, max: 180)
        playbackRate = Float(AppSettings.shared.rate / 0.5) * (slow ? 0.6 : 1)
        googleTask = Task { [weak self] in
            var datas: [Data] = []
            for c in chunks {
                guard let d = await Self.fetchGoogleTTS(c, lang: tl) else { break }
                datas.append(d)
            }
            if Task.isCancelled { return }
            let fetched = datas
            await MainActor.run { [weak self] in
                let datas = fetched
                guard let self else { return }
                if datas.isEmpty {
                    // Network/Google blocked → fall back to the offline voice.
                    self.speakApple(text, lang: lang, slow: slow)
                } else {
                    self.queue = datas
                    self.playNext()
                }
            }
        }
    }

    private func playNext() {
        guard !queue.isEmpty else {
            player = nil
            isSpeaking = false
            speakingText = nil
            return
        }
        let data = queue.removeFirst()
        guard let p = try? AVAudioPlayer(data: data) else { playNext(); return }
        p.delegate = self
        p.enableRate = true
        p.rate = min(2, max(0.5, playbackRate))
        player = p
        p.play()
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { self.playNext() }
    }

    private static func fetchGoogleTTS(_ text: String, lang: String) async -> Data? {
        var c = URLComponents(string: "https://translate.google.com/translate_tts")!
        c.queryItems = [
            .init(name: "ie", value: "UTF-8"),
            .init(name: "client", value: "tw-ob"),
            .init(name: "tl", value: lang),
            .init(name: "q", value: text),
        ]
        guard let url = c.url else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 6)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, http.statusCode == 200,
              (http.value(forHTTPHeaderField: "Content-Type") ?? "").contains("audio") else { return nil }
        return data
    }

    /// Split text into chunks ≤ max chars on sentence/word boundaries.
    static func chunk(_ text: String, max: Int) -> [String] {
        var result: [String] = []
        var current = ""
        for word in text.split(separator: " ", omittingEmptySubsequences: true) {
            if current.count + word.count + 1 > max, !current.isEmpty {
                result.append(current)
                current = ""
            }
            current += current.isEmpty ? String(word) : " " + word
        }
        if !current.isEmpty { result.append(current) }
        return result
    }
}
