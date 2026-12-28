import Testing
@testable import WallpaperKit

/// A light that was put somewhere.
struct WallpaperLightTests {
    private static let (w, h) = (80, 160)

    private static func spec(_ light: SIMD2<Double>?) -> ColorWallpaper.Spec {
        var spec = ColorWallpaper.Spec(first: .init(0.5, 0.1, 280), texture: .init(.hammered), reflect: 0.6)
        spec.light = light
        return spec
    }

    /// The mean value of the quarter of the picture at `right` and `low`.
    private static func mean(_ px: [UInt8], right: Bool, low: Bool) -> Double {
        var sum = 0
        for y in (low ? h / 2 : 0)..<(low ? h : h / 2) {
            for x in (right ? w / 2 : 0)..<(right ? w : w / 2) { sum += Int(px[(y * w + x) * 4]) + Int(px[(y * w + x) * 4 + 1]) + Int(px[(y * w + x) * 4 + 2]) }
        }
        return Double(sum) / Double(w * h / 4 * 3)
    }

    @Test(arguments: [false, true], [false, true]) func aQuarterIsLightestWithTheLightInIt(right: Bool, low: Bool) {
        func lit(_ r: Bool, _ l: Bool) -> Double {
            let px = ColorWallpaper.render(Self.spec(SIMD2(r ? 0.75 : 0.25, l ? 0.75 : 0.25)), width: Self.w, height: Self.h, unit: 0.4)
            return Self.mean(px, right: right, low: low)
        }
        let own = lit(right, low)
        for r in [false, true] { for l in [false, true] where (r, l) != (right, low) { #expect(own > lit(r, l) + 2) } }
    }

    @Test func itGoesWithTheSurfaceAndNotTheLine() {
        let spec = Self.spec(SIMD2(0.2, 0.3))
        #expect(ColorWallpaper.write(spec) == ColorWallpaper.write(Self.spec(nil)))
        #expect(ColorWallpaper.Spec(first: spec.first).surfaced(as: spec).light == spec.light)
        #expect(spec.dark.light == spec.light)
    }
}
