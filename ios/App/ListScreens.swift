import SwiftUI

struct PacksScreen: View {
    @ObservedObject private var packs = PackStore.shared
    @ObservedObject private var vocab = VocabStore.shared
    @Environment(\.palette) private var p
    /// Looking at a level is not the same as learning it.
    @State private var shown = PackStore.shared.level

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Trình độ", selection: $shown) {
                        ForEach(PackStore.levels, id: \.self) { Text($0 == packs.level ? "\($0) ✓" : $0) }
                    }
                    .pickerStyle(.segmented)
                    if shown != packs.level { Button("Học trình độ \(shown) thay cho \(packs.level)") { packs.level = shown } }
                    Toggle("Tự thêm từ mới mỗi ngày", isOn: $packs.daily)
                    if packs.daily {
                        Stepper("\(packs.perDay) từ mỗi ngày", value: $packs.perDay, in: PackStore.perDayRange)
                        HStack {
                            ForEach([2, 5, 10, 20], id: \.self) { n in
                                Button("\(n)") { packs.perDay = n }
                                    .font(p.font(15, .bold)).frame(maxWidth: .infinity, minHeight: 36)
                                    .foregroundStyle(packs.perDay == n ? p.onAccent : p.die)
                                    .background(packs.perDay == n ? p.die : p.die.opacity(0.15), in: .capsule)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } footer: {
                    if packs.isWaiting { Text("Tạm ngừng thêm vì còn \(vocab.dueCount) từ chưa ôn. Ôn bớt thì app thêm tiếp.").foregroundStyle(p.sub) }
                }
                .listRowBackground(p.card)
                Section {
                    ForEach(packs.topics(shown)) { t in
                        NavigationLink { TopicScreen(topic: t) } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(t.topic_vi).font(p.font(16, .bold))
                                    Text(t.topic).font(p.font(13, .regular)).foregroundStyle(p.sub)
                                }
                                Spacer()
                                Text("\(packs.learned(t))/\(t.words.count)").font(p.font(14, .bold)).foregroundStyle(p.sub)
                            }
                            .opacity(packs.isOn(t) ? 1 : 0.5)
                        }
                    }
                }
                .listRowBackground(p.card)
            }
            .scrollContentBackground(.hidden).screen(p)
            .navigationTitle("Kho từ")
        }
    }
}

struct TopicScreen: View {
    let topic: PackTopic
    @ObservedObject private var packs = PackStore.shared
    @ObservedObject private var vocab = VocabStore.shared
    @Environment(\.palette) private var p

    var body: some View {
        List {
            Section { Toggle("Lấy từ mới từ chủ đề này", isOn: Binding(get: { packs.isOn(topic) }, set: { packs.setTopic(topic, on: $0) })) }
                .listRowBackground(p.card)
            Section {
                ForEach(topic.words) { w in
                    VStack(alignment: .leading, spacing: 6) {
                        Button { Speaker.shared.speak([w.article, VocabStore.key(w.word)].compactMap { $0 }.joined(separator: " ")) } label: {
                            HStack(alignment: .firstTextBaseline) {
                                WordTitle(article: w.article, word: w.word, size: 17)
                                Spacer()
                                Image(systemName: "speaker.wave.2.fill").foregroundStyle(p.die)
                            }
                            .contentShape(Rectangle())
                        }
                        Text(w.meaning_vi).font(p.font(15, .semibold))
                        Button { Speaker.shared.speak(w.example_de) } label: {
                            Text("\(w.example_de) \(Image(systemName: "speaker.wave.1"))").font(p.font(14, .regular)).multilineTextAlignment(.leading)
                        }
                        Text(w.example_vi).font(p.font(13, .regular)).foregroundStyle(p.sub)
                        if vocab.contains(w.word) {
                            Text("Đang học").font(p.font(13, .bold)).foregroundStyle(p.die)
                        } else {
                            HStack(spacing: 10) {
                                if !packs.isKnown(w) { chip("Học") { packs.learn(w, in: topic) } }
                                chip(packs.isKnown(w) ? "Biết rồi ✓" : "Biết rồi") { packs.toggleKnown(w) }
                            }
                        }
                    }
                    .buttonStyle(.plain).padding(.vertical, 4)
                }
            }
            .listRowBackground(p.card)
        }
        .scrollContentBackground(.hidden).screen(p)
        .navigationTitle(topic.topic_vi).navigationBarTitleDisplayMode(.inline)
    }

    private func chip(_ s: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(s).font(p.font(14, .bold)).foregroundStyle(p.die).padding(.horizontal, 16).frame(minHeight: 36)
                .background(p.die.opacity(0.15), in: .capsule)
        }
    }
}

struct WordsScreen: View {
    @ObservedObject private var vocab = VocabStore.shared
    @Environment(\.palette) private var p
    @State private var query = ""
    private var shown: [SavedWord] {
        query.isEmpty ? vocab.words : vocab.words.filter {
            $0.word.localizedCaseInsensitiveContains(query) || $0.translation.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(shown) { w in
                    Button { Speaker.shared.speak(w.display) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                WordTitle(article: w.article, word: w.word, size: 17)
                                Text(w.translation).font(p.font(14, .regular)).foregroundStyle(p.sub)
                            }
                            Spacer()
                            Text(["🌰", "🌱", "🌷", "🌷", "🌷", "🌸"][min(w.box ?? 0, 5)])
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        // A word from the lists would come back tomorrow, so deleting it also marks it as done there.
                        Button("Xoá", role: .destructive) { if w.source != nil { PackStore.shared.markKnown(w) } else { vocab.remove(w) } }
                    }
                }
                .listRowBackground(p.card)
            }
            .overlay { if shown.isEmpty { ContentUnavailableView(query.isEmpty ? "Sổ từ còn trống" : "Không tìm thấy", systemImage: "heart") } }
            .scrollContentBackground(.hidden).screen(p)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Tìm từ hoặc nghĩa")
            .navigationTitle("Sổ từ")
        }
    }
}

struct SettingsScreen: View {
    @AppStorage("theme") private var theme = "milk"
    @AppStorage("rate") private var rate = 0.45
    @Environment(\.palette) private var p

    var body: some View {
        NavigationStack {
            Form {
                Section("Giao diện") {
                    Picker("Theme", selection: $theme) {
                        Text("Hồng sữa").tag("milk"); Text("Hồng đêm").tag("night"); Text("Pixel").tag("pixel")
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(p.card)
                Section("Giọng đọc") {
                    Slider(value: $rate, in: 0.3...0.55) { Text("Tốc độ") } minimumValueLabel: { Text("🐢") } maximumValueLabel: { Text("🐇") }
                    Button("Nghe thử") { Speaker.shared.speak("Guten Tag! Ich lerne Deutsch.") }
                }
                .listRowBackground(p.card)
                Section("Widget") {
                    Text("Màn hình chính: nhấn giữ chỗ trống, bấm Sửa, Thêm widget, rồi tìm Vorleser.")
                    Text("Màn hình khoá: nhấn giữ màn hình khoá, bấm Tuỳ chỉnh, chọn màn hình khoá, rồi thêm widget Vorleser.")
                }
                .listRowBackground(p.card)
            }
            .scrollContentBackground(.hidden).screen(p)
            .navigationTitle("Cài đặt")
        }
    }
}
