import AppKit
import Sparkle

/// Auto-update via Sparkle: checks the appcast on GitHub Releases once a day and asks
/// "Có bản mới — Cài đặt?". Updates are EdDSA-signed (SUPublicEDKey in Info.plist).
@MainActor
final class Updater: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    static let shared = Updater()
    private var controller: SPUStandardUpdaterController?

    var isAvailable: Bool { controller != nil }

    nonisolated static var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return "\(v) (\(b))"
    }

    func start() {
        // Only from a real .app bundle with a feed (not `swift run`/debug flags).
        guard Bundle.main.bundleURL.pathExtension == "app",
              Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: self)
        if ProcessInfo.processInfo.arguments.contains("--probe-update") {
            controller?.updater.checkForUpdateInformation() // no UI, just logs what it finds
        }
        if ProcessInfo.processInfo.arguments.contains("--background-check") {
            controller?.updater.checkForUpdatesInBackground()
        }
    }

    func checkForUpdates() {
        NSApp.activate()
        controller?.checkForUpdates(nil)
    }

    var automaticallyChecks: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }

    // MARK: SPUStandardUserDriverDelegate — we're a menu-bar (background) app

    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem,
                                                               state: SPUUserUpdateState) {
        // Bring the update window to the front even though we have no Dock icon.
        DispatchQueue.main.async { NSApp.activate() }
    }

    // MARK: SPUUpdaterDelegate

    /// Test hook: `--feed <url>` points the updater at a local appcast.
    nonisolated func feedURLString(for updater: SPUUpdater) -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "--feed"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    nonisolated func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        vlog.notice("update: found \(item.displayVersionString, privacy: .public) (\(item.versionString, privacy: .public))")
    }

    nonisolated func updater(_ updater: SPUUpdater, didDownloadUpdate item: SUAppcastItem) {
        vlog.notice("update: downloaded \(item.displayVersionString, privacy: .public)")
    }

    nonisolated func updater(_ updater: SPUUpdater, failedToDownloadUpdate item: SUAppcastItem, error: Error) {
        vlog.notice("update: download failed \(error.localizedDescription, privacy: .public)")
    }

    nonisolated func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) {
        vlog.notice("update: installing \(item.displayVersionString, privacy: .public)")
    }

    nonisolated func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        vlog.notice("update: none (current \(Updater.version, privacy: .public))")
    }

    nonisolated func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        vlog.notice("update: error \(error.localizedDescription, privacy: .public)")
    }
}
