#if !APPCLIP
import AppIntents
import OSLog
import Photos
import SharedWallpaper
#endif
import UniformTypeIdentifiers
import WallpaperKit

/// The kept wallpaper as a picture for the display.
enum PhonePicture {
    enum Failure: Error { case notDrawn, notAllowed }

    private static let key = "display"

    /// The pixels the wallpaper is drawn at: those of the largest screen of the device, held as it was last.
    static var display: CGSize {
        get {
            let kept = UserDefaults.standard.array(forKey: key) as? [Double] ?? []
            return kept.count == 2 ? CGSize(width: kept[0], height: kept[1]) : CGSize(width: 1206, height: 2622)
        }
        set { UserDefaults.standard.set([newValue.width, newValue.height].map(Double.init), forKey: key) }
    }

    /// The display as its wallpaper is seen: a long phone's is upright however it is held, and a fold's inner display is seen both ways.
    static func upright(_ size: CGSize) -> CGSize {
        let (short, long) = (min(size.width, size.height), max(size.width, size.height))
        return long > short * 1.6 ? CGSize(width: short, height: long) : size
    }

    @concurrent static func png(_ kept: WallpaperStore.Kept, size: CGSize = display) async throws -> Data {
        guard let image = WallpaperLayer.still(kept, width: Int(size.width), height: Int(size.height)) else { throw Failure.notDrawn }
        return try WallpaperPicture.png(image)
    }

    #if !APPCLIP
    /// Whether pictures can be added to Photos, which it asks the first time.
    static func allowed() async -> Bool { await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized }

    @concurrent static func save(_ kept: WallpaperStore.Kept) async throws {
        guard await allowed() else { throw Failure.notAllowed }
        let data = try await png(kept)
        try await PHPhotoLibrary.shared().performChanges { @Sendable in
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
        }
    }
    #endif
}

// Shortcuts and Photos don't work in a clip.
#if !APPCLIP
/// The picture the shortcut was last given, kept until Shortcuts says it set it. Then our other apps get it, as `SharedWallpaper`.
enum GivenPicture {
    private struct Given: Codable {
        let wallpaper: SharedWallpaper
        let png: Data
    }

    private static var file: URL { URL.cachesDirectory.appending(path: "given.plist") }

    static func keep(_ png: Data, size: CGSize) throws {
        // One left from before isn't what is being set now.
        try? FileManager.default.removeItem(at: file)
        guard let wallpaper = Screens.shared(size) else { return }
        try PropertyListEncoder().encode(Given(wallpaper: wallpaper, png: png)).write(to: file, options: .atomic)
    }

    @concurrent static func share() async throws {
        let given = try PropertyListDecoder().decode(Given.self, from: Data(contentsOf: file))
        var wallpaper = given.wallpaper
        wallpaper.date = .now
        try wallpaper.save(given.png)
        try? FileManager.default.removeItem(at: file)
    }
}

/// The action the shortcut starts with, shown as Artifact Wallpaper. The shortcut names it by this type's name, so renaming the type breaks the shared one and those already added.
struct MakeWallpaper: AppIntent {
    static let title: LocalizedStringResource = "Artifact Wallpaper"
    static let description = IntentDescription("Returns the wallpaper last made in Artifact Wallpaper as a picture sized for this device's largest display.")

    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        let size = PhonePicture.display
        let data = try await PhonePicture.png(WallpaperStore.load(), size: size)
        // The wallpaper is set whether or not our other apps can be told.
        do { try GivenPicture.keep(data, size: size) } catch { Logger(subsystem: "com.artifact.wallpaper", category: "phone").error("given: \(error, privacy: .public)") }
        return .result(value: IntentFile(data: data, filename: "Artifact Wallpaper.png", type: .png))
    }
}

/// The shortcut that hands `MakeWallpaper`'s picture to the action that sets it.
enum WallpaperShortcut {
    /// What the shared shortcut is called, which is how it is run.
    private static let name = "Apply Wallpaper"

    /// The shortcut shared from iCloud, which opens Shortcuts at its Add Shortcut screen. Shortcuts opens no other link there.
    static let link = URL(string: "https://www.icloud.com/shortcuts/4911d0ab20894c47a50e520837479ed8")!

    enum Outcome: String { case set, failed, missing }

    /// Runs it in Shortcuts, which then opens `artifactwallpaper://set` or `artifactwallpaper://failed`.
    static var run: URL {
        var url = URLComponents(string: "shortcuts://x-callback-url/run-shortcut")!
        url.queryItems = [
            .init(name: "name", value: name),
            .init(name: "x-success", value: "artifactwallpaper://set"),
            .init(name: "x-cancel", value: "artifactwallpaper://failed"),
            .init(name: "x-error", value: "artifactwallpaper://failed"),
        ]
        return url.url!
    }

    /// How the run ended. Shortcuts gives the error for no file when there is no shortcut by that name.
    static func outcome(_ url: URL) -> Outcome? {
        guard let outcome = url.host().flatMap(Outcome.init) else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        return outcome == .failed && value("errorDomain") == NSCocoaErrorDomain && value("errorCode") == "\(CocoaError.fileNoSuchFile.rawValue)" ? .missing : outcome
    }
}
#endif
