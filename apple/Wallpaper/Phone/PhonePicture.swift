import AppIntents
import Photos
import UniformTypeIdentifiers
import WallpaperKit

/// The kept wallpaper as a picture for the display.
enum PhonePicture {
    enum Failure: Error { case notDrawn, notAllowed }

    private static let key = "display"

    /// The pixels of the display the app was last on. A phone that folds has two.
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

    @concurrent static func png(_ kept: WallpaperStore.Kept) async throws -> Data {
        let size = display
        guard let image = WallpaperLayer.still(kept, width: Int(size.width), height: Int(size.height)) else { throw Failure.notDrawn }
        return try WallpaperPicture.png(image)
    }

    @concurrent static func save(_ kept: WallpaperStore.Kept) async throws {
        guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { throw Failure.notAllowed }
        let data = try await png(kept)
        try await PHPhotoLibrary.shared().performChanges { @Sendable in
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
        }
    }

    /// How light the lower half of the wallpaper is, where the controls are: 0 to 1, as the display's values are.
    static func lightness(_ kept: WallpaperStore.Kept) -> Double? {
        let (w, h) = (24, 48)
        guard let image = WallpaperLayer.still(kept, width: w, height: h) else { return nil }
        var grey = [UInt8](repeating: 0, count: w * h)
        let drawn = grey.withUnsafeMutableBytes { bytes in
            let context = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                    space: CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!, bitmapInfo: CGImageAlphaInfo.none.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return context != nil
        }
        // The first row in memory is the top one.
        let lower = grey[(w * h / 2)...]
        return drawn ? Double(lower.reduce(0) { $0 + Int($1) }) / Double(lower.count) / 255 : nil
    }
}

/// The action the shortcut starts with. The shortcut names it by this type's name, so renaming it breaks the shared one and those already added.
struct MakeWallpaper: AppIntent {
    static let title: LocalizedStringResource = "Make Wallpaper"
    static let description = IntentDescription("Returns the wallpaper last made in Artifact Wallpaper as a picture sized for this display.")

    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        let data = try await PhonePicture.png(WallpaperStore.load())
        return .result(value: IntentFile(data: data, filename: "Artifact Wallpaper.png", type: .png))
    }
}

/// The shortcut that hands `MakeWallpaper`'s picture to the action that sets it.
enum WallpaperShortcut {
    /// What the shared shortcut is called, which is how it is run.
    private static let name = "Set Wallpaper"

    /// The shortcut shared from iCloud, which opens Shortcuts at its Add Shortcut screen. Shortcuts opens no other link there.
    static let link = URL(string: "https://www.icloud.com/shortcuts/f0364cae85f84ca2a47dd94f25babab9")!

    enum Outcome: String { case set, failed }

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

    static func outcome(_ url: URL) -> Outcome? { url.host().flatMap(Outcome.init) }
}
