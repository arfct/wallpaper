import CoreGraphics
import Foundation
import ImageIO

/// The wallpaper Artifact Wallpaper last set on this iPhone or iPad, and the
/// screens it was set on, for our other apps to draw what is behind them.
///
/// It is in the app group `group`, in `wallpaper/`: `set.json`, which is this,
/// and the picture it names. Apps of different ages read and write it, so a
/// key is never renamed or taken away, and a new one is optional.
public struct SharedWallpaper: Codable, Equatable, Sendable {
    public static let group = "group.com.artifact.shared"
    /// The Darwin notification posted after each one is written.
    public static let changed = "com.artifact.shared.wallpaper"

    /// One of the device's screens, upright.
    public struct Screen: Codable, Equatable, Sendable {
        /// In points.
        public var width: Double
        public var height: Double
        /// The panel's own pixels. Nil for a fold's screen the app has not been on: its points and corners are then the model's listed ones.
        public var pixelWidth: Int?
        public var pixelHeight: Int?
        /// The corners' radii in points: top left, bottom left, bottom right, top right. Nil where they weren't read.
        public var corners: [Double]?

        public init(width: Double, height: Double, pixelWidth: Int? = nil, pixelHeight: Int? = nil, corners: [Double]? = nil) {
            (self.width, self.height, self.pixelWidth, self.pixelHeight, self.corners) = (width, height, pixelWidth, pixelHeight, corners)
        }
    }

    /// When it was set.
    public var date: Date
    /// The picture's file, beside this one: a Display P3 PNG, the same bytes iOS was given.
    public var picture: String
    /// The picture's size in pixels.
    public var width: Int
    public var height: Int
    /// The pixels to a point the picture was drawn at.
    public var scale: Double
    /// Smallest first. A fold has two.
    public var screens: [Screen]
    /// Which of `screens` the app was on.
    public var screen: Int
    /// Whether that screen was held on its side.
    public var landscape: Bool

    public init(date: Date = .now, picture: String = "", width: Int, height: Int, scale: Double, screens: [Screen], screen: Int, landscape: Bool) {
        (self.date, self.picture, self.width, self.height) = (date, picture, width, height)
        (self.scale, self.screens, self.screen, self.landscape) = (scale, screens, screen, landscape)
    }

    /// Where the whole picture goes on a screen of `size`, held as it is now: covering it, with the middle showing. It can reach past the edges.
    public func frame(covering size: CGSize) -> CGRect {
        let times = max(size.width / Double(width), size.height / Double(height))
        let drawn = CGSize(width: Double(width) * times, height: Double(height) * times)
        return CGRect(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2, width: drawn.width, height: drawn.height)
    }

    /// Nil in an app without the group in its entitlements.
    public static var folder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appending(path: "wallpaper")
    }

    private static let name = "set.json"

    /// The last one set and its picture, or nil when there is none.
    public static func load(from folder: URL? = folder) -> (wallpaper: SharedWallpaper, image: CGImage)? {
        guard let folder else { return nil }
        // A picture is deleted once the next is written, which can be between the two reads.
        for _ in 0..<2 {
            guard let data = try? Data(contentsOf: folder.appending(path: name)), let wallpaper = try? decoder.decode(Self.self, from: data) else { return nil }
            if let file = try? Data(contentsOf: folder.appending(path: wallpaper.picture)), let source = CGImageSourceCreateWithData(file as CFData, nil),
               let image = CGImageSourceCreateImageAtIndex(source, 0, nil) { return (wallpaper, image) }
        }
        return nil
    }

    /// Puts this and its picture, a PNG, in the last one's place. Only Artifact Wallpaper does.
    public func save(_ png: Data, to folder: URL? = folder) throws {
        guard var folder else { throw CocoaError(.fileNoSuchFile) }
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        // Another device's screens would be wrong in a restored backup.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        var wallpaper = self
        wallpaper.picture = UUID().uuidString + ".png"
        // The picture first, so what is named is there.
        try png.write(to: folder.appending(path: wallpaper.picture), options: .atomic)
        try Self.encoder.encode(wallpaper).write(to: folder.appending(path: Self.name), options: .atomic)
        for old in try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where old.pathExtension == "png" && old.lastPathComponent != wallpaper.picture {
            try? files.removeItem(at: old)
        }
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(Self.changed as CFString), nil, nil, true)
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}
