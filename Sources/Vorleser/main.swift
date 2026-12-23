import AppKit
import SwiftUI

PixelFonts.register()
if CommandLine.arguments.contains(where: { ["--preview", "--preview-settings", "--lookup", "--is-german", "--doctor", "--probe-ax", "--marked"].contains($0) }) {
    AppSettings.persist = false
    VocabStore.persist = false
}

// Debug: `Vorleser --lookup Haus ging schön` prints parsed dictionary info and exits.
if let i = CommandLine.arguments.firstIndex(of: "--lookup") {
    let words = Array(CommandLine.arguments[(i + 1)...])
    Task {
        for w in words {
            let all = await Wiktionary.lookupAll(w).entries
            print("=== \(w): \(all.count) reading(s)")
            for info in all {
                print("--", info.lemma, info.partOfSpeech ?? "?", info.inflectionNotes.prefix(2), info.meanings.first ?? "")
            }
        }
        exit(0)
    }
    RunLoop.main.run()
}

// Debug: `Vorleser --doctor` prints the permission/installation diagnostics.
if CommandLine.arguments.contains("--doctor") {
    print(PermissionDoctor.report)
    exit(0)
}

// Debug: `Vorleser --is-german "text" …` prints whether auto mode would pop up.
// Debug: `Vorleser --marked Wort "Satz mit Wort." [en]` shows the sentence translation and the bracket gloss.
if let i = CommandLine.arguments.firstIndex(of: "--marked"), i + 2 < CommandLine.arguments.count {
    let a = CommandLine.arguments
    let lang: TargetLang = a.count > i + 3 && a[i + 3] == "en" ? .en : .vi
    Task {
        let m = await ContextSense.translateMarked(word: a[i + 1], sentence: a[i + 2], target: lang)
        print("sentence:", m?.sentence ?? "nil")
        print("gloss:", m?.gloss ?? "nil")
        let marked = a[i + 2].replacingOccurrences(of: a[i + 1], with: "[" + a[i + 1] + "]")
        let raw = await Translator.shared.translate(marked, to: lang.rawValue)
        print("raw marked:", raw?.text ?? "nil", "via", raw?.source ?? "?")
        exit(0)
    }
    RunLoop.main.run()
}

// Debug: `CFFIXED_USER_HOME=/tmp/x Vorleser --packs-days 3 [perDay]` simulates days of new words. Only with a throwaway home.
if let i = CommandLine.arguments.firstIndex(of: "--packs-days"), i + 1 < CommandLine.arguments.count,
   ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] != nil {
    let packs = PackStore.shared, vocab = VocabStore.shared
    if i + 2 < CommandLine.arguments.count, let n = Int(CommandLine.arguments[i + 2]) { packs.perDay = n }
    for day in 1...(Int(CommandLine.arguments[i + 1]) ?? 1) {
        UserDefaults.standard.removeObject(forKey: "packDay")
        let before = Set(vocab.words.map(\.id))
        packs.refill()
        packs.refill() // must not add twice on the same day
        print("day \(day): new", vocab.words.filter { !before.contains($0.id) }.map(\.display), "due", vocab.dueCount)
    }
    if let w = vocab.words.first {
        packs.markKnown(w)
        print("known \(w.display): back in notebook", vocab.contains(w.word), "total", vocab.words.count)
    }
    print("next", packs.upcoming(5).map { "\($0.display) = \($0.translation) [\($0.source ?? "")]" })
    exit(0)
}

// Debug: `Vorleser --probe-ax <pid>` reads that app's selection + surrounding sentence via AX.
if let i = CommandLine.arguments.firstIndex(of: "--probe-ax"), i + 1 < CommandLine.arguments.count,
   let pid = pid_t(CommandLine.arguments[i + 1]) {
    if let (s, ctx) = SelectionReader.readViaAX(pid: pid) {
        print("selected:", s)
        print("context:", ctx ?? "nil")
        print("german:", SelectionReader.normalize(s).map(SelectionReader.looksGerman) ?? false)
    } else { print("no selection via AX") }
    exit(0)
}

if let i = CommandLine.arguments.firstIndex(of: "--is-german") {
    // Same pipeline as auto mode: normalize first (drops URLs, numbers, emoji), then the language check.
    for t in CommandLine.arguments[(i + 1)...] {
        let ok = SelectionReader.normalize(t).map(SelectionReader.looksGerman) ?? false
        print(ok ? "DE " : "-- ", t)
    }
    exit(0)
}

// Debug: `Vorleser --ocr-check` checks how text lines from a screen capture are joined.
if CommandLine.arguments.contains("--ocr-check") {
    precondition(ScreenText.join(["Arztbesuch vor-", "legen."]) == "Arztbesuch vorlegen.")
    precondition(ScreenText.join(["Vor-", "und Nachname"]) == "Vor- und Nachname")
    precondition(ScreenText.join(["E-Mail-", "Adresse"]) == "E-Mail-Adresse")
    precondition(ScreenText.join(["Ich heiße", "Anna."]) == "Ich heiße Anna.")
    precondition(SelectionReader.normalize(ScreenText.join(["Kühlschrank"])) == "Kühlschrank")
    precondition(SelectionReader.normalize(ScreenText.join([])) == nil)
    precondition(SelectionReader.normalize(ScreenText.join(["12:30", "—"])) == nil)
    print("ocr-check ok")
    exit(0)
}

// Debug: `Vorleser --ocr image.png` prints the lines read from an image, then the text that would be looked up.
if let i = CommandLine.arguments.firstIndex(of: "--ocr"), i + 1 < CommandLine.arguments.count {
    let url = URL(fileURLWithPath: CommandLine.arguments[i + 1])
    Task {
        do {
            let lines = try await ScreenText.recognize(url)
            lines.forEach { print($0) }
            print("→", SelectionReader.normalize(ScreenText.join(lines)) ?? "nil")
            exit(0)
        } catch {
            print("ocr failed:", error)
            exit(1)
        }
    }
    RunLoop.main.run()
}

// Debug: `Vorleser --preview-settings out.png [pixel|night] [words]` renders the settings window.
if let i = CommandLine.arguments.firstIndex(of: "--preview-settings") {
    let args = Array(CommandLine.arguments[(i + 1)...])
    MainActor.assumeIsolated {
        AppSettings.shared.theme = args.contains("pixel") ? .pixel : (args.contains("night") ? .night : .milk)
        SettingsRouter.shared.tab = args.contains("packs") ? .packs : args.contains("words") ? .words : (args.contains("review") ? .review : .settings)
        let sample = VStack(spacing: 12) {
            Card(title: "🔊 Giọng đọc") {
                Text("Giọng Anna (Premium) · de-DE")
                Text("Mẹo: tải giọng Premium cho tự nhiên hơn 💕").font(currentUI.font(11)).foregroundStyle(AppSettings.shared.palette.subtext)
                Button("▶︎ Nghe thử") {}
            }
            Card(title: "🎀 Giao diện") { Text("Theme: Pixel ✦") }
        }.padding(22).pixelButtons(AppSettings.shared.palette)
        if args.contains("packs") {
            // Scroll views need a real (offscreen) window to draw.
            let w = NSWindow(contentRect: NSRect(x: -3000, y: 0, width: 560, height: 760), styleMask: [.borderless], backing: .buffered, defer: false)
            let v = NSHostingView(rootView: PacksView(open: "A1/Person & Familie").frame(width: 560, height: 760)
                .background(AppSettings.shared.palette.bgTop).foregroundStyle(AppSettings.shared.palette.text))
            w.appearance = NSAppearance(named: AppSettings.shared.palette.scheme == .dark ? .darkAqua : .aqua)
            w.contentView = v
            v.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            if let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                v.cacheDisplay(in: v.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[0]))
                print("wrote", args[0])
            }
            exit(0)
        }
        let r = ImageRenderer(content: args.contains("card")
            ? AnyView(sample.frame(width: 540).background(CheckerBackground(t: AppSettings.shared.palette, cell: 14)).font(AppSettings.shared.palette.isPixel ? .custom("VT323", size: 18) : nil))
            : AnyView(SettingsRootView().frame(width: 560, height: 760)))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: args[0]))
            print("wrote", args[0])
        }
    }
    exit(0)
}

// Debug: `Vorleser --preview out.png Haus [night] [en]` renders the lookup panel to a PNG.
if let i = CommandLine.arguments.firstIndex(of: "--preview") {
    let args = Array(CommandLine.arguments[(i + 1)...])
    Task { @MainActor in
        AppSettings.shared.theme = args.contains("pixel") ? .pixel : (args.contains("night") ? .night : .milk)
        AppSettings.shared.target = args.contains("en") ? .en : .vi
        let model = LookupModel()
        let ctx = CommandLine.arguments.firstIndex(of: "--context").map { CommandLine.arguments[$0 + 1] }
        model.load(args[1], context: ctx)
        try? await Task.sleep(for: .seconds(8))
        let r = ImageRenderer(content: LookupView(model: model, layout: PanelLayout(), onClose: {}))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: args[0]))
            print("wrote", args[0])
        }
        exit(0)
    }
    RunLoop.main.run()
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
if let i = CommandLine.arguments.firstIndex(of: "--demo"), i + 1 < CommandLine.arguments.count {
    let text = CommandLine.arguments[i + 1]
    let ctx = CommandLine.arguments.firstIndex(of: "--context").map { CommandLine.arguments[$0 + 1] }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { MainActor.assumeIsolated { delegate.debugPresent(text, context: ctx) } }
    if CommandLine.arguments.contains("--switch-lang") { // flip 🇻🇳/🇬🇧 rapidly to stress the panel layout
        for k in 0..<8 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4 + Double(k) * 0.35) {
                MainActor.assumeIsolated { delegate.debugSwitchLanguage() }
            }
        }
    }
}
app.run()
