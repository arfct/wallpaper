import Foundation
import Testing
@testable import AlchemyWallpaper

struct WallpaperKeepingTests {
    let folder = URL(fileURLWithPath: "/tmp/Wallpaper", isDirectory: true)
    var ours: URL { folder.appendingPathComponent("a-1280x720.png") }
    let theirs = URL(fileURLWithPath: "/System/Library/CoreServices/DefaultDesktop.heic")

    @Test func setsOnASpaceThatShowsAnother() {
        #expect(WallpaperKeeping.entered(current: theirs, wanted: ours) == .set)
        #expect(WallpaperKeeping.entered(current: nil, wanted: ours) == .set)
        #expect(WallpaperKeeping.entered(current: ours, wanted: ours) == .leave)
    }

    @Test func stopsOnlyWhenAnotherWasChosen() {
        #expect(WallpaperKeeping.leftSettings(before: ours, current: theirs, folder: folder) == .release)
        #expect(WallpaperKeeping.leftSettings(before: ours, current: ours, folder: folder) == .leave)
        // macOS may name some other picture than the one set: no change is no choice.
        #expect(WallpaperKeeping.leftSettings(before: theirs, current: theirs, folder: folder) == .leave)
        #expect(WallpaperKeeping.leftSettings(before: theirs, current: ours, folder: folder) == .leave)
        #expect(WallpaperKeeping.leftSettings(before: ours, current: nil, folder: folder) == .leave)
    }

    @Test func keepsTheNewestPictures() {
        let files = (0..<5).map { (url: folder.appendingPathComponent("\($0)"), date: Date(timeIntervalSince1970: Double($0))) }
        #expect(WallpaperKeeping.stale(files, keeping: 3).map(\.lastPathComponent) == ["1", "0"])
    }
}
