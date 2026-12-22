import AppKit
import AlchemyWallpaper
import CryptoKit
import ImageIO
import UniformTypeIdentifiers
import os

/// The Mac's Quicksilver Wallpaper (plan 49, Mac): a picture drawn for each
/// display at its own pixels and set with `NSWorkspace.setDesktopImageURL`.
///
/// That sets the display's current Space alone, and macOS has no call for
/// all of them, so while `everySpace` is on it is set again as each Space is
/// entered, until another picture is chosen in System Settings
/// (`WallpaperKeeping`). Quicksilver has to be running for that.
@MainActor
final class MacWallpaper {
    static let shared = MacWallpaper()

    /// What is kept: the colors, with the photo they lie over when there is one.
    struct Kept: Sendable {
        var spec: ColorWallpaper.Spec
        var photo: Data?
    }

    private static let everySpaceKey = "wallpaperEverySpace"
    private static let activeKey = "wallpaperActive"
    /// Pictures left in the folder: some Spaces still show older ones.
    private static let picturesKept = 12
    private static let log = Logger(subsystem: "com.artifact.quicksilver", category: "wallpaper")

    private let folder = Storage.support.appendingPathComponent("Wallpaper", isDirectory: true)
    private var pictures: URL { folder.appendingPathComponent("Pictures", isDirectory: true) }
    private var line: URL { folder.appendingPathComponent("color.txt") }
    private var photo: URL { folder.appendingPathComponent("photo") }

    /// Whether the picture is set again on each Space entered.
    var everySpace: Bool {
        get { UserDefaults.standard.object(forKey: Self.everySpaceKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.everySpaceKey) }
    }

    /// Whether Quicksilver's picture is the wallpaper: from Set until another is chosen.
    private(set) var isActive: Bool {
        get { UserDefaults.standard.bool(forKey: Self.activeKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.activeKey) }
    }

    private var observers: [any NSObjectProtocol] = []
    /// Each display's picture when System Settings came forward, or the Space changed under it.
    private var before: [CGDirectDisplayID: URL]?
    private var work: Task<Void, Never>?

    // MARK: Keeping

    func kept() -> Kept? {
        guard let text = try? String(contentsOf: line, encoding: .utf8), let spec = ColorWallpaper.read(text) else { return nil }
        return Kept(spec: spec, photo: spec.wash == nil ? nil : try? Data(contentsOf: photo))
    }

    /// Keeps the wallpaper and sets it on every display's current Space.
    /// Throws, with what was set left as it was, when it cannot be kept.
    func set(_ next: Kept) async throws {
        try FileManager.default.createDirectory(at: pictures, withIntermediateDirectories: true)
        if let data = next.photo { try data.write(to: photo, options: .atomic) }
        try ColorWallpaper.write(next.spec).write(to: line, atomically: true, encoding: .utf8)
        if next.photo == nil { try? FileManager.default.removeItem(at: photo) }
        work?.cancel()
        for screen in NSScreen.screens { try await apply(next, to: screen) }
        isActive = true
        start()
        prune()
    }

    // MARK: Every Space

    /// Watches for Spaces, displays and System Settings while there is a wallpaper to keep.
    func start() {
        guard isActive, observers.isEmpty else { return }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification] {
            observers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { MacWallpaper.shared.entered() }
            })
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { MacWallpaper.shared.entered() }
        })
        for (name, came) in [(NSWorkspace.didActivateApplicationNotification, true), (NSWorkspace.didDeactivateApplicationNotification, false)] {
            observers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier == "com.apple.systempreferences" else { return }
                MainActor.assumeIsolated { came ? MacWallpaper.shared.settingsCame() : MacWallpaper.shared.settingsLeft() }
            })
        }
        entered()
    }

    private func entered() {
        // With System Settings in front nothing is set, since a choice may be under way there. What it is
        // compared with is read again: the last reading was another Space's.
        if before != nil { return settingsCame() }
        guard isActive, everySpace, let kept = kept() else { return }
        work?.cancel()
        work = Task {
            for screen in NSScreen.screens where !Task.isCancelled {
                do { try await apply(kept, to: screen) } catch is CancellationError {} catch {
                    Self.log.error("set again: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    private func settingsCame() {
        before = [:]
        for screen in NSScreen.screens { before?[screen.displayID] = NSWorkspace.shared.desktopImageURL(for: screen) }
    }

    private func settingsLeft() {
        guard let before else { return }
        self.before = nil
        let chosen = NSScreen.screens.contains { screen in
            guard let was = before[screen.displayID] else { return false }
            return WallpaperKeeping.leftSettings(before: was, current: NSWorkspace.shared.desktopImageURL(for: screen), folder: pictures) == .release
        }
        guard chosen else { return }
        Self.log.notice("another wallpaper was chosen; no longer setting this one")
        isActive = false
        work?.cancel()
        for observer in observers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            NotificationCenter.default.removeObserver(observer)
        }
        observers = []
    }

    // MARK: Pictures

    private func apply(_ kept: Kept, to screen: NSScreen) async throws {
        let id = screen.displayID
        let (w, h) = screen.pixels
        // A name of its own for each picture: macOS keeps showing the old one when a file changes under the same name.
        var hash = SHA256()
        hash.update(data: Data(ColorWallpaper.write(kept.spec).utf8))
        if let photo = kept.photo { hash.update(data: photo) }
        let name = hash.finalize().prefix(8).map { String(format: "%02x", $0) }.joined()
        let file = pictures.appendingPathComponent("\(name)-\(w)x\(h).png")
        if !FileManager.default.fileExists(atPath: file.path) {
            try await Task.detached(priority: .userInitiated) {
                guard let image = WallpaperPicture.draw(kept.spec, photo: kept.photo.flatMap { WallpaperPicture.photo($0, covering: max(w, h)) }, width: w, height: h) else { throw CocoaError(.fileReadCorruptFile) }
                try WallpaperPicture.write(image, to: file)
            }.value
        }
        // Dated by its last use, so `prune` never takes a picture that is in use for an old one.
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
        try Task.checkCancellation()
        guard let screen = NSScreen.screens.first(where: { $0.displayID == id }) else { return }
        guard WallpaperKeeping.entered(current: NSWorkspace.shared.desktopImageURL(for: screen), wanted: file) == .set else { return }
        try NSWorkspace.shared.setDesktopImageURL(file, for: screen, options: [
            .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
            .allowClipping: true,
        ])
    }

    private func prune() {
        let files = (try? FileManager.default.contentsOfDirectory(at: pictures, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let dated = files.map { (url: $0, date: (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
        for file in WallpaperKeeping.stale(dated, keeping: Self.picturesKept) { try? FileManager.default.removeItem(at: file) }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
    }

    /// Its size in the pixels macOS draws it at.
    var pixels: (Int, Int) {
        (max(Int((frame.width * backingScaleFactor).rounded()), 1), max(Int((frame.height * backingScaleFactor).rounded()), 1))
    }
}

/// The kit's Display P3 pixels to and from images.
enum WallpaperPicture {
    private static let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
    private static let layout = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue)

    static func image(_ pixels: [UInt8], width: Int, height: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: p3, bitmapInfo: layout, provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// A photo file's picture, turned upright. Twice `side`, so a photo of another shape than the display still covers it.
    static func photo(_ data: Data, covering side: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side * 2,
        ] as CFDictionary)
    }

    /// The wallpaper at `width` by `height`: the colors, or the photo, scaled to cover and centered, washed with them.
    static func draw(_ spec: ColorWallpaper.Spec, photo: CGImage?, width w: Int, height h: Int) -> CGImage? {
        guard let photo else { return image(ColorWallpaper.render(spec, width: w, height: h), width: w, height: h) }
        var pixels = [UInt8](repeating: 255, count: w * h * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: p3, bitmapInfo: layout.rawValue) else { return false }
            context.interpolationQuality = .high
            let scale = max(CGFloat(w) / CGFloat(photo.width), CGFloat(h) / CGFloat(photo.height))
            let size = CGSize(width: CGFloat(photo.width) * scale, height: CGFloat(photo.height) * scale)
            context.draw(photo, in: CGRect(x: (CGFloat(w) - size.width) / 2, y: (CGFloat(h) - size.height) / 2, width: size.width, height: size.height))
            return true
        }
        guard drawn else { return nil }
        return image(PhotoWash.apply(pixels, width: w, height: h, spec: spec), width: w, height: h)
    }

    static func write(_ image: CGImage, to file: URL) throws {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        try (data as Data).write(to: file, options: .atomic)
    }
}
