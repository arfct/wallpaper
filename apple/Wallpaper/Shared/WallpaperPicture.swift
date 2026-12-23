import AlchemyWallpaper
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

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
