import Foundation

/// The wallpaper's texture: a surface, such as damask or plaster, that the
/// gradient itself lights.
///
/// A port of Android's `WallpaperTexture.kt`, which explains the light and
/// each choice. `WallpaperSurface` draws each surface.
public enum WallpaperTexture {
    /// A surface. The raw value is the key a wallpaper is kept with.
    public enum Kind: String, CaseIterable, Sendable {
        case damask, linen, herringbone, reeded, seeded, plaster, hammered, mosaic

        public var label: String { rawValue.capitalized }

        /// Its tile's width in points at a size of 1.
        public var across: Double {
            switch self {
            case .damask: 190
            case .linen: 125
            case .herringbone: 80
            case .reeded: 72
            case .seeded: 240
            case .plaster, .hammered: 300
            case .mosaic: 256
            }
        }

        /// Its tile's height in points at a size of 1.
        var down: Double {
            switch self {
            case .damask: 285
            case .reeded: 24
            default: across
            }
        }

        /// How far down its tile the screen's middle is: Damask's is the middle of a figure.
        var middle: Double { self == .damask ? 0.75 : 0.5 }

        /// The fall that leans as far as 0.7 of the most a normal can.
        var slope: Double {
            switch self {
            case .damask, .linen, .mosaic: 1
            case .herringbone: 0.75
            case .reeded: 1.05
            case .seeded: 0.8
            case .plaster: 0.24
            case .hammered: 0.95
            }
        }
    }

    public static let sizeRange = 0.5...2.0

    /// `kind` at `depth`, from 0 (flat) to 1, and `size`, its tile's scale.
    public struct Texture: Equatable, Sendable {
        public var kind: Kind
        public var depth: Double
        public var size: Double

        public init(_ kind: Kind, depth: Double = 0.6, size: Double = 1) {
            self.kind = kind
            self.depth = depth
            self.size = size
        }
    }

    /// One tile: for each pixel the normal's lean across and down (-1 to 1,
    /// positive right and down) and how much the surface itself catches the light.
    struct Tile: Sendable {
        let w: Int
        let h: Int
        let values: [SIMD3<Float>]
    }

    /// The last tile made, since a drag of the colors asks for the same one.
    private final class Last: @unchecked Sendable {
        private let lock = NSLock()
        private var kind: Kind?
        private var tile: Tile?

        func tile(_ kind: Kind, width w: Int, make: () -> Tile) -> Tile {
            lock.withLock {
                if let tile, self.kind == kind, tile.w == w { return tile }
                let made = make()
                self.kind = kind
                tile = made
                return made
            }
        }
    }

    private static let last = Last()

    /// `texture`'s tile at `unit` pixels a point: a whole number of pixels
    /// each way, so it repeats with no seam and is drawn unscaled.
    static func tile(_ texture: Texture, unit: Double) -> Tile {
        let size = min(max(texture.size, sizeRange.lowerBound), sizeRange.upperBound)
        let w = max(Int((texture.kind.across * size * unit).rounded()), 1)
        return last.tile(texture.kind, width: w) { WallpaperSurface.tile(texture.kind, width: w) }
    }

    /// The pixel of `kind`'s `tile` at the top left of a picture `w` by `h`.
    /// It puts the tile's middle at the picture's, so a change of size grows
    /// the texture from there.
    static func start(_ kind: Kind, _ tile: Tile, width w: Int, height h: Int) -> (x: Int, y: Int) {
        func whole(_ v: Double, _ n: Int) -> Int { (Int(v.rounded(.down)) % n + n) % n }
        return (whole(Double(tile.w - w) / 2, tile.w), whole(Double(tile.h) * kind.middle - Double(h) / 2, tile.h))
    }

    /// Steps down the gradient in a `Light`'s table.
    static let steps = 256
    static let side = -0.5
    static let rake = 0.35
    private static let pull = 0.35

    /// The light a gradient gives, and the colors a slope turns to by its place down that gradient.
    public struct Light: Sendable {
        private let spec: ColorWallpaper.Spec
        private let lightest: ColorWallpaper.Oklch
        private let darkest: ColorWallpaper.Oklch
        /// Where the light is, 0 at the gradient's top and 1 at its bottom; one at an end stands past it.
        let place: Double

        public init(_ spec: ColorWallpaper.Spec) {
            self.spec = spec
            let colors = (0...steps).map { ColorWallpaper.color(spec, at: Double($0) / Double(steps)) }
            var high = 0
            var low = 0
            for i in 1...steps {
                if colors[i].l > colors[high].l + 1e-4 { high = i }
                if colors[i].l < colors[low].l - 1e-4 { low = i }
            }
            lightest = colors[high]
            darkest = colors[low]
            let t = Double(high) / Double(steps)
            place = t < 0.25 ? -rake + (0.25 + rake) * t / 0.25 : t > 0.75 ? 1 + rake - (0.25 + rake) * (1 - t) / 0.25 : t
        }

        /// The color of a slope full in the light, `t` of the way down.
        public func lit(at t: Double) -> ColorWallpaper.Oklch {
            var c = toward(ColorWallpaper.color(spec, at: t), lightest)
            c.l += min(0.18, max(0.99 - c.l, 0) * 0.75)
            return c
        }

        /// The color of a slope full in the shade, `t` of the way down.
        public func shade(at t: Double) -> ColorWallpaper.Oklch {
            var c = toward(ColorWallpaper.color(spec, at: t), darkest)
            c.l -= min(0.16, c.l * 0.5)
            return c
        }

        /// `pull` of the way from `a` to `b`, straight across OKLab.
        private func toward(_ a: ColorWallpaper.Oklch, _ b: ColorWallpaper.Oklch) -> ColorWallpaper.Oklch {
            func lab(_ c: ColorWallpaper.Oklch) -> SIMD3<Double> { SIMD3(c.l, c.c * cos(c.h * .pi / 180), c.c * sin(c.h * .pi / 180)) }
            let v = lab(a) + (lab(b) - lab(a)) * pull
            return .init(v.x, hypot(v.y, v.z), ColorWallpaper.turn(atan2(v.z, v.y) * 180 / .pi))
        }
    }

    /// How a pixel faces the light, from -1 (in the shade) to 1 (lit): `n`
    /// is the tile's value there, `t` its place down the gradient, and `ux`
    /// how far the gradient's own direction there leans across.
    @inline(__always)
    static func face(_ n: SIMD3<Float>, _ t: Double, _ ux: Double, light: Double, depth: Double) -> Float {
        let q = min(max((t - light) / rake, -1), 1)
        let lean = Double(n.x) * (ux * q + side) - Double(n.y) * (1 - ux * ux).squareRoot() * q
        return Float(min(max((lean + Double(n.z)) * depth, -1), 1))
    }

    /// `spec`'s texture over a picture `w` by `h`, at `unit` pixels a point.
    struct Painter {
        private let tile: Tile
        private let start: (x: Int, y: Int)
        private let light: Light
        private let lit: [SIMD3<Float>]
        private let shade: [SIMD3<Float>]
        private let depth: Double
        private let leans: [Double]

        /// `colors` false leaves out the tables `paint` needs.
        init?(_ spec: ColorWallpaper.Spec, width w: Int, height h: Int, unit: Double, colors: Bool = true) {
            guard let texture = spec.texture else { return nil }
            tile = WallpaperTexture.tile(texture, unit: unit)
            start = WallpaperTexture.start(texture.kind, tile, width: w, height: h)
            let light = Light(spec)
            self.light = light
            func table(_ color: (Double) -> ColorWallpaper.Oklch) -> [SIMD3<Float>] {
                colors ? (0...steps).map { SIMD3<Float>(ColorWallpaper.p3(color(Double($0) / Double(steps)))) * 255 } : []
            }
            lit = table(light.lit)
            shade = table(light.shade)
            depth = min(max(texture.depth, 0), 1)
            leans = (0..<w).map { (Double(w) / 2 - (Double($0) + 0.5)) / (2 * Double(w)) }
        }

        @inline(__always)
        func face(_ x: Int, _ y: Int, _ t: Double) -> Float {
            WallpaperTexture.face(tile.values[(y + start.y) % tile.h * tile.w + (x + start.x) % tile.w], t, leans[x], light: light.place, depth: depth)
        }

        /// `color`, the gradient's at pixel `x`, `y`, turned by how the texture faces there.
        @inline(__always)
        func paint(_ color: SIMD3<Float>, _ x: Int, _ y: Int, _ t: Double) -> SIMD3<Float> {
            let face = face(x, y, t)
            let s = t * Double(steps)
            let i = min(Int(s), steps - 1)
            let f = Float(s - Double(i))
            let to = face < 0 ? shade[i] + (shade[i + 1] - shade[i]) * f : lit[i] + (lit[i + 1] - lit[i]) * f
            return color + (to - color) * abs(face)
        }
    }

    /// How far each pixel of a picture faces the light and turns from it, 0
    /// to 255, for a gradient drawn elsewhere: `lit` and `shade` are the
    /// masks of `Light.lit` and `Light.shade` over it. Nil without a texture.
    public static func masks(_ spec: ColorWallpaper.Spec, width w: Int, height h: Int, unit: Double) -> (lit: [UInt8], shade: [UInt8])? {
        guard w > 0, h > 0, let painter = Painter(spec, width: w, height: h, unit: unit, colors: false) else { return nil }
        let sags = ColorWallpaper.sags(width: w)
        var lit = [UInt8](repeating: 0, count: w * h)
        var shade = lit
        for y in 0..<h {
            let fromBottom = Double(h) - (Double(y) + 0.5)
            for x in 0..<w {
                let face = painter.face(x, y, ColorWallpaper.clamp(1 - (fromBottom - sags[x]) / Double(h)))
                if face > 0 { lit[y * w + x] = UInt8(face * 255 + 0.5) } else { shade[y * w + x] = UInt8(-face * 255 + 0.5) }
            }
        }
        return (lit, shade)
    }
}
