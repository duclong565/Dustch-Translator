import AppKit
import Carbon
import Combine
import SwiftUI
import WidgetKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = AppSettings.shared
    private var statusItem: NSStatusItem!
    private let model = LookupModel()
    private lazy var panel = LookupPanelController(model: model)
    private let bubble = BubbleController()
    private let watcher = SelectionWatcher()
    private var hotKey: HotKey?
    private var translateHotKey: HotKey?
    private var captureHotKey: HotKey?
    /// The crosshair is up: its drag must not count as a text selection.
    private var capturing = false
    private var ocrReady = false
    private var settingsWindow: NSWindow?
    private var trustTimer: Timer?
    private var lastText = ""
    private var lastTime = Date.distantPast
    private var cancellables = Set<AnyCancellable>()
    /// Last selection auto mode skipped as "not German" — offered in the menu so a skip is never a mystery.
    private var lastSkipped: (text: String, context: String?, point: NSPoint, at: Date)?
    private var lastSkipHint = Date.distantPast
    private var dayTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        vlog.notice("launch: trusted=\(SelectionReader.isTrusted, privacy: .public) mode=\(self.settings.mode.rawValue, privacy: .public) paused=\(self.settings.paused, privacy: .public)")
        setupStatusItem()

        hotKey = HotKey(keyCode: kVK_ANSI_D, modifiers: controlKey | optionKey, id: 1) { [weak self] in
            self?.lookupFromHotkey()
        }
        translateHotKey = HotKey(keyCode: kVK_ANSI_T, modifiers: controlKey | optionKey, id: 2) { [weak self] in
            self?.lookupFromHotkey(speak: false)
        }
        captureHotKey = HotKey(keyCode: kVK_ANSI_S, modifiers: controlKey | optionKey, id: 3) { [weak self] in
            self?.captureAndLookUp()
        }
        // The first OCR on a Mac takes ~25 s: get it over with before it's needed. Any image will do.
        Task {
            if let icon = Bundle.main.url(forResource: "AppIcon", withExtension: "icns") { _ = try? await ScreenText.recognize(icon) }
            ocrReady = true
            vlog.notice("ocr: ready")
        }

        watcher.onSelectionGesture = { [weak self] p, multi in self?.handleSelectionGesture(at: p, multiClick: multi) }
        if settings.useAI { ContextSense.prewarm() }
        NotificationCenter.default.addObserver(forName: .vorleserOpenSettings, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.openSettings(tab: .settings) }
        }
        Updater.shared.start()
        watcher.onMouseDown = { [weak self] p in
            self?.panel.handleOutsideClick(p)
            self?.bubble.handleOutsideClick(p)
        }
        watcher.onEscape = { [weak self] in
            self?.panel.hide()
            self?.bubble.hide()
            Speaker.shared.stop()
        }

        vlog.notice("bundle: \(PermissionDoctor.bundleURL.path, privacy: .public) translocated=\(PermissionDoctor.isTranslocated, privacy: .public)")
        if PermissionDoctor.needsMove {
            // Running from Downloads / a translocated copy: permissions won't stick. Offer to fix first.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { PermissionDoctor.offerMoveIfNeeded() }
        }

        if SelectionReader.isTrusted {
            watcher.start()
        } else {
            if !PermissionDoctor.needsMove { SelectionReader.promptForTrust() }
            // Start watching as soon as the permission is granted.
            trustTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] timer in
                guard SelectionReader.isTrusted else { return }
                timer.invalidate()
                vlog.notice("accessibility granted → starting watcher")
                Task { @MainActor in self?.watcher.start() }
            }
        }

        restartWidgetAfterUpdate()
        VocabStore.shared.syncWidgetTheme(settings.theme.rawValue)
        PackStore.shared.refill()
        settings.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.updateStatusIcon()
                self.syncSettingsAppearance()
                VocabStore.shared.syncWidgetTheme(self.settings.theme.rawValue)
            }
        }.store(in: &cancellables)
        dayTimer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { _ in
            MainActor.assumeIsolated { PackStore.shared.refill() } // a new day brings new words
        }

        if !settings.onboarded || !SelectionReader.isTrusted {
            settings.onboarded = true
            openSettings(tab: .settings)
        }
    }

    /// After an update the old widget process keeps running, and macOS then refuses to redraw the widget
    /// ("Bundle version did not match"). Stop it once per new build; the system starts the new one by itself.
    private func restartWidgetAfterUpdate() {
        guard PermissionDoctor.isAppBundle, let exe = Bundle.main.executableURL,
              let date = (try? FileManager.default.attributesOfItem(atPath: exe.path))?[.modificationDate] as? Date else { return }
        let build = "\(Updater.version) \(Int(date.timeIntervalSince1970))"
        guard UserDefaults.standard.string(forKey: "widgetBuild") != build else { return }
        UserDefaults.standard.set(build, forKey: "widgetBuild")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        p.arguments = ["-U", "\(getuid())", "-x", "VorleserWidget"]
        try? p.run()
        p.waitUntilExit()
        vlog.notice("widget: new build, old process stopped=\(p.terminationStatus == 0, privacy: .public)")
        // Give the system a moment to notice the new bundle before asking for a redraw.
        for delay in [2.0, 10.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { WidgetCenter.shared.reloadAllTimelines() }
        }
    }

    /// vorleser://review: the desktop widget was clicked.
    func application(_ application: NSApplication, open urls: [URL]) {
        if urls.contains(where: { $0.scheme == "vorleser" }) { openSettings(tab: .review) }
    }

    // MARK: Selection handling

    private func handleSelectionGesture(at p: NSPoint, multiClick: Bool) {
        vlog.debug("selection gesture paused=\(self.settings.paused, privacy: .public) mode=\(self.settings.mode.rawValue, privacy: .public)")
        guard !capturing, !settings.paused, settings.mode != .hotkeyOnly else { return }
        SelectionReader.read(allowCopy: settings.copyFallback) { [weak self] raw, around in
            guard let self else { return }
            guard let raw, let text = SelectionReader.normalize(raw) else {
                vlog.notice("auto: no usable selection (raw len=\(raw?.count ?? -1, privacy: .public))")
                return
            }
            // Same text again within a few seconds is usually a stale selection (window drag…),
            // unless the user deliberately double-clicked it again.
            if text == self.lastText, !multiClick, Date().timeIntervalSince(self.lastTime) < 5 { return }
            if self.settings.germanOnly, !SelectionReader.looksGerman(text) {
                vlog.notice("auto: skipped non-German selection len=\(text.count, privacy: .public)")
                self.noteSkipped(text, context: around, at: p)
                return
            }
            switch self.settings.mode {
            case .instant:
                self.present(text, context: around, at: p, speak: self.settings.autoSpeak)
            case .bubble:
                self.lastText = text
                self.lastTime = Date()
                self.bubble.show(at: p,
                                 onSpeak: { [weak self] in self?.present(text, context: around, at: p, speak: true) },
                                 onTranslate: { [weak self] in self?.present(text, context: around, at: p, speak: false) })
            case .hotkeyOnly:
                break
            }
        }
    }

    private func lookupFromHotkey(speak: Bool = true) {
        vlog.notice("hotkey pressed speak=\(speak, privacy: .public) trusted=\(SelectionReader.isTrusted, privacy: .public)")
        let p = NSEvent.mouseLocation
        SelectionReader.read(allowCopy: true) { [weak self] raw, around in
            guard let self else { return }
            guard let raw, let text = SelectionReader.normalize(raw) else {
                vlog.notice("hotkey: no usable selection (raw len=\(raw?.count ?? -1, privacy: .public))")
                // Explain instead of a bare beep.
                if !SelectionReader.isTrusted {
                    self.bubble.showHint("🔒 Vorleser chưa có quyền Trợ năng", button: "Sửa", at: p, duration: 6) { [weak self] in
                        self?.openSettings(tab: .settings)
                    }
                } else {
                    self.bubble.showHint("🙈 Chưa thấy chữ nào được bôi đen", button: "Chụp vùng này", at: p, duration: 6) { [weak self] in
                        self?.captureAndLookUp()
                    }
                }
                return
            }
            // Looked up right after auto mode skipped it → the filter was wrong; trust this text next time.
            if let s = self.lastSkipped, s.text == text { SelectionReader.rememberAsGerman(text); self.lastSkipped = nil }
            self.present(text, context: around, at: p, speak: speak)
        }
    }

    /// ⌃⌥S: drag a frame around text that can't be selected, read it, look it up.
    @objc private func captureAndLookUp() {
        guard !capturing else { return }
        guard CGPreflightScreenCaptureAccess() else {
            vlog.notice("capture: no screen recording permission")
            CGRequestScreenCaptureAccess()
            bubble.showHint("🔒 Cần quyền Ghi màn hình (bật xong hãy mở lại Vorleser)", button: "Mở Cài đặt",
                            at: NSEvent.mouseLocation, duration: 8) { ScreenText.openPermissionSettings() }
            return
        }
        capturing = true
        bubble.hide()
        Task {
            // screencapture sends the shot to the clipboard while ⌃ is held, and ⌃ is part of our hotkey.
            while !NSEvent.modifierFlags.isDisjoint(with: [.control, .option]) { try? await Task.sleep(for: .milliseconds(20)) }
            let shot = await ScreenText.captureRegion()
            let p = NSEvent.mouseLocation
            defer { if let shot { try? FileManager.default.removeItem(at: shot) } }
            // Esc in mid-drag: the button is still down. The watcher reports a drag 0.12 s after mouse-up.
            while NSEvent.pressedMouseButtons & 1 != 0 { try? await Task.sleep(for: .milliseconds(20)) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.capturing = false }
            guard let shot else { return }

            if !ocrReady { bubble.showHint("⏳ Đang chuẩn bị nhận chữ lần đầu, chờ chút nhé", at: p, duration: 30) }
            var raw = ""
            do { raw = ScreenText.join(try await ScreenText.recognize(shot)) } catch {
                vlog.error("capture: OCR failed: \(error.localizedDescription, privacy: .public)")
            }
            vlog.notice("capture: read len=\(raw.count, privacy: .public)")
            if raw.count > 800 { // normalize's limit
                bubble.showHint("✂️ Nhiều chữ quá, chọn vùng nhỏ hơn nhé", at: p)
            } else if let text = SelectionReader.normalize(raw) {
                present(text, at: p, speak: settings.autoSpeak)
            } else {
                bubble.showHint("🙈 Không thấy chữ, thử kéo khung sát chữ hơn nhé", at: p)
            }
        }
    }

    /// Auto mode skipped a selection: blink the menu bar icon, and (sparingly) say so with a "look it up" button.
    private func noteSkipped(_ text: String, context: String?, at p: NSPoint) {
        lastSkipped = (text, context, p, Date())
        blinkStatusIcon()
        let shown = UserDefaults.standard.integer(forKey: "skipHintsShown")
        guard shown < 12, Date().timeIntervalSince(lastSkipHint) > 60 else { return }
        lastSkipHint = Date()
        UserDefaults.standard.set(shown + 1, forKey: "skipHintsShown")
        bubble.showHint("🙈 Hình như không phải tiếng Đức", button: "Tra luôn", at: p) { [weak self] in
            self?.lookUpSkipped()
        }
    }

    private func lookUpSkipped() {
        guard let s = lastSkipped else { return }
        SelectionReader.rememberAsGerman(s.text)
        lastSkipped = nil
        present(s.text, context: s.context, at: s.point, speak: settings.autoSpeak)
    }

    @objc private func menuLookUpSkipped() { lookUpSkipped() }

    private func blinkStatusIcon() {
        guard let button = statusItem.button else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.18
            button.animator().alphaValue = 0.25
        }, completionHandler: {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.25
                button.animator().alphaValue = 1
            }
        })
    }

    /// Debug hook: `Vorleser --demo "Text"` opens the panel mid-screen after launch.
    func debugPresent(_ text: String, context: String? = nil) {
        let f = NSScreen.main?.visibleFrame ?? .zero
        present(text, context: context, at: NSPoint(x: f.midX - 180, y: f.midY + 200), speak: false)
    }

    func debugSwitchLanguage() { model.switchTarget(settings.target == .vi ? .en : .vi) }

    private func present(_ text: String, context: String? = nil, at p: NSPoint, speak: Bool) {
        vlog.notice("present len=\(text.count, privacy: .public) speak=\(speak, privacy: .public) context=\(context?.count ?? -1, privacy: .public)")
        lastText = text
        lastTime = Date()
        bubble.hide()
        let keepPosition = model.pinned && panel.isVisible
        if !keepPosition { model.pinned = false }
        model.start(text, context: context.flatMap { ContextSense.sentence(containing: text, in: $0) })
        panel.show(near: p, keepPosition: keepPosition)
        if speak { Speaker.shared.speak(text) }
        History.add(text)
    }

    // MARK: Menu bar

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusIcon()
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    private func updateStatusIcon() {
        if settings.palette.isPixel, !settings.paused, let img = NSImage.pixelHeart(settings.palette) {
            img.isTemplate = false
            statusItem.button?.image = img
            statusItem.button?.toolTip = "vorleser.exe ♥"
            return
        }
        let name = settings.paused ? "character.bubble" : "character.bubble.fill"
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
            .applying(.init(paletteColors: [settings.paused ? .secondaryLabelColor : .vorleserPink]))
        let img = NSImage(systemSymbolName: name, accessibilityDescription: "Vorleser")?.withSymbolConfiguration(config)
        img?.isTemplate = false
        statusItem.button?.image = img
        statusItem.button?.toolTip = "Vorleser — bôi đen để nghe tiếng Đức"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let title = NSMenuItem(title: "🌸 Vorleser \(Updater.version)", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        if let s = lastSkipped, Date().timeIntervalSince(s.at) < 600 {
            let shown = s.text.count > 28 ? String(s.text.prefix(28)) + "…" : s.text
            let it = NSMenuItem(title: "🙈 Vừa bỏ qua „\(shown)“ — Tra", action: #selector(menuLookUpSkipped), keyEquivalent: "")
            it.toolTip = "Bị bỏ qua vì trông không giống tiếng Đức. Bấm để tra; lần sau Vorleser sẽ nhớ."
            it.target = self
            menu.addItem(it)
        }
        menu.addItem(.separator())

        let lookup = NSMenuItem(title: "Tra chữ đang bôi đen", action: #selector(menuLookup), keyEquivalent: "d")
        lookup.keyEquivalentModifierMask = [.control, .option]
        lookup.target = self
        menu.addItem(lookup)

        let translateOnly = NSMenuItem(title: "Chỉ dịch (không đọc)", action: #selector(menuTranslate), keyEquivalent: "t")
        translateOnly.keyEquivalentModifierMask = [.control, .option]
        translateOnly.target = self
        menu.addItem(translateOnly)

        let capture = NSMenuItem(title: "Chụp vùng để dịch", action: #selector(captureAndLookUp), keyEquivalent: "s")
        capture.keyEquivalentModifierMask = [.control, .option]
        capture.target = self
        menu.addItem(capture)

        let langItem = NSMenuItem(title: "Dịch sang", action: nil, keyEquivalent: "")
        let langMenu = NSMenu()
        for l in TargetLang.allCases {
            let it = NSMenuItem(title: l.label, action: #selector(selectLang(_:)), keyEquivalent: "")
            it.representedObject = l.rawValue
            it.state = settings.target == l ? .on : .off
            it.target = self
            langMenu.addItem(it)
        }
        langItem.submenu = langMenu
        menu.addItem(langItem)

        let pause = NSMenuItem(title: "Tạm dừng tự động", action: #selector(togglePause), keyEquivalent: "")
        pause.state = settings.paused ? .on : .off
        pause.target = self
        menu.addItem(pause)

        let modeItem = NSMenuItem(title: "Chế độ", action: nil, keyEquivalent: "")
        let modeMenu = NSMenu()
        for m in TriggerMode.allCases {
            let it = NSMenuItem(title: m.label, action: #selector(selectMode(_:)), keyEquivalent: "")
            it.representedObject = m.rawValue
            it.state = settings.mode == m ? .on : .off
            it.target = self
            modeMenu.addItem(it)
        }
        modeItem.submenu = modeMenu
        menu.addItem(modeItem)

        let recent = NSMenuItem(title: "Gần đây", action: nil, keyEquivalent: "")
        let recentMenu = NSMenu()
        let items = History.items
        if items.isEmpty {
            let e = NSMenuItem(title: "Chưa có gì 🌷", action: nil, keyEquivalent: "")
            e.isEnabled = false
            recentMenu.addItem(e)
        } else {
            for h in items {
                let shown = h.count > 40 ? String(h.prefix(40)) + "…" : h
                let it = NSMenuItem(title: shown, action: #selector(openRecent(_:)), keyEquivalent: "")
                it.representedObject = h
                it.target = self
                recentMenu.addItem(it)
            }
            recentMenu.addItem(.separator())
            let clear = NSMenuItem(title: "Xoá lịch sử", action: #selector(clearHistory), keyEquivalent: "")
            clear.target = self
            recentMenu.addItem(clear)
        }
        recent.submenu = recentMenu
        menu.addItem(recent)

        menu.addItem(.separator())
        let due = VocabStore.shared.dueCount
        let reviewTitle = due > 0 ? "Ôn tập 🃏 — \(due) từ đến hạn" : "Ôn tập 🃏"
        for (title, tab, key) in [("Kho từ 📚", SettingsTab.packs, "k"), ("Sổ từ 💗", .words, "w"), (reviewTitle, .review, "r"), ("Cài đặt…", .settings, ",")] {
            let it = NSMenuItem(title: title, action: #selector(openTab(_:)), keyEquivalent: key)
            it.representedObject = tab.rawValue
            it.target = self
            menu.addItem(it)
        }
        if !SelectionReader.isTrusted {
            let warn = NSMenuItem(title: "⚠️ Cấp quyền Trợ năng…", action: #selector(openAX), keyEquivalent: "")
            warn.target = self
            menu.addItem(warn)
            let fix = NSMenuItem(title: "Đã bật mà vẫn không được? Sửa quyền…", action: #selector(fixAX), keyEquivalent: "")
            fix.target = self
            menu.addItem(fix)
        }
        if Updater.shared.isAvailable {
            let upd = NSMenuItem(title: "Kiểm tra cập nhật…", action: #selector(checkUpdates), keyEquivalent: "")
            upd.target = self
            menu.addItem(upd)
        }
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Thoát", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    @objc private func menuLookup() {
        // Menu click moves focus; give the previous app a moment to come back.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.lookupFromHotkey() }
    }

    @objc private func menuTranslate() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.lookupFromHotkey(speak: false) }
    }

    @objc private func selectLang(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let l = TargetLang(rawValue: raw) { model.switchTarget(l) }
    }

    @objc private func fixAX() { openSettings(tab: .settings) }

    @objc private func checkUpdates() { Updater.shared.checkForUpdates() }

    @objc private func togglePause() { settings.paused.toggle() }

    @objc private func selectMode(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let m = TriggerMode(rawValue: raw) { settings.mode = m }
    }

    @objc private func openRecent(_ sender: NSMenuItem) {
        guard let text = sender.representedObject as? String else { return }
        let screen = NSScreen.main?.visibleFrame ?? .zero
        present(text, at: NSPoint(x: screen.maxX - 420, y: screen.maxY - 10), speak: true)
    }

    @objc private func clearHistory() { History.clear() }

    @objc private func openTab(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let tab = SettingsTab(rawValue: raw) { openSettings(tab: tab) }
    }

    @objc private func openAX() {
        SelectionReader.promptForTrust()
        SelectionReader.openAccessibilitySettings()
    }

    // MARK: Settings window

    /// System controls (text fields, switches) follow the app's theme, not the Mac's dark mode.
    private func syncSettingsAppearance() {
        settingsWindow?.appearance = NSAppearance(named: settings.palette.scheme == .dark ? .darkAqua : .aqua)
    }

    private func openSettings(tab: SettingsTab) {
        SettingsRouter.shared.tab = tab
        if settingsWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 660),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: SettingsRootView())
            w.center()
            settingsWindow = w
        }
        syncSettingsAppearance()
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
