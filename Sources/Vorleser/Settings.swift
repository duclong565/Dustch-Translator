import Foundation
import SwiftUI

enum TriggerMode: String, CaseIterable, Identifiable {
    case instant, bubble, hotkeyOnly
    var id: String { rawValue }
    var label: String {
        switch self {
        case .instant: return "Bôi đen là đọc + hiện panel"
        case .bubble: return "Hiện nút nhỏ 🔊 (giống GG Dịch)"
        case .hotkeyOnly: return "Chỉ khi bấm phím tắt ⌃⌥D"
        }
    }
}

enum VoiceEngine: String, CaseIterable, Identifiable {
    case apple, google
    var id: String { rawValue }
    var label: String {
        switch self {
        case .apple: return "Apple (offline)"
        case .google: return "Google (giống GG Dịch)"
        }
    }
}

enum TargetLang: String, CaseIterable, Identifiable {
    case vi, en
    var id: String { rawValue }
    var label: String { self == .vi ? "Tiếng Việt 🇻🇳" : "English 🇬🇧" }
}

enum ThemeChoice: String, CaseIterable, Identifiable {
    case milk, night, pixel
    var id: String { rawValue }
    var label: String {
        switch self {
        case .milk: return "Hồng sữa ☁️"
        case .night: return "Hồng đêm 🌙"
        case .pixel: return "Pixel ✦"
        }
    }
}

final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let d = UserDefaults.standard

    @Published var mode: TriggerMode { didSet { save(mode.rawValue, forKey: "mode") } }
    @Published var autoSpeak: Bool { didSet { save(autoSpeak, forKey: "autoSpeak") } }
    @Published var paused: Bool { didSet { save(paused, forKey: "paused") } }
    @Published var voiceEngine: VoiceEngine { didSet { save(voiceEngine.rawValue, forKey: "voiceEngine") } }
    @Published var appleVoiceID: String { didSet { save(appleVoiceID, forKey: "appleVoiceID") } }
    /// AVSpeechUtterance rate (0...1, default 0.5)
    @Published var rate: Double { didSet { save(rate, forKey: "rate") } }
    @Published var target: TargetLang { didSet { save(target.rawValue, forKey: "target") } }
    @Published var theme: ThemeChoice { didSet { save(theme.rawValue, forKey: "theme") } }
    @Published var copyFallback: Bool { didSet { save(copyFallback, forKey: "copyFallback") } }
    @Published var onboarded: Bool { didSet { save(onboarded, forKey: "onboarded") } }
    @Published var germanOnly: Bool { didSet { save(germanOnly, forKey: "germanOnly") } }
    /// On-device Apple Intelligence as a last-resort tie-breaker. Off by default: translators and dictionaries are more reliable.
    @Published var useAI: Bool { didSet { save(useAI, forKey: "useAI") } }

    /// Debug renders (--preview …) change the theme/target in memory only.
    static var persist = true
    private func save(_ value: Any?, forKey key: String) { if Self.persist { d.set(value, forKey: key) } }

    private init() {
        mode = TriggerMode(rawValue: d.string(forKey: "mode") ?? "") ?? .instant
        autoSpeak = d.object(forKey: "autoSpeak") as? Bool ?? true
        paused = d.bool(forKey: "paused")
        voiceEngine = VoiceEngine(rawValue: d.string(forKey: "voiceEngine") ?? "") ?? .apple
        appleVoiceID = d.string(forKey: "appleVoiceID") ?? ""
        rate = d.object(forKey: "rate") as? Double ?? 0.45
        target = TargetLang(rawValue: d.string(forKey: "target") ?? "") ?? .vi
        theme = ThemeChoice(rawValue: d.string(forKey: "theme") ?? "") ?? .milk
        copyFallback = d.object(forKey: "copyFallback") as? Bool ?? true
        onboarded = d.bool(forKey: "onboarded")
        germanOnly = d.object(forKey: "germanOnly") as? Bool ?? true
        useAI = d.bool(forKey: "useAI")
    }

    var palette: Theme {
        switch theme {
        case .milk: return .milk
        case .night: return .night
        case .pixel: return .pixel
        }
    }
}

/// Recent lookups shown in the menu bar.
enum History {
    private static let key = "history"
    static var items: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }
    static func add(_ text: String) {
        var list = items.filter { $0 != text }
        list.insert(text, at: 0)
        UserDefaults.standard.set(Array(list.prefix(15)), forKey: key)
    }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}
