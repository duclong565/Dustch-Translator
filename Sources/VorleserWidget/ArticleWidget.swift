import AppIntents
import os
import SwiftUI
import WidgetKit

private let log = Logger(subsystem: "app.vorleser", category: "widget")

/// What the user did on the der/die/das widget. Lives in the extension's own container: guessing is
/// practice only and never changes the review schedule, so the app doesn't need to know.
enum GuessState {
    private static let d = UserDefaults.standard
    private static var today: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    private static func newDay() {
        guard d.string(forKey: "day") != today else { return }
        d.set(today, forKey: "day")
        for k in ["right", "total", "answered", "guess"] { d.removeObject(forKey: k) }
    }

    /// The question number on screen moves on every half hour, and by one with each "Từ khác".
    static var offset: Int { d.integer(forKey: "offset") }
    static func next() { d.set(offset + 1, forKey: "offset") }

    static func answer(question: String, guess: String, correct: Bool) {
        newDay()
        guard d.string(forKey: "answered") != question else { return } // a double click counts once
        d.set(question, forKey: "answered")
        d.set(guess, forKey: "guess")
        d.set(d.integer(forKey: "total") + 1, forKey: "total")
        if correct { d.set(d.integer(forKey: "right") + 1, forKey: "right") }
    }

    static func guess(question: String) -> String? {
        d.string(forKey: "answered") == question ? d.string(forKey: "guess") : nil
    }

    static var score: (right: Int, total: Int) {
        d.string(forKey: "day") == today ? (d.integer(forKey: "right"), d.integer(forKey: "total")) : (0, 0)
    }
}

struct GuessArticleIntent: AppIntent {
    static let title: LocalizedStringResource = "Đoán mạo từ"
    static let isDiscoverable = false

    @Parameter(title: "Câu hỏi") var question: String
    @Parameter(title: "Đoán") var guess: String
    @Parameter(title: "Đáp án") var answer: String

    init() {}
    init(question: String, guess: String, answer: String) {
        self.question = question
        self.guess = guess
        self.answer = answer
    }

    func perform() async throws -> some IntentResult {
        GuessState.answer(question: question, guess: guess, correct: guess == answer)
        log.notice("widget: guessed, correct=\(guess == answer, privacy: .public)")
        return .result()
    }
}

struct NextArticleIntent: AppIntent {
    static let title: LocalizedStringResource = "Từ khác"
    static let isDiscoverable = false
    init() {}
    func perform() async throws -> some IntentResult {
        GuessState.next()
        return .result()
    }
}

struct ArticleEntry: TimelineEntry {
    let date: Date
    let word: WidgetWord?
    /// Number and word: the list is re-sorted after a review, and an answer must not stick to another word.
    let question: String
    let guess: String?
    let score: (right: Int, total: Int)
    let theme: String
}

struct ArticleProvider: TimelineProvider {
    private var sample: ArticleEntry {
        ArticleEntry(date: .now, word: WordProvider.sample, question: "", guess: nil, score: (3, 4), theme: WidgetData.theme)
    }

    func placeholder(in context: Context) -> ArticleEntry { sample }

    func getSnapshot(in context: Context, completion: @escaping (ArticleEntry) -> Void) {
        completion(context.isPreview ? sample : entries(from: .now)[0])
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ArticleEntry>) -> Void) {
        completion(Timeline(entries: entries(from: .now), policy: .atEnd))
    }

    private func entries(from now: Date) -> [ArticleEntry] {
        let theme = WidgetData.theme, score = GuessState.score
        let nouns = WidgetData.nouns()
        guard !nouns.isEmpty else {
            return [ArticleEntry(date: now, word: nil, question: "", guess: nil, score: score, theme: theme)]
        }
        let slot = Int(now.timeIntervalSince1970 / 1800)
        let midnight = Calendar.current.startOfDay(for: now).addingTimeInterval(86400)
        return (0..<24).map { k in
            let q = slot + k + GuessState.offset
            let date = k == 0 ? now : Date(timeIntervalSince1970: Double(slot + k) * 1800)
            let word = nouns[q % nouns.count], id = "\(q)|\(word.word)"
            return ArticleEntry(date: date, word: word, question: id, guess: GuessState.guess(question: id),
                                score: date < midnight ? score : (0, 0), theme: theme)
        }
    }
}

struct ArticleView: View {
    let entry: ArticleEntry
    let medium: Bool
    /// Tinted and clear widget styles paint all content in one colour: a solid fill would hide its label.
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let p = WidgetPalette.named(entry.theme)
        if let w = entry.word, let answer = w.article {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title(answer)).foregroundStyle(entry.guess == nil ? p.sub : p.text)
                    Spacer(minLength: 2)
                    if entry.score.total > 0 {
                        Text("\(entry.score.right)/\(entry.score.total)").foregroundStyle(p.sub)
                    }
                }
                .font(p.font(11, .bold)).lineLimit(1)
                Spacer(minLength: 0)
                Group {
                    if entry.guess == nil { Text(w.word) }
                    else { Text("\(Text(answer).foregroundStyle(p.color(answer))) \(w.word)") }
                }
                .font(p.font(medium ? 27 : 22, .heavy)).foregroundStyle(p.text)
                .lineLimit(1).minimumScaleFactor(0.32)
                Text(w.translation).font(p.font(13, .semibold)).foregroundStyle(p.text).lineLimit(1).minimumScaleFactor(0.8)
                if medium, entry.guess != nil, let s = w.sentence ?? w.example {
                    Text(s).font(p.font(12, .regular)).foregroundStyle(p.sub).lineLimit(1)
                }
                Spacer(minLength: 0)
                if entry.guess == nil {
                    HStack(spacing: 6) {
                        ForEach(["der", "die", "das"], id: \.self) { a in
                            Button(intent: GuessArticleIntent(question: entry.question, guess: a, answer: answer)) {
                                label(a, p, color: p.color(a))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                } else {
                    Button(intent: NextArticleIntent()) { label("Từ khác", p, color: p.text) }.buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            Text("Chưa có danh từ nào. Mở Kho từ trong Vorleser để thêm nhé 🌱")
                .font(p.font(13, .semibold)).foregroundStyle(p.text).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func title(_ answer: String) -> String {
        guard let g = entry.guess else { return medium ? "der, die hay das?" : "Mạo từ?" }
        if g == answer { return "Đúng rồi! 🌸" }
        return medium ? "Không phải „\(g)“, là „\(answer)“" : "Là „\(answer)“ nhé"
    }

    private func label(_ s: String, _ p: WidgetPalette, color: Color) -> some View {
        Text(s).font(p.font(14, .heavy)).foregroundStyle(color)
            .frame(maxWidth: .infinity).frame(height: 30)
            .background {
                if p.pixel {
                    Rectangle().fill(renderingMode == .fullColor ? .white : color.opacity(0.14))
                        .overlay(Rectangle().strokeBorder(color, lineWidth: 2))
                } else { Capsule().fill(color.opacity(0.14)) }
            }
            .contentShape(Rectangle())
    }
}

private struct ArticleWidgetBody: View {
    let entry: ArticleEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let p = WidgetPalette.named(entry.theme)
        ArticleView(entry: entry, medium: family != .systemSmall)
            .containerBackground(for: .widget) { LinearGradient(colors: [p.top, p.bottom], startPoint: .top, endPoint: .bottom) }
            .widgetURL(URL(string: "vorleser://review"))
    }
}

struct ArticleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "article", provider: ArticleProvider()) { ArticleWidgetBody(entry: $0) }
            .configurationDisplayName("Đoán der/die/das")
            .description("Bấm đoán mạo từ ngay trên widget.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
