import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import SharedWallpaper

struct SharedWallpaperTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    private func png(_ width: Int, _ height: Int) -> Data {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.displayP3)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    private func wallpaper(_ width: Int, _ height: Int) -> SharedWallpaper {
        SharedWallpaper(date: Date(timeIntervalSince1970: 1_000_000), width: width, height: height, scale: 3, screens: [.init(width: 402, height: 874, pixelWidth: 1206, pixelHeight: 2622, corners: [62, 62, 62, 62])], screen: 0, landscape: false)
    }

    @Test func theLastOneSavedIsReadAndTheOneBeforeIsGone() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(SharedWallpaper.load(from: folder) == nil)
        try wallpaper(8, 16).save(png(8, 16), to: folder)
        let next = wallpaper(12, 24)
        let bytes = png(12, 24)
        try next.save(bytes, to: folder)
        let read = try #require(SharedWallpaper.load(from: folder))
        #expect((read.image.width, read.image.height) == (12, 24))
        #expect(read.image.colorSpace?.name == CGColorSpace.displayP3)
        #expect(try Data(contentsOf: folder.appending(path: read.wallpaper.picture)) == bytes)
        var same = next
        same.picture = read.wallpaper.picture
        #expect(read.wallpaper == same)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 2)
    }

    /// A file as the first version wrote it, with a key from a later one.
    @Test func aKeyFromALaterVersionIsPassedOver() throws {
        let line = #"{"date":"2026-12-31T12:00:00Z","height":2622,"landscape":false,"later":1,"picture":"a.png","scale":3,"screen":0,"screens":[{"height":874,"width":402}],"width":1206}"#
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data(line.utf8).write(to: folder.appending(path: "set.json"))
        try png(4, 4).write(to: folder.appending(path: "a.png"))
        #expect(SharedWallpaper.load(from: folder)?.wallpaper.screens == [.init(width: 402, height: 874)])
    }

    @Test func thePictureCoversAScreenFromItsMiddle() {
        // Its own screen, to the pixel.
        #expect(wallpaper(1206, 2622).frame(covering: CGSize(width: 402, height: 874)) == CGRect(x: 0, y: 0, width: 402, height: 874))
        // A wide one on an upright screen reaches past the sides.
        #expect(wallpaper(200, 100).frame(covering: CGSize(width: 50, height: 100)) == CGRect(x: -75, y: 0, width: 200, height: 100))
    }
}
