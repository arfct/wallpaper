import Sparkle
import SwiftUI

/// Sparkle's updates. A build scripts/release.sh made checks once a day while
/// the app is open, and installs what it finds when the app quits, which is
/// when its window closes. Any other build has no commit in its Info.plist and
/// never updates, so a release can't replace it.
@MainActor @Observable
final class Updates: NSObject, SPUUpdaterDelegate {
    static let shared = Updates()

    /// This build's version, or nil when it doesn't update.
    let version: String?

    var checks = true { didSet { controller.updater.automaticallyChecksForUpdates = checks } }
    var installs = true { didSet { controller.updater.automaticallyDownloadsUpdates = installs } }
    var beta = UserDefaults.standard.bool(forKey: betaKey) { didSet { UserDefaults.standard.set(beta, forKey: Self.betaKey) } }

    nonisolated private static let betaKey = "BetaUpdates"
    @ObservationIgnored private lazy var controller =
        SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)

    private override init() {
        let info = Bundle.main.infoDictionary ?? [:]
        let released = (info["WallpaperCommit"] as? String)?.isEmpty == false
        version = released ? "\(info["CFBundleShortVersionString"] ?? "") (\(info["CFBundleVersion"] ?? ""))" : nil
        super.init()
    }

    func start() {
        guard version != nil else { return }
        checks = controller.updater.automaticallyChecksForUpdates
        installs = controller.updater.automaticallyDownloadsUpdates
        controller.startUpdater()
    }

    func checkNow() { controller.checkForUpdates(nil) }

    nonisolated func allowedChannels(for updater: SPUUpdater) -> Set<String> {
        UserDefaults.standard.bool(forKey: Self.betaKey) ? ["beta"] : []
    }

    /// `defaults write com.artifact.wallpaper UpdateFeed <url>` tries an update from another appcast.
    nonisolated func feedURLString(for updater: SPUUpdater) -> String? {
        UserDefaults.standard.string(forKey: "UpdateFeed")
    }
}

/// The updates' settings. The app has no Dock icon and so no menu bar of its own to hold them.
struct UpdatesMenu: View {
    @Bindable private var updates = Updates.shared

    var body: some View {
        if let version = updates.version {
            IconMenu("Updates", symbol: "arrow.trianglehead.2.clockwise") {
                Section("Version \(version)") {
                    Button("Check for Updates…") { updates.checkNow() }
                }
                Toggle("Check for Updates Automatically", isOn: $updates.checks)
                Toggle("Install Updates Automatically", isOn: $updates.installs).disabled(!updates.checks)
                Toggle("Beta Updates", isOn: $updates.beta)
            }
        }
    }
}
