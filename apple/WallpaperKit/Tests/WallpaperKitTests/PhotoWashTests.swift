import Testing
@testable import WallpaperKit

struct PhotoWashTests {
    @Test func theMenuGoesFromRecolorToFade() {
        #expect(PhotoWash.Blend.offered.map(\.label) == ["Recolor", "Darken", "Lighten", "Soft", "Bold", "Tint", "Fade"])
    }

    @Test func aBlendStartsWholeAndFadeAtHalf() {
        for blend in PhotoWash.Blend.allCases where blend != .none { #expect(blend.amount == (blend == .tint ? 0.5 : 1)) }
    }
}
