import AppKit
import Darwin

/// Diagnoses and repairs the usual "I enabled Accessibility but it still asks" problems on other Macs:
/// - App Translocation: a quarantined app opened from Downloads runs from a random read-only copy,
///   so the permission the user grants doesn't apply to the process that's running.
/// - A stale permission entry left over from another copy/build of the app.
enum PermissionDoctor {
    static var bundleURL: URL { Bundle.main.bundleURL }
    static var isAppBundle: Bool { bundleURL.pathExtension == "app" }
    static var isTranslocated: Bool { bundleURL.path.contains("/AppTranslocation/") }
    static var inApplications: Bool {
        let p = bundleURL.path
        return p.hasPrefix("/Applications/") || p.hasPrefix(NSHomeDirectory() + "/Applications/")
    }
    static var needsMove: Bool { isAppBundle && (isTranslocated || !inApplications) }

    // MARK: Move to /Applications (fixes translocation for good)

    /// Where the bundle really lives (the Downloads copy) when macOS runs a translocated clone.
    static func originalURL() -> URL {
        guard isTranslocated,
              let sec = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY),
              let sym = dlsym(sec, "SecTranslocateCreateOriginalPathForURL") else { return bundleURL }
        typealias Fn = @convention(c) (CFURL, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFURL>?
        let fn = unsafeBitCast(sym, to: Fn.self)
        return (fn(bundleURL as CFURL, nil)?.takeRetainedValue() as URL?) ?? bundleURL
    }

    /// Copy the app into /Applications, clear the quarantine flag, launch the copy, quit this one.
    @MainActor static func moveToApplications() {
        let source = originalURL()
        let dest = URL(fileURLWithPath: "/Applications/Vorleser.app")
        let fm = FileManager.default
        do {
            if fm.fileExists(atPath: dest.path), dest.standardizedFileURL != source.standardizedFileURL {
                try fm.trashItem(at: dest, resultingItemURL: nil)
            }
            if dest.standardizedFileURL != source.standardizedFileURL {
                try fm.copyItem(at: source, to: dest)
            }
            run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", dest.path])
            // A fresh permission entry for the copy that will actually run.
            run("/usr/bin/tccutil", ["reset", "Accessibility", Bundle.main.bundleIdentifier ?? "app.vorleser.Vorleser"])
            if source.path.contains("/Downloads/") { try? fm.trashItem(at: source, resultingItemURL: nil) }
            vlog.notice("doctor: moved app to /Applications from \(source.path, privacy: .public)")
            relaunch(at: dest)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Không chuyển được vào Applications"
            alert.informativeText = "Hãy mở Finder, kéo Vorleser vào thư mục Applications rồi mở lại từ đó.\n\n(\(error.localizedDescription))"
            NSApp.activate()
            alert.runModal()
        }
    }

    /// Offered once at launch when the app isn't running from Applications.
    @MainActor static func offerMoveIfNeeded() {
        guard needsMove else { return }
        let alert = NSAlert()
        alert.messageText = "Chuyển Vorleser vào thư mục Applications?"
        alert.informativeText = isTranslocated
            ? "macOS đang chạy Vorleser từ một bản sao tạm (vì app được mở thẳng từ thư mục tải về). Ở chế độ này quyền Trợ năng thường không có tác dụng. Vorleser sẽ tự chuyển vào Applications và mở lại."
            : "Vorleser nên nằm trong Applications để quyền Trợ năng và tự cập nhật hoạt động ổn định."
        alert.addButton(withTitle: "Chuyển và mở lại")
        alert.addButton(withTitle: "Để sau")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { moveToApplications() }
    }

    // MARK: Permission repair

    /// Drop whatever entry macOS has for us and ask again, so the new entry matches this exact app.
    static func resetPermission() {
        run("/usr/bin/tccutil", ["reset", "Accessibility", Bundle.main.bundleIdentifier ?? "app.vorleser.Vorleser"])
        vlog.notice("doctor: accessibility entry reset")
        SelectionReader.promptForTrust()
        SelectionReader.openAccessibilitySettings()
    }

    @MainActor static func relaunch(at url: URL = bundleURL) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.8; /usr/bin/open \"$0\"", url.path]
        try? task.run()
        NSApp.terminate(nil)
    }

    // MARK: Diagnostics (copied to the clipboard to send to the developer)

    static var report: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return """
        Vorleser \(info["CFBundleShortVersionString"] ?? "?") (\(info["CFBundleVersion"] ?? "?"))
        macOS \(ProcessInfo.processInfo.operatingSystemVersionString)
        path: \(bundleURL.path)
        translocated: \(isTranslocated) · in Applications: \(inApplications)
        accessibility trusted: \(AXIsProcessTrusted())
        signed by: \(signingAuthority)
        """
    }

    private static var signingAuthority: String {
        let out = run("/usr/bin/codesign", ["-dvv", bundleURL.path])
        return out.split(separator: "\n").first { $0.hasPrefix("Authority=") }.map { String($0.dropFirst(10)) } ?? "ad-hoc/unknown"
    }

    @discardableResult
    private static func run(_ tool: String, _ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return "" }
        p.waitUntilExit()
        return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    }
}
