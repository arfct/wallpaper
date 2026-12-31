import Testing
@testable import WallpaperKit

struct WallpaperStopTests {
    private var spec: ColorWallpaper.Spec {
        var spec = ColorWallpaper.Spec(first: .init(0.74, 0.15, 250), gradient: true, second: .init(0.42, 0.14, 310))
        spec.texture = .init(.hammered)
        spec.curve = .init(.vertical, amount: 0.5)
        spec.reflect = 0.5
        return spec
    }

    @Test func oneNotStoppedDrawsTheSame() {
        let plain = ColorWallpaper.render(spec, width: 90, height: 200)
        #expect(WallpaperStop().during { ColorWallpaper.render(spec, width: 90, height: 200) } == plain)
    }

    @Test func aStoppedTileIsNotKept() {
        let stop = WallpaperStop()
        stop.stop()
        // A size no other test asks for.
        let stopped = stop.during { ColorWallpaper.render(spec, width: 91, height: 203, unit: 0.377) }
        #expect(stopped.allSatisfy { $0 == 0 })
        let drawn = ColorWallpaper.render(spec, width: 91, height: 203, unit: 0.377)
        #expect(drawn == ColorWallpaper.render(spec, width: 91, height: 203, unit: 0.377))
        let tile = WallpaperTexture.tile(spec.texture!, unit: 0.377, width: 91, height: 203, curve: spec.curve)
        #expect(tile.values.contains { $0 != .zero })
    }

    @Test func aPhotoIsStoppedToo() {
        let photo = [UInt8](repeating: 120, count: 40 * 60 * 4)
        var washed = spec
        washed.wash = PhotoWash.Wash(.duotone, amount: 1)
        let stop = WallpaperStop()
        #expect(stop.during { PhotoWash.apply(photo, width: 40, height: 60, spec: washed) } == PhotoWash.apply(photo, width: 40, height: 60, spec: washed))
        stop.stop()
        #expect(stop.during { PhotoWash.apply(photo, width: 40, height: 60, spec: washed) }.allSatisfy { $0 == 0 })
        #expect(stop.during { WallpaperTexture.shine(photo, washed, width: 40, height: 60, unit: 1) }.allSatisfy { $0 == 0 })
    }
}
