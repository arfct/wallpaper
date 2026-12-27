import Foundation

/// The wallpaper's texture: a surface, such as damask or plaster, that the
/// gradient itself lights.
///
/// A port of Android's `WallpaperTexture.kt`, which explains the light and
/// each choice. The tiles are the same files, both written by
/// `tools/textures.py`.
public enum WallpaperTexture {
    /// A surface. The raw value is the key a wallpaper is kept with.
    public enum Kind: String, CaseIterable, Sendable {
        case damask, linen, herringbone, fluted, plaster, hammered, mosaic

        public var label: String { rawValue.capitalized }

        /// Its tile's width in points at a size of 1.
        public var across: Double {
            switch self {
            case .damask: 190
            case .linen: 150
            case .herringbone: 80
            case .fluted: 72
            case .plaster, .hammered: 300
            case .mosaic: 256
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

    private static func kept(_ kind: Kind) -> Tile {
        guard let file = Bundle.module.url(forResource: kind.rawValue, withExtension: nil, subdirectory: "Textures"),
              let data = try? (Data(contentsOf: file) as NSData).decompressed(using: .zlib) else { fatalError("no texture \(kind.rawValue)") }
        let bytes = [UInt8](data as Data)
        let w = Int(bytes[0]) << 8 | Int(bytes[1])
        let h = Int(bytes[2]) << 8 | Int(bytes[3])
        let n = w * h
        func value(_ i: Int) -> Float { (Float(bytes[4 + i]) - 128) / 127 }
        return Tile(w: w, h: h, values: (0..<n).map { SIMD3(value($0), value(n + $0), value(2 * n + $0)) })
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
        return last.tile(texture.kind, width: w) {
            let from = kept(texture.kind)
            return scaled(from, w, max(Int((Double(w) * Double(from.h) / Double(from.w)).rounded()), 1))
        }
    }

    /// `from` scaled to `w` by `h`, wrapping at its edges: linear between
    /// its pixels when larger, their weighted mean when smaller.
    private static func scaled(_ from: Tile, _ w: Int, _ h: Int) -> Tile {
        let across = weights(from.w, w)
        let down = weights(from.h, h)
        var rows = [SIMD3<Float>](repeating: .zero, count: w * from.h)
        for y in 0..<from.h {
            for x in 0..<w {
                var sum = SIMD3<Float>.zero
                for (at, weight) in across[x] { sum += from.values[y * from.w + at] * weight }
                rows[y * w + x] = sum
            }
        }
        var out = [SIMD3<Float>](repeating: .zero, count: w * h)
        for y in 0..<h {
            for (at, weight) in down[y] {
                for x in 0..<w { out[y * w + x] += rows[at * w + x] * weight }
            }
        }
        return Tile(w: w, h: h, values: out)
    }

    private static func weights(_ from: Int, _ to: Int) -> [[(Int, Float)]] {
        let step = Double(from) / Double(to)
        let reach = max(step, 1)
        return (0..<to).map { i in
            let middle = (Double(i) + 0.5) * step - 0.5
            let raw = (Int((middle - reach).rounded(.up))...Int((middle + reach).rounded(.down))).map { ($0, 1 - abs(Double($0) - middle) / reach) }
            let sum = raw.reduce(0) { $0 + $1.1 }
            return raw.map { (($0.0 % from + from) % from, Float($0.1 / sum)) }
        }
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

    /// `spec`'s texture over a picture `w` wide, at `unit` pixels a point.
    struct Painter {
        private let tile: Tile
        private let light: Light
        private let lit: [SIMD3<Float>]
        private let shade: [SIMD3<Float>]
        private let depth: Double
        private let leans: [Double]

        /// `colors` false leaves out the tables `paint` needs.
        init?(_ spec: ColorWallpaper.Spec, width w: Int, unit: Double, colors: Bool = true) {
            guard let texture = spec.texture else { return nil }
            tile = WallpaperTexture.tile(texture, unit: unit)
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
            WallpaperTexture.face(tile.values[y % tile.h * tile.w + x % tile.w], t, leans[x], light: light.place, depth: depth)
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
        guard w > 0, h > 0, let painter = Painter(spec, width: w, unit: unit, colors: false) else { return nil }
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
