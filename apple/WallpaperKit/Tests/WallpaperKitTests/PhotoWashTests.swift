import Testing
@testable import WallpaperKit

struct PhotoWashTests {
    @Test func theMenuGoesFromRecolorToFade() {
        #expect(PhotoWash.Blend.offered.map(\.label) == ["Recolor", "Darken", "Lighten", "Soft", "Bold", "Tint", "Fade"])
    }

    @Test func aBlendStartsWholeAndFadeAtHalf() {
        for blend in PhotoWash.Blend.allCases where blend != .none { #expect(blend.amount == (blend == .tint ? 0.5 : 1)) }
    }

    /// The top color takes the photo's highlights and the bottom one its shadows, so swapping them turns the photo over.
    @Test func recolorFollowsTheOrderOfItsColors() {
        let light = ColorWallpaper.Oklch(0.9, 0.08, 90), dark = ColorWallpaper.Oklch(0.25, 0.1, 30)
        let photo: [UInt8] = [0, 0, 0, 255, 255, 255, 255, 255]
        func ends(_ top: ColorWallpaper.Oklch, _ bottom: ColorWallpaper.Oklch) -> (black: Int, white: Int) {
            let out = PhotoWash.apply(photo, width: 2, height: 1, spec: .init(first: top, gradient: true, second: bottom, wash: .init(.duotone)))
            return (Int(out[1]), Int(out[5]))
        }
        let (up, down) = (ends(light, dark), ends(dark, light))
        #expect(up.white > up.black + 100)
        #expect(down.black > down.white + 100)
    }

    @Test func lightTopTurnsOnlyADarkTop() {
        let light = ColorWallpaper.Oklch(0.9, 0.08, 90), dark = ColorWallpaper.Oklch(0.25, 0.1, 30)
        let up = ColorWallpaper.Spec(first: light, gradient: true, second: dark, bias: 0.3)
        let down = ColorWallpaper.Spec(first: dark, gradient: true, second: light, bias: 0.7)
        #expect(up.lightTop == up)
        #expect(down.lightTop.first == light && down.lightTop.second == dark)
        #expect(abs(down.lightTop.bias - 0.3) < 1e-9)
        let auto = ColorWallpaper.Spec(first: dark, gradient: true)
        #expect(auto.lightTop == auto)
    }

    @Test func recolorsRandomPaletteHasItsLighterEndOnTop() {
        let spec = ColorWallpaper.Spec(first: ColorWallpaper.parse("#1e1e1e")!)
        for _ in 0..<50 {
            let next = WallpaperPalettes.random(spec, recolor: true)
            #expect(next.first.l >= next.second!.l)
        }
    }
}
