import Foundation
import WallpaperKit

/// The links that open the App Clip, or the app once it is installed.
enum OpenedLink {
    /// The wallpaper in a wallpaper.fyi link, or in the app's own `artifactwallpaper://edit#…`. Nil for any other.
    static func read(_ url: URL) -> WallpaperLink? {
        guard url.host() == "wallpaper.fyi" || url.scheme == "artifactwallpaper" && url.host() == "edit" else { return nil }
        return WallpaperLink(url.absoluteString)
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
    static func opening(_ url: URL) -> WallpaperLink? {
        guard UserDefaults.standard.string(forKey: key) != url.absoluteString else { return nil }
        UserDefaults.standard.set(url.absoluteString, forKey: key)
        return read(url)
    }
    #endif

    /// The image at `address`, which is all the app ever asks the network for. Nothing of the person's goes with it.
    static func image(_ address: String) async throws -> Data {
        guard let url = URL(string: address) else { throw URLError(.badURL) }
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue("image/*", forHTTPHeaderField: "Accept")
        let (bytes, response) = try await session.bytes(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        guard response.expectedContentLength <= largest else { throw URLError(.dataLengthExceedsMaximum) }
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count > largest { throw URLError(.dataLengthExceedsMaximum) }
        }
        return data
    }

    private static let largest = 25 * 1024 * 1024
}
