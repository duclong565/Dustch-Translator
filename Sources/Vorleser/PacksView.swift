import SwiftUI

/// "Kho từ" tab: pick a level and topics, browse the words, see progress.
struct PacksView: View {
    @ObservedObject private var packs = PackStore.shared
    @ObservedObject private var vocab = VocabStore.shared
    @ObservedObject private var settings = AppSettings.shared
    @State var open: String?
    private var t: Theme { settings.palette }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(PackStore.levels, id: \.self) { l in
                    Button { packs.level = l; open = nil } label: {
                        Text(l).font(currentUI.font(13, .bold))
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .foregroundStyle(packs.level == l ? Color.white : t.accent)
                            .themedChip(t, fill: packs.level == l ? t.accent : (t.isPixel ? t.card : t.accentSoft), stroke: t.isPixel ? t.outline : nil)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Toggle("Thêm \(PackStore.newPerDay) từ mới mỗi ngày", isOn: $packs.daily)
                    .toggleStyle(.switch).controlSize(.small)
                    .font(currentUI.font(12, .semibold))
            }
            .padding(.horizontal, 22)
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(packs.topics(packs.level)) { topic in TopicCard(topic: topic, open: $open) }
                }
                .padding(.horizontal, 22).padding(.bottom, 22)
            }
            .scrollIndicators(.hidden)
        }
    }
}

private struct TopicCard: View {
    let topic: PackTopic
    @Binding var open: String?
    @ObservedObject private var packs = PackStore.shared
    @ObservedObject private var settings = AppSettings.shared
    private var t: Theme { settings.palette }

    var body: some View {
        let learned = packs.learned(topic)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button { open = open == topic.id ? nil : topic.id } label: {
                    HStack(spacing: 10) {
                        Image(systemName: open == topic.id ? "chevron.down" : "chevron.right")
                            .font(.system(size: 11, weight: .bold)).foregroundStyle(t.accent).frame(width: 12)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(topic.topic_vi).font(currentUI.font(14, .bold))
                            Text(topic.topic).font(currentUI.font(11)).foregroundStyle(t.subtext)
                        }
                        Spacer()
                        Text("\(learned)/\(topic.words.count)").font(currentUI.font(12, .bold)).foregroundStyle(learned > 0 ? t.accent : t.subtext)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Xem các từ")
                Toggle("", isOn: Binding(get: { packs.isOn(topic) }, set: { packs.setTopic(topic, on: $0) }))
                    .toggleStyle(.switch).controlSize(.mini).labelsHidden()
                    .help("Lấy từ mới từ chủ đề này")
            }
            if open == topic.id {
                ForEach(topic.words) { w in PackRow(word: w, topic: topic) }
            }
        }
        .padding(10)
        .themedCard(t, fill: t.card)
        .opacity(packs.isOn(topic) ? 1 : 0.6)
    }
}

private struct PackRow: View {
    let word: PackWord
    let topic: PackTopic
    @ObservedObject private var packs = PackStore.shared
    @ObservedObject private var settings = AppSettings.shared
    private var t: Theme { settings.palette }

    var body: some View {
        let saved = VocabStore.shared.contains(word.word), known = packs.isKnown(word)
        HStack(alignment: .top, spacing: 8) {
            Button { Speaker.shared.speak([word.article, VocabStore.key(word.word)].compactMap { $0 }.joined(separator: " ")) } label: {
                Image(systemName: "speaker.wave.2.fill").foregroundStyle(t.accent)
            }
            .buttonStyle(.plain).help("Nghe")
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    if let a = word.article { Text(a).font(currentUI.font(13, .bold)).foregroundStyle(t.articleColor(a)) }
                    Text(word.word).font(currentUI.font(13, .heavy))
                    Text("· " + word.meaning_vi).font(currentUI.font(13)).lineLimit(1)
                }
                Text(word.example_de).font(currentUI.font(11)).foregroundStyle(t.subtext)
            }
            Spacer(minLength: 4)
            if saved {
                Text("Đang học").font(currentUI.font(11, .bold)).foregroundStyle(t.accent)
            } else if known {
                small("Biết rồi ✓") { packs.toggleKnown(word) }.help("Bấm để bỏ đánh dấu")
            } else {
                small("Học") { packs.learn(word, in: topic) }.help("Thêm vào Sổ từ ngay")
                small("Biết rồi") { packs.toggleKnown(word) }.help("Bỏ qua từ này")
            }
        }
        .padding(.leading, 22)
    }

    private func small(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(currentUI.font(11, .bold)).foregroundStyle(t.accent)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .themedChip(t, fill: t.accentSoft, stroke: t.isPixel ? t.outline : nil)
        }
        .buttonStyle(.plain)
    }
}
