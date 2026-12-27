import Foundation
import Testing
@testable import WallpaperKit

/// Holds the port to `android/wallpaper-core/src/test/resources/golden.json`, which Android's
/// `WallpaperFixtureTest` writes from the code this was ported from.
struct WallpaperFixtureTests {
    struct Golden: Decodable {
        struct Picture: Decodable {
            let line: String
            let rgba: Data
        }
        struct Place: Decodable {
            let hue, s, v: Double
            let color, darker: [Double]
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
        #expect(golden.pictures.count == 22)
        for picture in golden.pictures {
            let spec = try #require(ColorWallpaper.read(picture.line))
            let drawn = spec.wash == nil
                ? ColorWallpaper.render(spec, width: golden.width, height: golden.height, seed: golden.seed)
                : PhotoWash.apply(Self.photo(golden.width, golden.height), width: golden.width, height: golden.height, spec: spec, seed: golden.seed)
            #expect(drawn.count == picture.rgba.count)
            // One step: the last bit of a platform's cos or pow can round a channel the other way.
            let worst = zip(drawn, picture.rgba).map { abs(Int($0) - Int($1)) }.max()
            #expect(worst! <= 1, "\(picture.line)")
        }
    }

    @Test func fieldAndDarkerMatchAndroid() {
        for place in Self.golden.field {
            let color = ColorWallpaper.okhsv(place.hue, place.s, place.v)
            let darker = ColorWallpaper.darker(color)
            for (a, b) in zip([color.l, color.c, color.h, darker.l, darker.c, darker.h], place.color + place.darker) {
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
        for bad in ["", "plaid 0.5 0.1 250", "solid 0.5 0.1", "solid 0.5 x 250", "solid 0.5 0.1 250 wash sepia 0.5", "gradient 0.5 0.1 250 0.2 0.1 250 mid 0.4 0.1"] {
            #expect(ColorWallpaper.read(bad) == nil, "\(bad)")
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
