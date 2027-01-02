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

    /// The colors in Dark Mode: worked out from the light ones, the light ones themselves, or others.
    enum Dark: Equatable {
        case auto, same
        /// Its colors only: the surface and wash are the light ones'.
        case custom(ColorWallpaper.Spec)

        fileprivate init(kept: String?) {
            self = kept == "same" ? .same : kept.flatMap(ColorWallpaper.read).map(Dark.custom) ?? .auto
        }

        fileprivate var kept: String? {
            switch self {
            case .auto: nil
            case .same: "same"
            case .custom(let spec): ColorWallpaper.write(spec)
            }
        }
    }

    struct Kept {
        var spec = ColorWallpaper.Spec(first: .init(0.74, 0.15, 250), gradient: true, second: .init(0.42, 0.14, 310))
        var photo: Data?
        /// The photo's address, if it came from the web.
        var source: String?
        var place = PhotoPlace()
        var motion = Motion.drift
        /// Seconds the motion takes to come round.
        var seconds = 60.0
        var dark = Dark.auto
        /// Whether the washed photo is drawn darker.
        var dims = false

        /// What is drawn in Dark Mode, or in light. An automatic dark photo keeps its wash and is dimmed.
        func shown(dark isDark: Bool) -> Kept {
            guard isDark else { return self }
            var shown = self
            switch dark {
            case .same: break
            case .auto: if photo == nil { shown.spec = spec.dark } else { shown.dims = true }
            case .custom(let colors):
                shown.spec = colors.surfaced(as: spec)
                shown.spec.wash = spec.wash
            }
            return shown
        }
    }

    private struct File: Codable {
        var colors: String
        var motion: Motion
        var seconds: Double
        /// Missing for automatic, as in a file from before there was a choice.
        var dark: String?
        /// Where the light was put, across and down. Missing where the gradient places it.
        var light: [Double]?
        /// The photo's `PhotoPlace`: x, y, zoom and, if it is turned, by how much. Missing for the middle, whole.
        var place: [Double]?
        /// The photo's address, if it came from the web.
        var source: String?
    }

    static let secondsRange = 10.0...180.0
    /// Posted across processes after each save.
    static let changed = "com.artifact.wallpaper.changed"

    #if os(macOS)
    private static let group = "TVA9Z8LD95.com.artifact.wallpaper"
    static var folder: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) }
    #else
    /// Where the App Clip keeps its wallpaper, for the app to take once it is installed.
    private static var clips: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.artifact.wallpaper")?.appending(path: "clip") }

    #if APPCLIP
    static var folder: URL? { clips }
    #else
    /// The app's own: its Shortcuts action runs in the app's process.
    static var folder: URL? { URL.applicationSupportDirectory.appending(path: "wallpaper") }

    /// Takes the wallpaper made in the App Clip, unless the app has one, and clears the clip's.
    static func takeClips() {
        let files = FileManager.default
        guard let folder, let clips, files.fileExists(atPath: clips.path) else { return }
        if !files.fileExists(atPath: folder.appending(path: "settings.json").path) {
            do {
                try files.createDirectory(at: folder, withIntermediateDirectories: true)
                // The settings last: with them the app has a wallpaper, and takes no other.
                for name in ["photo", "settings.json"] where files.fileExists(atPath: clips.appending(path: name).path) {
                    try Data(contentsOf: clips.appending(path: name)).write(to: folder.appending(path: name), options: .atomic)
                }
            } catch { return }
        }
        try? files.removeItem(at: clips)
    }
    #endif
    #endif

    static func load() -> Kept {
        var kept = Kept()
        guard let folder, let data = try? Data(contentsOf: folder.appendingPathComponent("settings.json")),
              let file = try? JSONDecoder().decode(File.self, from: data), let spec = ColorWallpaper.read(file.colors) else { return kept }
        kept.spec = spec
        kept.motion = file.motion
        kept.seconds = min(max(file.seconds, secondsRange.lowerBound), secondsRange.upperBound)
        kept.dark = Dark(kept: file.dark)
        if let at = file.light, at.count == 2 { kept.spec.light = SIMD2(at[0], at[1]).clamped(lowerBound: SIMD2(), upperBound: SIMD2(repeating: 1)) }
        if let at = file.place, at.count == 3 || at.count == 4 { kept.place = .init(x: at[0], y: at[1], zoom: at[2], turn: at.count == 4 ? at[3] : 0) }
        kept.source = file.source
        if spec.wash != nil { kept.photo = try? Data(contentsOf: folder.appendingPathComponent("photo")) }
        return kept
    }

    /// `photoChanged` false leaves the photo's file as it is.
    static func save(_ kept: Kept, photoChanged: Bool) throws {
        guard let folder else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let photo = folder.appendingPathComponent("photo")
        if photoChanged, let data = kept.photo { try data.write(to: photo, options: .atomic) }
        let (light, place) = (kept.spec.light, kept.place)
        let file = File(colors: ColorWallpaper.write(kept.spec), motion: kept.motion, seconds: kept.seconds, dark: kept.dark.kept,
                        light: light.map { [$0.x, $0.y] }, place: kept.photo == nil || place == .init() ? nil : [place.x, place.y, place.zoom] + (place.turn == 0 ? [] : [place.turn]),
                        source: kept.photo == nil ? nil : kept.source)
        try JSONEncoder().encode(file).write(to: folder.appendingPathComponent("settings.json"), options: .atomic)
        if kept.photo == nil { try? FileManager.default.removeItem(at: photo) }
        announce()
    }

    /// Saves one after another, off the main actor.
    actor Saver {
        func save(_ kept: Kept, photoChanged: Bool) throws { try WallpaperStore.save(kept, photoChanged: photoChanged) }
    }

    /// Has the extension draw again, or quit if the app was updated under it.
    static func announce() {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(changed as CFString), nil, nil, true)
    }
}
