import Foundation
import Testing
@testable import WallpaperKit

/// Holds a photo seen through a texture, a Highlight on one, and the strip of hues to `web/test/glass.json`, which the web's `glass-fixture.test.ts` writes.
struct WallpaperGlassTests {
    struct Golden: Decodable {
        struct Picture: Decodable {
            let line: String
            let rgba: Data
        }
        let width, height: Int
        let unit: Double
        let seed: Int64
        let hues: [[Double]]
        let pictures: [Picture]
    }

    static let golden: Golden = {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        return try! JSONDecoder().decode(Golden.self, from: Data(contentsOf: root.appendingPathComponent("web/test/glass.json")))
    }()

    static func draw(_ spec: ColorWallpaper.Spec, width w: Int, height h: Int, unit: Double, seed: Int64) -> [UInt8] {
        let needs = WallpaperCurve.needs(spec.curve, width: w, height: h)
        let seen = WallpaperTexture.behind(WallpaperCurveTests.photo(needs.width, needs.height), spec, width: w, height: h, unit: unit)
        return WallpaperTexture.shine(PhotoWash.apply(seen, width: w, height: h, spec: spec, seed: seed), spec, width: w, height: h, unit: unit)
    }

    @Test func drawsWhatTheWebDraws() throws {
        let golden = Self.golden
        #expect(golden.pictures.count == 26)
        for picture in golden.pictures {
            let spec = try #require(ColorWallpaper.read(picture.line))
            #expect(ColorWallpaper.write(spec) == picture.line)
            let drawn = Self.draw(spec, width: golden.width, height: golden.height, unit: golden.unit, seed: golden.seed)
            #expect(drawn.count == picture.rgba.count)
            let worst = zip(drawn, picture.rgba).map { abs(Int($0) - Int($1)) }.max()
            #expect(worst! <= 1, "\(picture.line)")
        }
    }

    @Test func theHuesAreTheWebs() {
        let hues = ColorWallpaper.hues(0.15)
        #expect(hues.count == 181 && hues.count == Self.golden.hues.count)
        for (hue, kept) in zip(hues, Self.golden.hues) {
            #expect(abs(hue.l - kept[0]) < 2e-6 && abs(hue.c - kept[1]) < 2e-6 && hue.h == kept[2], "\(kept)")
        }
    }

    @Test(arguments: WallpaperTexture.Kind.allCases)
    func aFlatTextureLeavesThePhotoAlone(_ kind: WallpaperTexture.Kind) {
        let (w, h) = (60, 45)
        let photo = WallpaperCurveTests.photo(w, h)
        var spec = ColorWallpaper.Spec(first: ColorWallpaper.firstColor, texture: .init(kind, depth: 0))
        #expect(WallpaperTexture.behind(photo, spec, width: w, height: h, unit: 1) == photo)
        spec.texture?.depth = 1
        #expect(WallpaperTexture.behind(photo, spec, width: w, height: h, unit: 1) != photo)
    }

    @Test func aHighlightOnlyLightensAndNeedsASlope() throws {
        let (w, h) = (120, 90)
        let gray = [UInt8](repeating: 100, count: w * h * 4)
        func lit(_ rest: String) throws -> [UInt8] {
            let spec = try #require(ColorWallpaper.read("gradient 0.80000 0.00000 0.000 0.40000 0.00000 0.000 " + rest))
            return WallpaperTexture.shine(gray, spec, width: w, height: h, unit: 1)
        }
        #expect(try lit("reflect 1") == gray)
        for slope in ["texture reeded 1 1", "curve vertical 0.8"] {
            let (plain, shone) = (try lit(slope), try lit(slope + " reflect 1"))
            #expect(zip(plain, shone).allSatisfy { $0 <= $1 })
            #expect(zip(plain, shone).contains { Int($1) > Int($0) + 20 })
        }
    }
}
