import AVFoundation
import SwiftUI
import WidgetKit

@main
struct VorleserApp: App {
    @AppStorage("theme") private var theme = "milk"
    @AppStorage("tab") private var tab = "review"
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                Tab("Ôn tập", systemImage: "rectangle.on.rectangle.angled", value: "review") { ReviewScreen() }
                Tab("Kho từ", systemImage: "books.vertical.fill", value: "packs") { PacksScreen() }
                Tab("Sổ từ", systemImage: "heart.fill", value: "words") { WordsScreen() }
                Tab("Cài đặt", systemImage: "gearshape.fill", value: "settings") { SettingsScreen() }
            }
            .environment(\.palette, .named(theme))
            .tint(WidgetPalette.named(theme).die)
            .preferredColorScheme(theme == "night" ? .dark : .light)
            .onOpenURL { _ in tab = "review" } // vorleser://review from a widget
            .onChange(of: phase, initial: true) { _, now in
                guard now == .active else { return }
                VocabStore.shared.syncWidgetTheme(theme)
                PackStore.shared.refill() // a new day brings new words
            }
            .onChange(of: theme) { _, t in VocabStore.shared.syncWidgetTheme(t) }
        }
    }
}

extension EnvironmentValues {
    @Entry var palette = WidgetPalette.named("milk")
}

/// German text-to-speech with the best voice installed on the phone.
final class Speaker {
    static let shared = Speaker()
    private let synth = AVSpeechSynthesizer()

    func speak(_ text: String) {
        // .playback: audible even with the ring switch on silent; other audio ducks instead of stopping.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "de-DE" && !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.identifier.contains("eloquence") }
            .max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: "de-DE")
        let rate = UserDefaults.standard.object(forKey: "rate") as? Double ?? 0.45
        u.rate = Float(rate)
        synth.speak(u)
    }
}

// MARK: Shared pieces

extension View {
    func screen(_ p: WidgetPalette) -> some View {
        self.frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(LinearGradient(colors: [p.top, p.bottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            .foregroundStyle(p.text)
    }

    func card(_ p: WidgetPalette, padding: CGFloat = 14) -> some View {
        self.padding(padding).background {
            let r = RoundedRectangle(cornerRadius: p.pixel ? 0 : 18, style: .continuous)
            r.fill(p.card).overlay(r.strokeBorder(p.pixel ? p.text : p.die.opacity(0.25), lineWidth: p.pixel ? 2 : 1))
        }
    }
}

extension WidgetPalette {
    var card: Color { text == WidgetPalette.named("night").text ? .white.opacity(0.08) : .white.opacity(pixel ? 1 : 0.8) }
    /// Text on a filled accent button.
    var onAccent: Color { text == WidgetPalette.named("night").text ? top : .white }
}

struct BigButton: ButtonStyle {
    let p: WidgetPalette
    var filled = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(p.font(16, .bold))
            .foregroundStyle(filled ? p.onAccent : p.die)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background {
                let r = RoundedRectangle(cornerRadius: p.pixel ? 0 : 25, style: .continuous)
                r.fill(filled ? p.die : p.die.opacity(0.15)).overlay { if p.pixel { r.strokeBorder(p.text, lineWidth: 2) } }
            }
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct WordTitle: View {
    let article: String?, word: String, size: CGFloat
    @Environment(\.palette) private var p
    var body: some View {
        Text("\(Text(article.map { $0 + " " } ?? "").foregroundStyle(p.color(article)))\(word)").font(p.font(size, .heavy))
    }
}
