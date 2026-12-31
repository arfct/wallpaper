import Foundation
import Testing
@testable import WallpaperKit

/// Holds the port to `android/wallpaper-core/src/test/resources/golden.json`, which Android's
/// `WallpaperFixtureTest` writes from the code this was ported from.
struct WallpaperFixtureTests {
    struct Golden: Decodable {
        struct Picture: Decodable {
            let line: String
            let unit: Double?
            let rgba: Data
        }
        struct Place: Decodable {
            let hue, s, v: Double
            let color, darker, around: [Double]
        }
        let width, height: Int
        let seed: Int64
        let pictures: [Picture]
        let field: [Place]
    }

    static let golden: Golden = {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let data = try! Data(contentsOf: root.appendingPathComponent("android/wallpaper-core/src/test/resources/golden.json"))
        return try! JSONDecoder().decode(Golden.self, from: data)
    }()

    /// The fixture's photo: red across, green down, blue a pattern of both.
    static func photo(_ w: Int, _ h: Int) -> [UInt8] {
        (0..<w * h).flatMap { i -> [UInt8] in
            let (x, y) = (i % w, i / w)
            return [UInt8(x * 255 / (w - 1)), UInt8(y * 255 / (h - 1)), UInt8((x * 37 + y * 53) % 256), 255]
        }
    }

    @Test func drawsWhatAndroidDraws() throws {
        let golden = Self.golden
        #expect(golden.pictures.count == 46)
        for picture in golden.pictures {
            let spec = try #require(ColorWallpaper.read(picture.line))
            let drawn = spec.wash == nil
                ? ColorWallpaper.render(spec, width: golden.width, height: golden.height, seed: golden.seed, unit: picture.unit)
                : PhotoWash.apply(Self.photo(golden.width, golden.height), width: golden.width, height: golden.height, spec: spec, seed: golden.seed)
            #expect(drawn.count == picture.rgba.count)
            // One step: the last bit of a platform's cos or pow can round a channel the other way.
            let worst = zip(drawn, picture.rgba).map { abs(Int($0) - Int($1)) }.max()
            #expect(worst! <= 1, "\(picture.line)")
        }
    }

    @Test func fieldAndShadesMatchAndroid() {
        for place in Self.golden.field {
            let color = ColorWallpaper.okhsv(place.hue, place.s, place.v)
            let darker = ColorWallpaper.darker(color, by: 0.2)
            let auto = ColorWallpaper.Spec(first: color, gradient: true)
            let (top, bottom) = (auto.top, auto.bottom)
            for (a, b) in zip([color.l, color.c, color.h, darker.l, darker.c, darker.h, top.l, top.c, top.h, bottom.l, bottom.c, bottom.h], place.color + place.darker + place.around) {
                #expect(abs(a - b) < 1e-6)
            }
            let back = ColorWallpaper.hsv(color, hue: place.hue)
            #expect(abs(back.s - place.s) < 1e-3 && abs(back.v - place.v) < 1e-3)
        }
    }

    @Test func aSpecIsKeptAsAndroidKeepsIt() throws {
        for line in Self.golden.pictures.map(\.line) {
            #expect(ColorWallpaper.write(try #require(ColorWallpaper.read(line))) == line)
        }
        for bad in ["", "plaid 0.5 0.1 250", "solid 0.5 0.1", "solid 0.5 x 250", "solid 0.5 0.1 250 wash sepia 0.5", "gradient 0.5 0.1 250 0.2 0.1 250 mid 0.4 0.1", "solid 0.5 0.1 250 texture linen", "solid 0.5 0.1 250 texture linen 0.5 x"] {
            #expect(ColorWallpaper.read(bad) == nil, "\(bad)")
        }
    }

    @Test func anUnknownTextureKeepsItsColors() {
        let line = "gradient 0.70000 0.15000 60.000"
        #expect(ColorWallpaper.read(line + " texture tweed 0.500 1.000") == ColorWallpaper.read(line))
    }

    /// Both platforms ship the files `tools/textures.py` wrote.
    @Test func theShapesAreAndroids() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        for name in ["damask", "mosaic"] {
            let mine = root.appendingPathComponent("apple/WallpaperKit/Sources/WallpaperKit/Textures/\(name)")
            let androids = root.appendingPathComponent("android/wallpaper-core/src/main/resources/com/artifact/wallpaper/core/textures/\(name)")
            #expect(try Data(contentsOf: mine) == Data(contentsOf: androids))
        }
    }

    /// A texture twice the size is the same shapes with twice the pixels: averaged down, it is the smaller one.
    @Test func aLargerTextureIsTheSameShapes() {
        for kind in WallpaperTexture.Kind.allCases {
            // Even, so the middle of the screen is between the same pixels in both.
            let (w, h) = (Int(kind.across) * 3 / 2 * 2, Int(kind.down) * 3 / 2 * 2)
            let small = WallpaperSurface.tile(kind, width: w, height: h, scale: 3), large = WallpaperSurface.tile(kind, width: w * 2, height: h * 2, scale: 6)
            #expect(large.w == small.w * 2 && large.h == small.h * 2)
            var off: Float = 0
            for y in 0..<small.h {
                for x in 0..<small.w {
                    let i = 2 * y * large.w + 2 * x
                    let mean = (large.values[i] + large.values[i + 1] + large.values[i + large.w] + large.values[i + large.w + 1]) / 4
                    let d = mean - small.values[y * small.w + x]
                    off += abs(d.x) + abs(d.y) + abs(d.z)
                }
            }
            #expect(off / Float(small.w * small.h * 3) < 0.05, "\(kind)")
        }
    }

    /// The Mac's moving wallpaper lays the lit and shaded colors over the gradient by these masks.
    @Test func theMasksDrawThePicture() throws {
        let spec = ColorWallpaper.Spec(first: .init(0.8, 0.1, 90), gradient: true, second: .init(0.4, 0.1, 280), texture: .init(.hammered, depth: 1))
        let (w, h) = (60, 80)
        let masks = try #require(WallpaperTexture.masks(spec, width: w, height: h, unit: 0.5))
        let light = WallpaperTexture.Light(spec)
        let drawn = ColorWallpaper.render(spec, width: w, height: h, unit: 0.5)
        let sags = ColorWallpaper.sags(width: w)
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x
                #expect(masks.lit[i] == 0 || masks.shade[i] == 0)
                let t = ColorWallpaper.clamp(1 - (Double(h) - (Double(y) + 0.5) - sags[x]) / Double(h))
                var c = ColorWallpaper.p3(ColorWallpaper.color(spec, at: t))
                c += (ColorWallpaper.p3(light.lit(at: t)) - c) * Double(masks.lit[i]) / 255
                c += (ColorWallpaper.p3(light.shade(at: t)) - c) * Double(masks.shade[i]) / 255
                // The noise is 2 either way.
                #expect(abs(c.x * 255 - Double(drawn[i * 4])) < 4)
            }
        }
    }

    @Test func aBareWashIsThePhoto() {
        let photo = Self.photo(16, 20)
        var spec = ColorWallpaper.Spec(first: ColorWallpaper.firstColor)
        #expect(PhotoWash.apply(photo, width: 16, height: 20, spec: spec) == photo)
        spec.wash = PhotoWash.Wash(.multiply, amount: 0)
        #expect(PhotoWash.apply(photo, width: 16, height: 20, spec: spec) == photo)
    }
}
