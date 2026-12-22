import Foundation

/// When the Mac's wallpaper is set again. macOS sets a desktop picture on
/// each display's current Space alone, so Quicksilver sets it as each Space
/// is entered, and stops once the person chooses another picture.
public enum WallpaperKeeping {
    public enum Step: Equatable, Sendable {
        case leave
        case set
        /// Another picture was chosen: stop setting this one.
        case release
    }

    /// Entering a Space, waking, or a change of displays: `current` is the
    /// display's picture and `wanted` Quicksilver's for it.
    public static func entered(current: URL?, wanted: URL) -> Step {
        same(current, wanted) ? .leave : .set
    }

    /// Leaving System Settings, on the Space where `before` was read. Only a
    /// picture that changed meanwhile, and to one that is not in
    /// Quicksilver's `folder`, was chosen there.
    public static func leftSettings(before: URL?, current: URL?, folder: URL) -> Step {
        guard let current, !same(before, current) else { return .leave }
        let inside = current.standardizedFileURL.deletingLastPathComponent().path == folder.standardizedFileURL.path
        return inside ? .leave : .release
    }

    /// The pictures to delete, given each with its date: all but the
    /// `keeping` newest. A Space not entered since still shows an older one.
    public static func stale(_ files: [(url: URL, date: Date)], keeping: Int) -> [URL] {
        files.sorted { $0.date > $1.date }.dropFirst(keeping).map(\.url)
    }

    private static func same(_ a: URL?, _ b: URL?) -> Bool {
        a?.standardizedFileURL.path == b?.standardizedFileURL.path
    }
}
