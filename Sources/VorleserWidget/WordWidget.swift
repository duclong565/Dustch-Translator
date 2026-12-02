import CoreText
import os
import SwiftUI
import WidgetKit

private let log = Logger(subsystem: "app.vorleser", category: "widget")

/// The fields of the app's SavedWord that the widget needs (same JSON keys).
struct WidgetWord: Codable, Equatable {
    var word: String
    var article: String?
    var translation: String
    var sentence: String?
    var example: String?
    var box: Int?
    var due: Date?
    var pluralOnly: Bool?
    /// From the built-in lists, not in the notebook yet.
    var preview: Bool?

    var display: String { [article, word].compactMap { $0 }.joined(separator: " ") }
}

/// Reads the app's own files. The extension is sandboxed, with a read-only exception for this one folder
/// (App Groups would need a paid team ID).
enum WidgetData {
    static var folder: URL {
        #if os(iOS)
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.app.vorleser.ios")
        return (base ?? FileManager.default.temporaryDirectory).appendingPathComponent("Vorleser")
        #else
        let home = getpwuid(getuid()).flatMap { String(validatingCString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/Vorleser")
        #endif
    }

    static func words() -> [WidgetWord] {
        do {
            let all = try JSONDecoder().decode([WidgetWord].self, from: Data(contentsOf: folder.appendingPathComponent("words.json")))
            log.notice("widget: read \(all.count, privacy: .public) words")
            return all
        } catch {
            log.error("widget: can't read words: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    static var theme: String {
        (try? String(contentsOf: folder.appendingPathComponent("widget-theme.txt"), encoding: .utf8)) ?? "milk"
    }

    private static func upcoming() -> [WidgetWord] {
        (try? JSONDecoder().decode([WidgetWord].self, from: Data(contentsOf: folder.appendingPathComponent("upcoming.json")))) ?? []
    }

    /// Nouns to guess: up to 20 from the notebook (the ones waiting longest first), topped up from the lists.
    static func nouns() -> [WidgetWord] {
        let mine = words().sorted { ($0.due ?? .distantPast, $0.word) < ($1.due ?? .distantPast, $1.word) }
        return Array((mine + upcoming()).filter { ["der", "die", "das"].contains($0.article ?? "") && $0.pluralOnly != true }.prefix(20))
    }

    /// The same few words all day (as many as the user learns per day, at least five), the ones waiting for review first.
    /// then words coming up next when the notebook is still short.
    static func today(_ all: [WidgetWord], now: Date) -> [WidgetWord] {
        let count = (try? String(contentsOf: folder.appendingPathComponent("widget-count.txt"), encoding: .utf8)).flatMap { Int($0) } ?? 5
        let mine = all.sorted { ($0.due ?? .distantPast) < ($1.due ?? .distantPast) }
        return Array((mine + upcoming().map { w in var p = w; p.preview = true; return p }).prefix(count))
    }
}

struct WordEntry: TimelineEntry {
    let date: Date
    let word: WidgetWord?
    let position: Int
    let count: Int
    let theme: String
}

struct WordProvider: TimelineProvider {
    static let sample = WidgetWord(word: "Frist", article: "die", translation: "hạn chót",
                                   sentence: "Die Frist für den Antrag endet am 15. Mai.", box: 2)

    func placeholder(in context: Context) -> WordEntry {
        WordEntry(date: .now, word: Self.sample, position: 1, count: 5, theme: "milk")
    }

    func getSnapshot(in context: Context, completion: @escaping (WordEntry) -> Void) {
        let e = entries(from: .now)[0]
        completion(context.isPreview && e.word == nil
            ? WordEntry(date: .now, word: Self.sample, position: 1, count: 5, theme: e.theme) : e)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WordEntry>) -> Void) {
        completion(Timeline(entries: entries(from: .now), policy: .atEnd))
    }

    /// A new word every half hour, 12 hours ahead, so one refresh covers half a day.
    private func entries(from now: Date) -> [WordEntry] {
        let theme = WidgetData.theme
        let list = WidgetData.today(WidgetData.words(), now: now)
        guard !list.isEmpty else { return [WordEntry(date: now, word: nil, position: 0, count: 0, theme: theme)] }
        let slot = Int(now.timeIntervalSince1970 / 1800)
        return (0..<24).map { k in
            let i = (slot + k) % list.count
            let date = k == 0 ? now : Date(timeIntervalSince1970: Double(slot + k) * 1800)
            return WordEntry(date: date, word: list[i], position: i + 1, count: list.count, theme: theme)
        }
    }
}

struct WordView: View {
    let entry: WordEntry
    let medium: Bool

    var body: some View {
        let p = WidgetPalette.named(entry.theme)
        Group {
            if let w = entry.word {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(w.preview == true ? "Sắp học" : "\(entry.position) trong \(entry.count)").font(p.font(11, .semibold)).foregroundStyle(p.sub)
                        Spacer()
                        Text(stage(w.box)).font(.system(size: 14))
                    }
                    Spacer(minLength: 0)
                    if let a = w.article { Text(a).font(p.font(15, .bold)).foregroundStyle(p.color(a)) }
                    Text(w.word)
                        .font(p.font(medium ? 28 : 24, .heavy))
                        .foregroundStyle(w.article == nil ? p.verb : p.text)
                        .lineLimit(1).minimumScaleFactor(0.32)
                    Text(w.translation).font(p.font(14, .semibold)).foregroundStyle(p.text).lineLimit(2).minimumScaleFactor(0.8)
                    if medium, let s = w.sentence ?? w.example {
                        Text(s).font(p.font(12, .regular)).foregroundStyle(p.sub).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
            } else {
                VStack(spacing: 6) {
                    Text("🌱").font(.system(size: 30))
                    Text("Tra một từ rồi bấm 💗, từ đó sẽ hiện ở đây")
                        .font(p.font(13, .semibold)).foregroundStyle(p.text).multilineTextAlignment(.center)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: entry.word == nil ? .center : .leading)
    }

    private func stage(_ box: Int?) -> String {
        switch box ?? 0 { case 0: "🌰"; case 1: "🌱"; case 2...4: "🌷"; default: "🌸" }
    }
}

private struct WordWidgetBody: View {
    let entry: WordEntry
    @Environment(\.widgetFamily) private var family

    @ViewBuilder private var content: some View {
        #if os(iOS)
        switch family {
        case .accessoryRectangular: LockScreenWord(word: entry.word)
        case .accessoryInline: Text(entry.word.map { "\($0.display): \($0.translation)" } ?? "Vorleser")
        default: WordView(entry: entry, medium: family != .systemSmall)
        }
        #else
        WordView(entry: entry, medium: family != .systemSmall)
        #endif
    }

    var body: some View {
        let p = WidgetPalette.named(entry.theme)
        content
            .containerBackground(for: .widget) { LinearGradient(colors: [p.top, p.bottom], startPoint: .top, endPoint: .bottom) }
            .widgetURL(URL(string: "vorleser://review"))
    }
}

#if os(iOS)
/// Lock screen: the system draws it in one colour, so the article is told apart by weight, not hue.
struct LockScreenWord: View {
    let word: WidgetWord?
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let w = word {
                Text("\(Text(w.article.map { $0 + " " } ?? "").fontWeight(.regular))\(Text(w.word).fontWeight(.heavy))")
                    .font(.system(size: 18, design: .rounded)).lineLimit(1).minimumScaleFactor(0.5).widgetAccentable()
                Text(w.translation).font(.system(size: 14, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                if let s = w.sentence ?? w.example {
                    Text(s).font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary).lineLimit(1)
                }
            } else {
                Text("Vorleser").font(.headline)
                Text("Mở app để thêm từ").font(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
#endif

struct WordWidget: Widget {
    private var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline]
        #else
        [.systemSmall, .systemMedium]
        #endif
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "word", provider: WordProvider()) { WordWidgetBody(entry: $0) }
            .configurationDisplayName("Từ lúc này")
            .description("Từ trong Sổ từ của bạn, đổi mỗi nửa giờ.")
            .supportedFamilies(families)
    }
}
