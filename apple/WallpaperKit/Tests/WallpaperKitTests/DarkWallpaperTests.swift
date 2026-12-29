import Testing
@testable import WallpaperKit

struct DarkWallpaperTests {
    @Test func darkIsNeverLighterNorMoreVivid() {
        for h in stride(from: 0.0, to: 360, by: 30) {
            var last = -1.0
            for l in stride(from: 0.0, through: 1, by: 0.05) {
                let color = ColorWallpaper.fit(.init(l, 0.12, h))
                let dark = ColorWallpaper.dark(color)
                #expect(dark.l <= color.l + 1e-9 && dark.c <= color.c + 1e-9)
                #expect(dark.l < 0.42 && dark.l >= last)
                last = dark.l
            }
        }
    }

    @Test func aDarkSpecKeepsItsShape() throws {
        let spec = try #require(ColorWallpaper.read("gradient 0.9 0.05 90 0.5 0.1 280 mid 0.7 0.1 20 0.4 texture linen 0.500 1.000"))
        let dark = spec.dark
        #expect(dark.gradient && dark.texture == spec.texture && dark.bias == spec.bias)
        #expect(dark.first.l > dark.mid!.l && dark.mid!.l > dark.second!.l)
        #expect(ColorWallpaper.Spec(first: spec.first, gradient: true).dark.isAuto)
    }
}
