import AppKit
import SwiftUI

PixelFonts.register()
if CommandLine.arguments.contains(where: { ["--preview", "--preview-settings", "--lookup", "--is-german", "--doctor", "--probe-ax", "--marked"].contains($0) }) {
    AppSettings.persist = false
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

// Debug: `Vorleser --preview-settings out.png [pixel|night] [words]` renders the settings window.
if let i = CommandLine.arguments.firstIndex(of: "--preview-settings") {
    let args = Array(CommandLine.arguments[(i + 1)...])
    MainActor.assumeIsolated {
        AppSettings.shared.theme = args.contains("pixel") ? .pixel : (args.contains("night") ? .night : .milk)
        SettingsRouter.shared.tab = args.contains("words") ? .words : (args.contains("review") ? .review : .settings)
        let sample = VStack(spacing: 12) {
            Card(title: "🔊 Giọng đọc") {
                Text("Giọng Anna (Premium) · de-DE")
                Text("Mẹo: tải giọng Premium cho tự nhiên hơn 💕").font(currentUI.font(11)).foregroundStyle(AppSettings.shared.palette.subtext)
                Button("▶︎ Nghe thử") {}
            }
            Card(title: "🎀 Giao diện") { Text("Theme: Pixel ✦") }
        }.padding(22).pixelButtons(AppSettings.shared.palette)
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
