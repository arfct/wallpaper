import Foundation

/// The wallpaper's texture: a surface, such as damask or plaster, that the
/// gradient itself lights.
///
/// A port of Android's `WallpaperTexture.kt`, which explains the light and
/// each choice. `WallpaperSurface` draws the surfaces that are a tile, and
/// `WallpaperScatter` the ones that never repeat.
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

        /// The Highlight it starts with: glass and metal shine, and cloth doesn't.
        public var shine: Double {
            switch self {
            case .linen, .plaster: 0
            case .herringbone: 0.1
            case .damask: 0.2
            case .seeded, .mosaic: 0.4
            case .reeded: 0.8
            case .hammered: 0.9
            }
        }

        /// How far in points a slope all the way over moves the photo seen through it.
        var bends: Double {
            switch self {
            case .mosaic: 0
            case .linen: 6
            case .herringbone: 7
            case .damask: 14
            case .reeded: 16
            case .plaster: 22
            case .hammered: 28
            case .seeded: 30
            }
        }

        /// How far in points it scatters the photo seen through it: plaster soaks it up, and clear glass hardly does.
        var blurs: Double {
            switch self {
            case .seeded: 1
            case .linen: 1.2
            case .damask: 1.5
            case .herringbone, .mosaic: 1.6
            case .hammered: 3
            case .plaster: 5
            case .reeded: 1.8
            }
        }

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

    /// What a `Tile` is kept by. `scale` is a sheet's pixels a point; a tile's size says its own.
    private struct Shape: Equatable {
        let kind: Kind
        let w, h: Int
        let scale: Double
    }

    /// The last tiles made, since a drag of the colors asks for the same ones: the editor draws the wallpaper at two sizes, each also at a smaller one while it changes.
    private final class Last: @unchecked Sendable {
        private let lock = NSLock()
        private var tiles: [(shape: Shape, tile: Tile)] = []

        func tile(_ shape: Shape, make: () -> Tile) -> Tile {
            let kept = lock.withLock { () -> Tile? in
                guard let at = tiles.firstIndex(where: { $0.shape == shape }) else { return nil }
                tiles.append(tiles.remove(at: at))
                return tiles[tiles.count - 1].tile
            }
            if let kept { return kept }
            // Made outside the lock, so a small one doesn't wait for a large one.
            let tile = make()
            // A stopped one is unfinished.
            if WallpaperStop.current?.isStopped == true { return tile }
            lock.withLock {
                tiles.append((shape, tile))
                if tiles.count > 4 { tiles.removeFirst() }
            }
            return tile
        }
    }

    private static let last = Last()

    /// What a picture `w` by `h` at `unit` pixels a point needs of `texture`: a
    /// tile a whole number of pixels each way, so it repeats with no seam and
    /// is drawn unscaled, or for one that never repeats as much as shows of it
    /// on `curve`.
    static func tile(_ texture: Texture, unit: Double, width w: Int, height h: Int, curve: WallpaperCurve.Curve? = nil) -> Tile {
        let (kind, scale) = (texture.kind, scale(texture) * unit)
        let shape: Shape
        if WallpaperScatter.sheet(kind) != nil {
            let seen = WallpaperCurve.shows(curve, width: w, height: h)
            // As much more at each side, so its middle is the picture's, and two pixels to read between.
            func most(_ n: Int, _ shows: Double) -> Int { n + 2 * (Int(((shows - Double(n)) / 2).rounded(.up)) + 2) }
            shape = Shape(kind: kind, w: most(w, seen.x), h: most(h, seen.y), scale: scale)
        } else {
            let tw = max(Int((kind.across * scale).rounded()), 1)
            shape = Shape(kind: kind, w: tw, h: max(Int((Double(tw) * kind.down / kind.across).rounded()), 1), scale: 0)
        }
        return last.tile(shape) { WallpaperSurface.tile(kind, width: shape.w, height: shape.h, scale: scale) }
    }

    private static func scale(_ texture: Texture) -> Double { min(max(texture.size, sizeRange.lowerBound), sizeRange.upperBound) }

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
        /// How far down the gradient it is lightest, 0 to 1.
        public let height: Double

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
            height = t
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

    /// How a pixel faces the light, from -1 (in the shade) to 1 (lit): `n` is
    /// its lean across and down and its sheen, `t` its place down the gradient,
    /// and `ux` how far the gradient's own direction there leans across.
    @inline(__always)
    static func face(_ n: SIMD3<Double>, _ t: Double, _ ux: Double, light: Double) -> Float {
        let q = min(max((t - light) / rake, -1), 1)
        let lean = n.x * (ux * q + side) - n.y * (1 - ux * ux).squareRoot() * q
        return Float(min(max(lean + n.z, -1), 1))
    }

    /// How far down the gradient a slope all the way over reflects from.
    private static let wrap = 0.45
    /// The leans between which a slope goes from none to all of itself in the lightboxes.
    private static let settle = (0.04, 0.2)

    /// A lightbox's glow on the sphere a slope reflects, `along` and `across` from its middle.
    @inline(__always)
    private static func glow(_ along: Double, _ across: Double) -> Double {
        let (a, b) = ((along - 0.6) / 0.6, across / 0.75)
        let near = max(1 - a * a - b * b, 0)
        return near * near
    }

    /// The light a slope reflects from the two: one where the light is, `q` above or below, and a dimmer one at the left.
    @inline(__always)
    private static func boxes(_ n: SIMD2<Double>, _ q: Double) -> Double {
        let up = q > 0 ? -n.y : q < 0 ? n.y : 0
        return 1 - (1 - glow(up, n.x) * abs(q)) * (1 - glow(-n.x, n.y) * 0.6)
    }

    /// A light put over the sheet, at a place on the picture.
    private struct Lamp {
        /// In pixels.
        let at: SIMD2<Double>
        let height: Double
        /// How far over the sheet it is, in pictures' heights, and how small its glow.
        private static let over = 0.5
        private static let tight = 14.0
        /// How much a full Highlight darkens the sheet far from it.
        private static let dims = 0.55
        /// How strong it is, 0 to 1. A weak Highlight still shows where it is.
        let strength: Double

        /// From the light to a pixel, in pictures' heights.
        @inline(__always)
        func away(_ x: Int, _ y: Int) -> SIMD2<Double> { (SIMD2(Double(x) + 0.5, Double(y) + 0.5) - at) / height }

        /// As `WallpaperTexture.face`, for a slope `away` from it.
        @inline(__always)
        func face(_ n: SIMD3<Double>, _ away: SIMD2<Double>) -> Float {
            let toward = (away / rake).clamped(lowerBound: SIMD2(repeating: -1), upperBound: SIMD2(repeating: 1))
            let far = min((away * away).sum().squareRoot() / 0.8, 1)
            let dim = Self.dims * strength * far * far * (3 - 2 * far)
            return Float(min(max(n.z - n.x * toward.x - n.y * toward.y - dim, -1), 1))
        }

        /// How much of it a slope reflects straight out of the screen.
        @inline(__always)
        func glow(_ n: SIMD2<Double>, _ away: SIMD2<Double>) -> Double {
            let far = ((away * away).sum() + Self.over * Self.over).squareRoot()
            let half = SIMD3(-away.x / far, -away.y / far, Self.over / far + 1)
            let up = max(1 - (n * n).sum(), 0).squareRoot()
            let facing = (n.x * half.x + n.y * half.y + up * half.z) / (half * half).sum().squareRoot()
            return pow(max(facing, 0), Self.tight) * strength
        }
    }

    /// What a pixel does with the gradient, whatever its colors: the place down it that it shows, how it faces the light, and how much of the lightboxes it reflects.
    struct Look {
        var t: Double
        var face: Float = 0
        var box: Float = 0
    }

    /// The gradient's colors, 0 to 255, and those a slope turns to.
    struct Colors {
        private let ramp: [SIMD3<Float>]
        private let lit: [SIMD3<Float>]
        private let shade: [SIMD3<Float>]

        init(_ spec: ColorWallpaper.Spec, slopes: Bool) {
            func table(_ steps: Int, _ color: (Double) -> ColorWallpaper.Oklch) -> [SIMD3<Float>] {
                (0...steps).map { SIMD3<Float>(ColorWallpaper.p3(color(Double($0) / Double(steps)))) * 255 }
            }
            let light = Light(spec)
            ramp = table(ColorWallpaper.steps) { ColorWallpaper.color(spec, at: $0) }
            lit = slopes ? table(steps, light.lit) : []
            shade = slopes ? table(steps, light.shade) : []
        }

        @inline(__always)
        private static func at(_ table: [SIMD3<Float>], _ t: Double) -> SIMD3<Float> {
            let s = t * Double(table.count - 1)
            let i = min(Int(s), table.count - 2)
            return table[i] + (table[i + 1] - table[i]) * Float(s - Double(i))
        }

        @inline(__always)
        func color(_ look: Look) -> SIMD3<Float> {
            var v = Self.at(ramp, look.t)
            if look.face != 0 { v += (Self.at(look.face < 0 ? shade : lit, look.t) - v) * abs(look.face) }
            if look.box > 0 { v += (Self.at(lit, look.t) - v) * look.box }
            return v
        }
    }

    /// `spec`'s texture, curve and lightboxes over a picture `w` by `h`, at `unit` pixels a point.
    struct Painter {
        private let w: Int
        private let tile: Tile?
        private let start: (x: Int, y: Int)
        private let middle: SIMD2<Double>
        private let light: Double
        private let lamp: Lamp?
        private let depth: Double
        private let reflect: Double
        private let glow: Double
        private let sheet: WallpaperCurve.Sheet?
        private let leans: [Double]

        /// Nil when there is only the gradient. `glow` is how far the brightest of a full Highlight goes.
        init?(_ spec: ColorWallpaper.Spec, width w: Int, height h: Int, unit: Double, glow: Double = 0.9) {
            self.glow = glow
            reflect = ColorWallpaper.clamp(spec.reflect ?? 0)
            sheet = WallpaperCurve.Sheet(spec.curve, width: w, height: h)
            guard spec.texture != nil || sheet != nil || reflect > 0 else { return nil }
            self.w = w
            tile = spec.texture.map { WallpaperTexture.tile($0, unit: unit, width: w, height: h, curve: spec.curve) }
            if let tile, let kind = spec.texture?.kind { start = WallpaperTexture.start(kind, tile, width: w, height: h) } else { start = (0, 0) }
            middle = SIMD2(Double(start.x) + Double(w) / 2, Double(start.y) + Double(h) / 2)
            light = Light(spec).place
            lamp = spec.light.map { Lamp(at: $0 * SIMD2(Double(w), Double(h)), height: Double(h), strength: ColorWallpaper.clamp(spec.reflect ?? 0).squareRoot()) }
            depth = ColorWallpaper.clamp(spec.texture?.depth ?? 0)
            leans = (0..<w).map { (Double(w) / 2 - (Double($0) + 0.5)) / (2 * Double(w)) }
        }

        /// Row `y`'s looks, over each pixel's own place down the gradient in `row`.
        func look(_ y: Int, _ row: UnsafeMutablePointer<Look>) {
            var sheet = sheet
            let line = tile.map { (y + start.y) % $0.h * $0.w } ?? 0
            for x in 0..<w {
                var m = SIMD3<Double>()
                if let tile {
                    if sheet != nil {
                        m = SIMD3<Double>(sheet!.read(x, y, middle: middle, scale: 1) { i, j in
                            tile.values[(j % tile.h + tile.h) % tile.h * tile.w + (i % tile.w + tile.w) % tile.w]
                        }) * depth
                    } else {
                        m = SIMD3<Double>(tile.values[line + (x + start.x) % tile.w]) * depth
                    }
                }
                var own = SIMD2(m.x, m.y)
                let bent = sheet?.spot(Double(x) + 0.5, Double(y) + 0.5).lean ?? SIMD2()
                // A slope is foreshortened where the sheet turns away.
                own -= bent * (own * bent).sum() / (1 + max(1 - (bent * bent).sum(), 0).squareRoot())
                let n = own + bent
                let t = row[x].t
                let away = lamp?.away(x, y) ?? SIMD2()
                row[x].face = lamp?.face(SIMD3(n.x, n.y, m.z), away) ?? WallpaperTexture.face(SIMD3(n.x, n.y, m.z), t, leans[x], light: light)
                guard reflect > 0 else { continue }
                row[x].t = ColorWallpaper.clamp(t + reflect * wrap * n.y)
                // Without a slope's slight waviness, which would ripple the edge of a glow the whole sheet reflects.
                let s = ColorWallpaper.clamp(((own * own).sum().squareRoot() - settle.0) / (settle.1 - settle.0))
                let shows = own * (s * s * (3 - 2 * s)) + bent
                let q = min(max((t - light) / rake, -1), 1)
                row[x].box = Float((lamp?.glow(shows, away) ?? boxes(shows, q) * reflect) * glow)
            }
        }
    }

    /// The sheet seen through the texture on it, as through a pane of glass
    /// whose back is flat: a slope shows what is behind its higher side, so a
    /// bump makes the photo larger.
    private struct Glass: WallpaperCurve.Seen {
        var sheet: WallpaperCurve.Sheet?
        let tile: Tile
        /// Half the picture, and the tile's place at the picture's middle.
        let half: SIMD2<Double>
        let middle: SIMD2<Double>
        /// How many pixels a slope all the way over moves the photo.
        let far: Double
        /// How many pixels Mosaic's squares and the lines between are, or 0, and how far each is one color, from 0 to 1.
        let square: Double
        let depth: Double
        /// Reeded bends the photo by its slope and not its lean, so the most at a rib's edges, where the glass is steep.
        let steep: Bool
        /// The least of 1 - lean² that is divided by the root of.
        private static let steepest = 0.04
        /// How far across it a square's middle is.
        private static let squareMiddle = 0.375

        init(sheet: WallpaperCurve.Sheet?, tile: Tile, half: SIMD2<Double>, middle: SIMD2<Double>, far: Double, square: Double, depth: Double, steep: Bool) {
            (self.sheet, self.tile, self.half, self.middle, self.far, self.square, self.depth, self.steep) = (sheet, tile, half, middle, far, square, depth, steep)
        }

        mutating func spot(_ x: Double, _ y: Double) -> WallpaperCurve.Spot {
            var spot = sheet?.spot(x, y) ?? .init(at: SIMD2(x, y) - half)
            if square > 0 {
                // The squares are counted from the picture's middle pixel.
                let at = half - half.rounded(.down) + spot.at
                spot.at += (((at / square).rounded(.down) + Self.squareMiddle) * square - at) * depth
                return spot
            }
            let p = middle + spot.at - 0.5
            let corner = p.rounded(.down)
            let f = SIMD2<Float>(p - corner)
            let l = (Int(corner.x) % tile.w + tile.w) % tile.w
            let t = (Int(corner.y) % tile.h + tile.h) % tile.h
            let r = l + 1 == tile.w ? 0 : l + 1
            let (up, down) = (t * tile.w, (t + 1 == tile.h ? 0 : t + 1) * tile.w)
            let top = tile.values[up + l] * (1 - f.x) + tile.values[up + r] * f.x
            let bottom = tile.values[down + l] * (1 - f.x) + tile.values[down + r] * f.x
            let lean = top * (1 - f.y) + bottom * f.y
            var slope = SIMD2(Double(lean.x), Double(lean.y))
            if steep {
                slope.x /= max(1 - slope.x * slope.x, Self.steepest).squareRoot()
                slope.y /= max(1 - slope.y * slope.y, Self.steepest).squareRoot()
            }
            spot.at -= slope * far
            return spot
        }
    }

    /// `photo`, at the size `WallpaperCurve.needs`, laid on the sheet and seen through the texture, which scatters it by `Kind.blurs` and the wash's `blur`, at `unit` pixels a point. Mosaic lays it in squares of one color each.
    public static func behind(_ photo: [UInt8], _ spec: ColorWallpaper.Spec, width w: Int, height h: Int, unit: Double) -> [UInt8] {
        guard let texture = spec.texture, texture.depth > 0 else { return WallpaperCurve.lay(photo, spec.curve, width: w, height: h) }
        let tile = tile(texture, unit: unit, width: w, height: h, curve: spec.curve)
        let start = start(texture.kind, tile, width: w, height: h)
        let half = SIMD2(Double(w), Double(h)) / 2
        // A larger texture is thicker.
        let depth = ColorWallpaper.clamp(texture.depth)
        let by = depth * scale(texture) * unit
        // Mosaic's squares are 4 points.
        let square = texture.kind == .mosaic ? 4 * scale(texture) * unit : 0
        let needs = WallpaperCurve.needs(spec.curve, width: w, height: h)
        let blur = texture.kind.blurs * (spec.wash?.blur ?? 1) * by * (Double(needs.width) / (Double(w) * (WallpaperCurve.Bend(spec.curve)?.zoom ?? 1)))
        let soft = WallpaperBlur.soften(photo, width: needs.width, height: needs.height, by: blur)
        let glass = Glass(sheet: .init(spec.curve, width: w, height: h), tile: tile, half: half, middle: half + SIMD2(Double(start.x), Double(start.y)), far: by * texture.kind.bends, square: square, depth: depth, steep: texture.kind == .reeded)
        return WallpaperCurve.lay(photo, spec.curve, width: w, height: h, on: glass, soft: soft)
    }

    /// How much a photo's own color goes toward white full in the light, and toward black full in the shade.
    private static let photoLit: Float = 0.3
    private static let photoShade: Float = 0.55
    /// How much of the way to white the brightest of a full Highlight takes it.
    private static let photoGlow = 0.6

    /// Lights a photo already on the sheet as its texture and curve face the gradient's light, in the photo's own colors.
    public static func shine(_ px: [UInt8], _ spec: ColorWallpaper.Spec, width w: Int, height h: Int, unit: Double) -> [UInt8] {
        // A Highlight alone has no slope to show on.
        guard spec.texture != nil || WallpaperCurve.Bend(spec.curve) != nil,
              let painter = Painter(spec, width: w, height: h, unit: unit, glow: photoGlow) else { return px }
        let sags = ColorWallpaper.sags(width: w)
        return WallpaperCurve.filled(w * h * 4, rows: h) { y, out in
            withUnsafeTemporaryAllocation(of: Look.self, capacity: w) { row in
                let looks = row.baseAddress!
                ColorWallpaper.plain(y, sags, height: h, looks)
                painter.look(y, looks)
                for x in 0..<w {
                    let (face, box) = (looks[x].face, looks[x].box)
                    for k in 0..<3 {
                        let v = Float(px[(y * w + x) * 4 + k])
                        let c = face > 0 ? v + (255 - v) * photoLit * face : v * (1 + photoShade * face)
                        out[x * 4 + k] = WallpaperCurve.byte(c + (255 - c) * box)
                    }
                    out[x * 4 + 3] = 255
                }
            }
        }
    }

    /// What a gradient drawn elsewhere is covered with, each 0 to 255 a pixel
    /// and in this order over it: the gradient from `reach` further down and
    /// from `reach` further up, `Light.shade`, `Light.lit`, and `Light.lit`
    /// again for the lightboxes. Between the first two the gradient is taken
    /// as straight, so with a Highlight this is near `render` and not equal to it.
    public struct Masks: Sendable {
        /// Empty without a Highlight, as `above` and `box` are.
        public var below: [UInt8] = []
        public var above: [UInt8] = []
        public var shade: [UInt8]
        public var lit: [UInt8]
        public var box: [UInt8] = []
    }

    /// How far along the gradient a Highlight reaches for `Masks.below` and `above`.
    public static func reach(_ spec: ColorWallpaper.Spec) -> Double { ColorWallpaper.clamp(spec.reflect ?? 0) * wrap }

    /// Nil when there is only the gradient.
    public static func masks(_ spec: ColorWallpaper.Spec, width w: Int, height h: Int, unit: Double) -> Masks? {
        guard w > 0, h > 0, let painter = Painter(spec, width: w, height: h, unit: unit) else { return nil }
        let sags = ColorWallpaper.sags(width: w)
        let reach = reach(spec)
        // How far each pixel faces the light, how far its place moved, and its lightboxes, 255 the most.
        let looks: [SIMD3<Int16>] = WallpaperCurve.filled(w * h, rows: h) { y, out in
            withUnsafeTemporaryAllocation(of: Look.self, capacity: w * 2) { row in
                let (plain, look) = (row.baseAddress!, row.baseAddress! + w)
                ColorWallpaper.plain(y, sags, height: h, plain)
                ColorWallpaper.plain(y, sags, height: h, look)
                painter.look(y, look)
                for x in 0..<w {
                    let moved = reach > 0 ? Float((look[x].t - plain[x].t) / reach) : 0
                    out[x] = SIMD3<Int16>((SIMD3(look[x].face, moved, look[x].box) * 255).rounded(.toNearestOrAwayFromZero))
                }
            }
        }
        var masks = Masks(shade: looks.map { UInt8(max(-$0.x, 0)) }, lit: looks.map { UInt8(max($0.x, 0)) })
        guard reach > 0 else { return masks }
        masks.below = looks.map { UInt8(min(max($0.y, 0), 255)) }
        masks.above = looks.map { UInt8(min(max(-$0.y, 0), 255)) }
        masks.box = looks.map { UInt8(min(max($0.z, 0), 255)) }
        return masks
    }
}
