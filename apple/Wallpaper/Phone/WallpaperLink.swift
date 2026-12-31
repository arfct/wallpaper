import Foundation
import WallpaperKit

/// A wallpaper in a wallpaper.fyi link, which opens the App Clip, or the app once it is installed. `web/src/core/address.ts` writes it.
enum WallpaperLink {
    /// The wallpaper after the link's #, without a photo's wash: a photo stays on its device. Nil for a link with none.
    static func read(_ url: URL) -> ColorWallpaper.Spec? {
        guard url.host() == "wallpaper.fyi", let text = url.fragment(percentEncoded: false) else { return nil }
        let parts = text.split(separator: "&", omittingEmptySubsequences: false)
        guard let line = parts.first, var spec = ColorWallpaper.read(String(line).replacing("_", with: " ")) else { return nil }
        spec.wash = nil
        if let words = parts.dropFirst().first(where: { $0.hasPrefix("light=") })?.dropFirst(6).split(separator: ",", omittingEmptySubsequences: false) {
            let at = words.compactMap { Double($0) }.filter(\.isFinite)
            if words.count == 2, at.count == 2 { spec.light = SIMD2(at[0], at[1]).clamped(lowerBound: SIMD2(), upperBound: SIMD2(repeating: 1)) }
        }
        return spec
    }

    /// The link Xcode or a test gives it as the one that opened it.
    static var debug: URL? {
        #if DEBUG
        ProcessInfo.processInfo.environment["_XCAppClipURL"].flatMap(URL.init(string:))
        #else
        nil
        #endif
    }

    #if APPCLIP
    private static let key = "link"

    /// The wallpaper in `url`, unless it is the link opened last: the clip is given that one again when it is opened from the App Library, and what was made since would be lost.
    static func opening(_ url: URL) -> ColorWallpaper.Spec? {
        guard UserDefaults.standard.string(forKey: key) != url.absoluteString else { return nil }
        UserDefaults.standard.set(url.absoluteString, forKey: key)
        return read(url)
    }
    #endif
}
