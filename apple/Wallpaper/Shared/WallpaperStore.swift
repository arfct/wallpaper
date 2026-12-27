import WallpaperKit
import Foundation

/// The wallpaper's settings, which the app writes and its extension reads, in the container the two share.
enum WallpaperStore {
    enum Motion: String, Codable, CaseIterable {
        case still, drift, hue

        var label: String {
            switch self {
            case .still: "Still"
            case .drift: "Drift"
            case .hue: "Hue"
            }
        }
    }

    struct Kept {
        var spec = ColorWallpaper.Spec(first: .init(0.74, 0.15, 250), gradient: true, second: .init(0.42, 0.14, 310))
        var photo: Data?
        var motion = Motion.drift
        /// Seconds the motion takes to come round.
        var seconds = 60.0
    }

    private struct File: Codable {
        var colors: String
        var motion: Motion
        var seconds: Double
    }

    static let secondsRange = 10.0...180.0
    /// Posted across processes after each save.
    static let changed = "com.artifact.wallpaper.changed"

    #if os(macOS)
    private static let group = "TVA9Z8LD95.com.artifact.wallpaper"
    static var folder: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) }
    #else
    /// The app's own: its Shortcuts action runs in the app's process.
    static var folder: URL? { URL.applicationSupportDirectory.appending(path: "wallpaper") }
    #endif

    static func load() -> Kept {
        var kept = Kept()
        guard let folder, let data = try? Data(contentsOf: folder.appendingPathComponent("settings.json")),
              let file = try? JSONDecoder().decode(File.self, from: data), let spec = ColorWallpaper.read(file.colors) else { return kept }
        kept.spec = spec
        kept.motion = file.motion
        kept.seconds = min(max(file.seconds, secondsRange.lowerBound), secondsRange.upperBound)
        if spec.wash != nil { kept.photo = try? Data(contentsOf: folder.appendingPathComponent("photo")) }
        return kept
    }

    /// `photoChanged` false leaves the photo's file as it is.
    static func save(_ kept: Kept, photoChanged: Bool) throws {
        guard let folder else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let photo = folder.appendingPathComponent("photo")
        if photoChanged, let data = kept.photo { try data.write(to: photo, options: .atomic) }
        let file = File(colors: ColorWallpaper.write(kept.spec), motion: kept.motion, seconds: kept.seconds)
        try JSONEncoder().encode(file).write(to: folder.appendingPathComponent("settings.json"), options: .atomic)
        if kept.photo == nil { try? FileManager.default.removeItem(at: photo) }
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(changed as CFString), nil, nil, true)
    }
}
