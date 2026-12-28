import WallpaperKit
import CoreGraphics
import Foundation
import ImageIO
import IOSurface
import UniformTypeIdentifiers

/// The kit's Display P3 pixels to and from images.
enum WallpaperPicture {
    private static let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
    private static let layout = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue)

    static func image(_ pixels: [UInt8], width: Int, height: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: p3, bitmapInfo: layout, provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// An image in the format the screen is drawn in.
    static func surface(_ image: CGImage) -> IOSurface? {
        guard let surface = IOSurface(properties: [.width: image.width, .height: image.height, .bytesPerElement: 4, .pixelFormat: 0x4247_5241 as UInt32]) else { return nil }
        surface.lock(options: [], seed: nil)
        defer { surface.unlock(options: [], seed: nil) }
        guard let context = CGContext(data: surface.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: surface.bytesPerRow, space: p3,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
              let name = p3.name else { return nil }
        context.setBlendMode(.copy)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        IOSurfaceSetValue(surface, kIOSurfaceColorSpace, name)
        return surface
    }

    #if os(macOS)
    private static let across = 720.0
    #else
    private static let across = 412.0
    #endif

    /// The pixels that size a texture: a display is this many across its short side whatever its points, so a small picture of it has the same pattern.
    static func unit(_ w: Int, _ h: Int) -> Double { Double(min(w, h)) / across }

    /// One byte a pixel, 0 to 255, as a layer's mask.
    static func mask(_ alpha: [UInt8], width: Int, height: Int) -> CGImage? {
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue),
              let data = context.data else { return nil }
        alpha.withUnsafeBytes { data.copyMemory(from: $0.baseAddress!, byteCount: width * height) }
        return context.makeImage()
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

    /// What part of a photo shows: the place on it at the middle of the picture, 0 to 1 across and down, and how many times larger it is than it need be to cover.
    struct Place: Equatable {
        var x = 0.5
        var y = 0.5
        var zoom = 1.0

        static let zooms = 1.0...3.0

        /// The size a photo of `image` is drawn at to cover `canvas`.
        func size(of image: CGSize, covering canvas: CGSize) -> CGSize {
            let scale = max(canvas.width / image.width, canvas.height / image.height) * zoom
            return CGSize(width: image.width * scale, height: image.height * scale)
        }

        /// The nearest place at which the photo covers `canvas`.
        func fitted(_ image: CGSize, covering canvas: CGSize) -> Place {
            var place = self
            place.zoom = min(max(zoom, Self.zooms.lowerBound), Self.zooms.upperBound)
            let size = place.size(of: image, covering: canvas)
            let (across, down) = (min(canvas.width / size.width, 1) / 2, min(canvas.height / size.height, 1) / 2)
            place.x = min(max(x, across), 1 - across)
            place.y = min(max(y, down), 1 - down)
            return place
        }
    }

    /// The wallpaper at `width` by `height`: the colors, or the photo, scaled to cover and put at its `place`, seen through the texture, washed with the colors, lit and, with `dims`, darkened.
    static func draw(_ spec: ColorWallpaper.Spec, photo: CGImage?, place: Place = Place(), dims: Bool = false, width w: Int, height h: Int) -> CGImage? {
        let unit = unit(w, h)
        guard let photo else { return image(ColorWallpaper.render(spec, width: w, height: h, unit: unit), width: w, height: h) }
        // A bent photo is laid on its sheet from a larger one.
        let (pw, ph) = WallpaperCurve.needs(spec.curve, width: w, height: h)
        var pixels = [UInt8](repeating: 255, count: pw * ph * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: pw * 4, space: p3, bitmapInfo: layout.rawValue) else { return false }
            context.interpolationQuality = .high
            let (own, canvas) = (CGSize(width: photo.width, height: photo.height), CGSize(width: pw, height: ph))
            let place = place.fitted(own, covering: canvas)
            let size = place.size(of: own, covering: canvas)
            // Its y axis points up.
            context.draw(photo, in: CGRect(x: canvas.width / 2 - place.x * size.width, y: canvas.height / 2 - (1 - place.y) * size.height, width: size.width, height: size.height))
            return true
        }
        guard drawn else { return nil }
        let seen = WallpaperTexture.behind(pixels, spec, width: w, height: h, unit: unit)
        var lit = WallpaperTexture.shine(PhotoWash.apply(seen, width: w, height: h, spec: spec), spec, width: w, height: h, unit: unit)
        if dims { for i in lit.indices where i & 3 != 3 { lit[i] = UInt8(Int(lit[i]) * 55 / 100) } }
        return image(lit, width: w, height: h)
    }

    static func write(_ image: CGImage, to file: URL) throws { try png(image).write(to: file, options: .atomic) }

    static func png(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        return data as Data
    }
}
