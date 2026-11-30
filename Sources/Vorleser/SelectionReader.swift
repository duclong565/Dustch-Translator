import AppKit
import ApplicationServices
import NaturalLanguage

/// Reads the currently selected text in whatever app is frontmost.
enum SelectionReader {
    private static var enabledPIDs = Set<pid_t>()

    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func promptForTrust() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// AX first, then (optionally) simulated ⌘C with clipboard restore.
    /// completion(selectedText, surroundingText) — surrounding text only when the app exposes it.
    static func read(allowCopy: Bool, completion: @escaping (String?, String?) -> Void) {
        let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?"
        if let (s, ctx) = readViaAX() {
            vlog.notice("read via AX ok app=\(app, privacy: .public) len=\(s.count, privacy: .public) context=\(ctx?.count ?? -1, privacy: .public)")
            completion(s, ctx); return
        }
        vlog.notice("AX gave nothing app=\(app, privacy: .public) trusted=\(isTrusted, privacy: .public) allowCopy=\(allowCopy, privacy: .public)")
        guard allowCopy, isTrusted else { completion(nil, nil); return }
        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" {
            completion(nil, nil); return // ⌘C in Finder copies files, not text.
        }
        readViaCopy { s in
            vlog.notice("read via ⌘C app=\(app, privacy: .public) len=\(s?.count ?? -1, privacy: .public)")
            completion(s, nil)
        }
    }

    static func readViaAX() -> (String, String?)? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        return readViaAX(pid: app.processIdentifier)
    }

    static func readViaAX(pid: pid_t) -> (String, String?)? {
        let appEl = AXUIElementCreateApplication(pid)
        if !enabledPIDs.contains(pid) {
            // Chromium/Electron only expose their AX tree when asked.
            AXUIElementSetAttributeValue(appEl, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            enabledPIDs.insert(pid)
        }
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appEl, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let f = focused, CFGetTypeID(f) == AXUIElementGetTypeID() else { return nil }
        // Chromium browsers (Dia, Arc, Chrome…) often focus a child group whose selection is empty;
        // the selection lives on an ancestor, up to the web area.
        var el = f as! AXUIElement
        for _ in 0..<16 {
            if let s = selectedText(el) {
                // Only words/short phrases need context (to pick the right meaning).
                let wordLike = s.split(whereSeparator: { $0.isWhitespace }).count <= 3
                return (s, wordLike ? surroundingText(el, selected: s) : nil)
            }
            var parent: CFTypeRef?
            guard role(el) != "AXWebArea",
                  AXUIElementCopyAttributeValue(el, kAXParentAttribute as CFString, &parent) == .success,
                  let parent, CFGetTypeID(parent) == AXUIElementGetTypeID() else { break }
            el = parent as! AXUIElement
        }
        return nil
    }

    private static func role(_ el: AXUIElement) -> String? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(el, kAXRoleAttribute as CFString, &v) == .success ? v as? String : nil
    }

    /// kAXSelectedText, or the string of the selected text-marker range (web views).
    private static func selectedText(_ el: AXUIElement) -> String? {
        func nonEmpty(_ s: String?) -> String? {
            guard let s, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return s
        }
        var sel: CFTypeRef?
        if AXUIElementCopyAttributeValue(el, kAXSelectedTextAttribute as CFString, &sel) == .success,
           let s = nonEmpty(sel as? String) { return s }
        var mr: CFTypeRef?
        var out: CFTypeRef?
        if AXUIElementCopyAttributeValue(el, "AXSelectedTextMarkerRange" as CFString, &mr) == .success, let mr,
           AXUIElementCopyParameterizedAttributeValue(el, "AXStringForTextMarkerRange" as CFString, mr, &out) == .success {
            return nonEmpty(out as? String)
        }
        return nil
    }

    /// Text around the selection: the sentence (web views) or a chunk of the text field.
    private static func surroundingText(_ el: AXUIElement, selected: String) -> String? {
        func param(_ attr: String, _ arg: CFTypeRef) -> CFTypeRef? {
            var out: CFTypeRef?
            return AXUIElementCopyParameterizedAttributeValue(el, attr as CFString, arg, &out) == .success ? out : nil
        }
        // 1. WebKit / Chromium: text markers.
        var markerRange: CFTypeRef?
        if AXUIElementCopyAttributeValue(el, "AXSelectedTextMarkerRange" as CFString, &markerRange) == .success,
           let markerRange, let start = startMarker(of: markerRange, param) {
            for attr in ["AXSentenceTextMarkerRangeForTextMarker", "AXParagraphTextMarkerRangeForTextMarker", "AXLineTextMarkerRangeForTextMarker"] {
                if let r = param(attr, start), let str = param("AXStringForTextMarkerRange", r) as? String,
                   str.count > selected.count {
                    return str
                }
            }
        }
        // 2. Native text views: selected range + string around it.
        var rangeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success,
              let rv = rangeValue, CFGetTypeID(rv) == AXValueGetTypeID() else { return nil }
        var sel = CFRange()
        guard AXValueGetValue(rv as! AXValue, .cfRange, &sel) else { return nil }
        var countRef: CFTypeRef?
        var total = Int.max
        if AXUIElementCopyAttributeValue(el, kAXNumberOfCharactersAttribute as CFString, &countRef) == .success,
           let n = countRef as? Int { total = n }
        let loc = max(0, sel.location - 300)
        var chunk = CFRange(location: loc, length: min(sel.location + sel.length + 300, total) - loc)
        guard chunk.length > sel.length, let axRange = AXValueCreate(.cfRange, &chunk),
              let str = param(kAXStringForRangeParameterizedAttribute, axRange) as? String else { return nil }
        return str
    }

    /// WebKit answers AXStartTextMarkerForTextMarkerRange; Chromium doesn't, but the range can be split directly.
    private static func startMarker(of range: CFTypeRef, _ param: (String, CFTypeRef) -> CFTypeRef?) -> CFTypeRef? {
        if let m = param("AXStartTextMarkerForTextMarkerRange", range) { return m }
        guard CFGetTypeID(range) == AXTextMarkerRangeGetTypeID() else { return nil }
        return AXTextMarkerRangeCopyStartMarker(range as! AXTextMarkerRange)
    }

    private static func readViaCopy(completion: @escaping (String?) -> Void) {
        let pb = NSPasteboard.general
        let snapshot = pb.pasteboardItems?.map { item in
            item.types.compactMap { t in item.data(forType: t).map { (t, $0) } }
        } ?? []
        let before = pb.changeCount
        postCopy()

        var attempts = 0
        func poll() {
            attempts += 1
            if pb.changeCount != before {
                let s = pb.string(forType: .string)
                restore(snapshot, to: pb)
                completion(s)
            } else if attempts < 25 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03, execute: poll)
            } else {
                completion(nil)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04, execute: poll)
    }

    private static func restore(_ snapshot: [[(NSPasteboard.PasteboardType, Data)]], to pb: NSPasteboard) {
        pb.clearContents()
        guard !snapshot.isEmpty else { return }
        let items: [NSPasteboardItem] = snapshot.map { pairs in
            let item = NSPasteboardItem()
            for (t, d) in pairs { item.setData(d, forType: t) }
            return item
        }
        pb.writeObjects(items)
    }

    private static func postCopy() {
        let src = CGEventSource(stateID: .privateState)
        let kC: CGKeyCode = 8
        let down = CGEvent(keyboardEventSource: src, virtualKey: kC, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: kC, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cgAnnotatedSessionEventTap)
        up?.post(tap: .cgAnnotatedSessionEventTap)
    }

    /// Auto mode only pops up for German-looking text (not Vietnamese chats, English docs or code).
    /// Abbreviations every German letter/form uses — the file-name and ALL-CAPS rules would drop them.
    private static let germanAbbreviations: Set<String> = [
        "z.b", "d.h", "u.a", "usw", "bzw", "ca", "ggf", "evtl", "inkl", "zzgl", "nr", "str", "tel", "abs", "gem",
        "i.d.r", "u.u", "v.a", "z.t", "s.o", "s.u", "o.ä", "u.ä", "bzgl", "lt", "vgl", "mwst", "ust", "e.v", "gmbh",
        "ag", "aok", "tk", "iban", "bic", "abh", "kita", "hbf", "bhf", "öpnv", "kfz", "lkw", "pkw", "plz", "bafög",
        "agb", "dsgvo", "eu", "brd", "ard", "zdf", "db", "vhs", "ihk", "hwk", "azubi", "uni", "wg", "dm", "bab",
    ]

    /// Texts the user looked up with the hotkey after auto mode skipped them — trust them next time.
    private static let overridesKey = "alwaysGerman"
    static func rememberAsGerman(_ t: String) {
        guard t.split(separator: " ").count <= 4 else { return }
        var list = UserDefaults.standard.stringArray(forKey: overridesKey) ?? []
        let l = t.lowercased()
        guard !list.contains(l) else { return }
        list.append(l)
        UserDefaults.standard.set(Array(list.suffix(300)), forKey: overridesKey)
    }

    static func looksGerman(_ t: String) -> Bool {
        let key = t.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        if germanAbbreviations.contains(key) { return true }
        if (UserDefaults.standard.stringArray(forKey: overridesKey) ?? []).contains(t.lowercased()) { return true }
        // Code: braces, operators, foo.bar( / foo() calls. Plain prose may have ( ) ; — "der Hund (Hunde)".
        if t.range(of: #"[{}<>=$\\|`]|->|::|&&|\w\.\w+\(|\w\(\)|;$"#, options: .regularExpression) != nil { return false }
        // Single tokens: snake_case, camelCase, @handles, #tags
        if !t.contains(" "), t.range(of: #"\w_\w|[a-z][A-Z]|^[@#]"#, options: .regularExpression) != nil { return false }
        // File names (README.md) and ALL-CAPS tags (TODO, NASA)
        if t.range(of: #"^\S+\.[A-Za-z0-9]{1,5}$"#, options: .regularExpression) != nil { return false }
        if t.count >= 2, t == t.uppercased(), t.rangeOfCharacter(from: .lowercaseLetters) == nil,
           t.rangeOfCharacter(from: .letters) != nil, !t.contains(" ") { return false }
        // Letters only Vietnamese uses (ă đ ơ ư + tone marks German never has).
        let vietnamese = "[ăđơưạảấầẩẫậắằẳẵặẹẻẽếềểễệỉịĩọỏốồổỗộớờởỡợụủũứừửữựỳỵỷỹ]"
        if t.range(of: vietnamese, options: [.regularExpression, .caseInsensitive]) != nil { return false }

        let r = NLLanguageRecognizer()
        r.languageConstraints = [.german, .english, .vietnamese, .french, .dutch]
        r.processString(t)
        let h = r.languageHypotheses(withMaximum: 5)
        if (h[.vietnamese] ?? 0) > 0.6 { return false } // "xin chào", "anh"

        let words = t.split(separator: " ").map(String.init)
        if words.count < 3 {
            // Too short for language ID — ask the spell checkers: English-only words aren't German.
            let sc = NSSpellChecker.shared
            func valid(_ w: String, _ lang: String) -> Bool {
                sc.checkSpelling(of: w, startingAt: 0, language: lang, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
            }
            let englishWords: Set<String> = ["the", "and", "of", "is", "are", "you", "he", "she", "we", "they", "this",
                                             "that", "with", "for", "i", "my", "your", "hello", "hi", "yes", "no", "ok",
                                             "on", "at", "it", "to", "be", "by", "or", "of", "time", "get", "make", "do",
                                             "go", "good", "new", "please", "thanks", "thank", "what", "how", "why"]
            var german = 0, english = 0
            for w in words {
                let lw = w.lowercased()
                if englishWords.contains(lw) { english += 1; continue }
                let de = valid(w, "de"), en = valid(w, "en")
                if de && !en { german += 1 } else if en && !de { english += 1 } else if de && en { german += 1 }
            }
            // Unknown words (typos, rare compounds) stay allowed; anything clearly English is skipped.
            return english == 0 || german > english
        }
        return r.dominantLanguage == .german || (h[.german] ?? 0) > 0.35
    }

    /// Tidy a raw selection; nil when it doesn't look like readable text.
    static func normalize(_ raw: String) -> String? {
        var t = raw.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let edge = CharacterSet(charactersIn: "„“”\"'‚‘’«»‹›.,;:!?()[]{}…–—-•*·")
        if !t.contains(" ") { t = t.trimmingCharacters(in: edge) }
        else { t = t.trimmingCharacters(in: CharacterSet(charactersIn: "„“”\"‚‘’«»‹›()[]{}•*")) }
        t = t.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, t.count <= 800,
              t.count >= 2, t.rangeOfCharacter(from: .letters) != nil,
              !t.hasPrefix("http://"), !t.hasPrefix("https://"),
              !t.hasPrefix("/"), !t.hasPrefix("~/") else { return nil }
        return t
    }
}

/// Watches global mouse events to detect "user just selected text".
final class SelectionWatcher {
    var onSelectionGesture: ((NSPoint, Bool) -> Void)? // point, isMultiClick
    var onMouseDown: ((NSPoint) -> Void)?
    var onEscape: (() -> Void)?

    private var monitors: [Any] = []
    private var downPoint: NSPoint = .zero
    private(set) var isRunning = false

    func start() {
        stop()
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            let p = NSEvent.mouseLocation
            self?.downPoint = p
            self?.onMouseDown?(p)
        } as Any)
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] e in
            guard let self else { return }
            let p = NSEvent.mouseLocation
            let dragged = hypot(p.x - self.downPoint.x, p.y - self.downPoint.y) > 5
            let multiClick = e.clickCount >= 2
            guard dragged || multiClick else { return }
            // Give the app a beat to update its selection.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self.onSelectionGesture?(p, multiClick) }
        } as Any)
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] e in
            if e.keyCode == 53 { self?.onEscape?() }
        } as Any)
        isRunning = true
        vlog.notice("watcher started, monitors=\(self.monitors.count, privacy: .public)")
    }

    func stop() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
        isRunning = false
    }
}
