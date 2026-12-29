import Testing
@testable import WallpaperKit

struct PhotoWashTests {
    @Test func aBlendStartsWholeAndBlendAtHalf() {
        for blend in PhotoWash.Blend.allCases where blend != .none { #expect(blend.amount == (blend == .tint ? 0.5 : 1)) }
    }
}
