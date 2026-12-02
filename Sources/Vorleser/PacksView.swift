import SwiftUI

/// "Kho từ" tab: pick a level and topics, browse the words, see progress.
struct PacksView: View {
    @ObservedObject private var packs = PackStore.shared
    @ObservedObject private var vocab = VocabStore.shared
    @ObservedObject private var settings = AppSettings.shared
    @State var open: String?
    /// Looking at a level is not the same as learning it.
    @State private var shown = PackStore.shared.level
    private var t: Theme { settings.palette }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(PackStore.levels, id: \.self) { l in
                    Button { shown = l; open = nil } label: {
                        Text(packs.level == l ? l + " ✓" : l).font(currentUI.font(13, .bold))
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .foregroundStyle(shown == l ? Color.white : t.accent)
                            .themedChip(t, fill: shown == l ? t.accent : (t.isPixel ? t.card : t.accentSoft), stroke: t.isPixel ? t.outline : nil)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                if shown == packs.level {
                    Text("Đang học \(shown)").font(currentUI.font(12, .bold)).foregroundStyle(t.subtext)
                } else {
                    Button("Học trình độ \(shown)") { packs.level = shown }
                        .help("Từ mới mỗi ngày sẽ lấy từ \(shown) thay cho \(packs.level)")
                }
            }
            .padding(.horizontal, 22)
            DailyCountRow().padding(.horizontal, 22)
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(packs.topics(shown)) { topic in TopicCard(topic: topic, open: $open) }
                }
                .padding(.horizontal, 22).padding(.bottom, 22)
            }
            .scrollIndicators(.hidden)
        }
    }
}

/// "Từ mới mỗi ngày": presets, a number of your own, and an off switch.
private struct DailyCountRow: View {
    @ObservedObject private var packs = PackStore.shared
    @ObservedObject private var vocab = VocabStore.shared
    @ObservedObject private var settings = AppSettings.shared
    @State private var custom = ""
    @FocusState private var typing: Bool
    private let presets = [2, 5, 10, 20]
    private var t: Theme { settings.palette }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("Từ mới mỗi ngày").font(currentUI.font(13, .bold))
                ForEach(presets, id: \.self) { n in
                    let on = packs.perDay == n
                    Button { typing = false; custom = ""; packs.perDay = n } label: {
                        Text("\(n)").font(currentUI.font(13, .bold))
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .foregroundStyle(on ? Color.white : t.accent)
                            .themedChip(t, fill: on ? t.accent : (t.isPixel ? t.card : t.accentSoft), stroke: t.isPixel ? t.outline : nil)
                    }
                    .buttonStyle(.plain)
                }
                // Drawn by hand: the system field turns black in dark mode, whatever the app's theme.
                TextField("", text: $custom, prompt: Text("Tự nhập").foregroundStyle(t.subtext))
                    .textFieldStyle(.plain).multilineTextAlignment(.center)
                    .font(currentUI.font(13, .bold)).foregroundStyle(t.text)
                    .padding(.horizontal, 8).padding(.vertical, 4).frame(width: 84)
                    .themedChip(t, fill: t.card, stroke: typing || !custom.isEmpty ? t.accent : (t.isPixel ? t.outline : t.border))
                    .focused($typing)
                    .onSubmit(commit)
                    .onChange(of: typing) { _, now in if !now { commit() } }
                    .help("Từ \(PackStore.perDayRange.lowerBound) đến \(PackStore.perDayRange.upperBound), rồi bấm Enter")
                Spacer(minLength: 0)
                Toggle("", isOn: $packs.daily).toggleStyle(.switch).controlSize(.small).labelsHidden()
                    .help("Bật hoặc tắt việc tự thêm từ mới")
            }
            .opacity(packs.daily ? 1 : 0.6)
            Text(note).font(currentUI.font(11)).foregroundStyle(t.subtext).fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { if !presets.contains(packs.perDay) { custom = "\(packs.perDay)" } }
    }

    private var note: String {
        if !packs.daily { return "Đang tắt: app không tự thêm từ mới." }
        if packs.isWaiting { return "Tạm ngừng thêm vì còn \(vocab.dueCount) từ chưa ôn. Ôn bớt thì app thêm tiếp." }
        return packs.perDay > 10 ? "Nhiều từ mới thì số thẻ phải ôn mỗi ngày cũng tăng nhanh sau vài tuần."
                                 : "Từ bạn tự lưu trong ngày cũng được tính vào số này."
    }

    /// Anything that isn't a number falls back to the current value.
    private func commit() {
        guard let n = Int(custom.trimmingCharacters(in: .whitespaces)) else {
            custom = presets.contains(packs.perDay) ? "" : "\(packs.perDay)"
            return
        }
        let v = min(max(n, PackStore.perDayRange.lowerBound), PackStore.perDayRange.upperBound)
        if packs.perDay != v { packs.perDay = v }
        custom = presets.contains(v) ? "" : "\(v)"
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
                Button { Speaker.shared.speak(word.example_de) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(word.example_de).multilineTextAlignment(.leading)
                        Image(systemName: "speaker.wave.1").font(.system(size: 9))
                    }
                    .font(currentUI.font(11)).foregroundStyle(t.subtext).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("Nghe câu ví dụ")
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
