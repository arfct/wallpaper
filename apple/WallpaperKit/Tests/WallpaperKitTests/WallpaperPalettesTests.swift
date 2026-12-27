import Testing
@testable import WallpaperKit

struct WallpaperPalettesTests {
    @Test func offersThePalettesAGradientHolds() {
        #expect(WallpaperPalettes.all.filter { $0.count == 2 }.count == 124)
        #expect(WallpaperPalettes.all.filter { $0.count == 3 }.count == 175)
        #expect(WallpaperPalettes.all.contains(["#d96629", "#0093a5"].map { ColorWallpaper.parse($0)! }))
    }

    @Test func aRandomPaletteKeepsTheTextureAndIsNeverTheSame() {
        let texture = WallpaperTexture.Texture(.linen)
        var spec = ColorWallpaper.Spec(first: ColorWallpaper.firstColor, bias: 0.3, texture: texture)
        for _ in 0..<200 {
            let next = WallpaperPalettes.random(spec)
            #expect(next != spec)
            #expect(next.texture == texture)
            #expect(next.bias == 0.5)
            spec = next
        }
    }
}
