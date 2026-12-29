import Foundation
import Testing
@testable import WallpaperKit

/// Holds the curve and the lightboxes to `web/test/curve.json`, which the web's `curve-fixture.test.ts` writes.
struct WallpaperCurveTests {
    struct Golden: Decodable {
        struct Picture: Decodable {
            let line: String
            let rgba: Data
        }
        let width, height: Int
        let unit: Double
        let seed: Int64
        let pictures: [Picture]
    }

    static let golden: Golden = {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        return try! JSONDecoder().decode(Golden.self, from: Data(contentsOf: root.appendingPathComponent("web/test/curve.json")))
    }()

    static func photo(_ w: Int, _ h: Int) -> [UInt8] {
        (0..<w * h).flatMap { i -> [UInt8] in
            let (x, y) = (i % w, i / w)
            return [UInt8(x * 255 / (w - 1)), UInt8(y * 255 / (h - 1)), UInt8((x * 7 + y * 5) % 256), 255]
        }
    }

    @Test func drawsWhatTheWebDraws() throws {
        let golden = Self.golden
        let (w, h) = (golden.width, golden.height)
        #expect(golden.pictures.count == 27)
        for picture in golden.pictures {
            let spec = try #require(ColorWallpaper.read(picture.line))
            #expect(ColorWallpaper.write(spec) == picture.line)
            var drawn: [UInt8]
            if spec.wash == nil {
                drawn = ColorWallpaper.render(spec, width: w, height: h, seed: golden.seed, unit: golden.unit)
            } else {
                let needs = WallpaperCurve.needs(spec.curve, width: w, height: h)
                drawn = WallpaperCurve.lay(Self.photo(needs.width, needs.height), spec.curve, width: w, height: h)
                drawn = PhotoWash.apply(drawn, width: w, height: h, spec: spec, seed: golden.seed)
                drawn = WallpaperTexture.shine(drawn, spec, width: w, height: h, unit: golden.unit)
            }
            #expect(drawn.count == picture.rgba.count)
            let worst = zip(drawn, picture.rgba).map { abs(Int($0) - Int($1)) }.max()
            #expect(worst! <= 1, "\(picture.line)")
        }
    }

    @Test func aBadCurveIsNoLine() {
        let colors = "gradient 0.80000 0.00000 0.000 0.40000 0.00000 0.000 "
        for bad in ["curve up 0.5", "curve vertical", "curve vertical x", "reflect", "reflect x"] {
            #expect(ColorWallpaper.read(colors + bad) == nil, "\(bad)")
        }
    }

    /// The Mac's moving wallpaper is the masks over gradients; it has to be near the picture.
    @Test(arguments: ["curve vertical 0.700", "texture seeded 0.700 1.000 reflect 0.400", "texture hammered 0.700 1.000 reflect 0.900", "texture reeded 0.700 1.000 curve spherical 0.600 reflect 0.800"])
    func theMasksAreNearThePicture(_ surface: String) throws {
        let spec = try #require(ColorWallpaper.read("gradient 0.74000 0.15000 250.000 0.42000 0.14000 310.000 " + surface))
        let (w, h) = (180, 120)
        let picture = ColorWallpaper.render(spec, width: w, height: h, unit: 0.25)
        let masks = try #require(WallpaperTexture.masks(spec, width: w, height: h, unit: 0.25))
        let light = WallpaperTexture.Light(spec)
        let reach = WallpaperTexture.reach(spec)
        let sags = ColorWallpaper.sags(width: w)
        var total = 0.0
        for i in 0..<w * h {
            let t = ColorWallpaper.clamp(1 - (Double(h) - Double(i / w) - 0.5 - sags[i % w]) / Double(h))
            var v = ColorWallpaper.p3(ColorWallpaper.color(spec, at: t))
            func over(_ color: ColorWallpaper.Oklch, _ mask: [UInt8]) {
                if !mask.isEmpty { v += (ColorWallpaper.p3(color) - v) * (Double(mask[i]) / 255) }
            }
            over(ColorWallpaper.color(spec, at: ColorWallpaper.clamp(t + reach)), masks.below)
            over(ColorWallpaper.color(spec, at: ColorWallpaper.clamp(t - reach)), masks.above)
            over(light.shade(at: t), masks.shade)
            over(light.lit(at: t), masks.lit)
            over(light.lit(at: t), masks.box)
            for k in 0..<3 { total += abs(v[k] * 255 - Double(picture[i * 4 + k])) }
        }
        let mean = total / Double(w * h * 3)
        // The worst of these, a ball of reeded glass, was 4.1 of 255 when this was written.
        #expect(mean < 5)
    }
}
