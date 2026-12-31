import Foundation

/// The sheet the wallpaper is on, bent into part of a cylinder or a ball and
/// seen from straight in front. Its texture or photo bends with it, and the
/// gradient, which is the light on it, stays on the screen.
///
/// A port of the web's `curve.ts`, which explains the geometry;
/// `web/test/curve.json` holds the two to the same pictures.
public enum WallpaperCurve {
    /// Bent from top to bottom, from side to side, every way as a ball, or both ways at once as a pillow, whose lines stay straight.
    public enum Axis: String, CaseIterable, Sendable {
        case vertical, horizontal, spherical, pillow

        public var label: String { rawValue.capitalized }
    }

    /// `amount` is -1, hollow, to 1, bulging.
    public struct Curve: Equatable, Sendable {
        public var axis: Axis
        public var amount: Double

        public init(_ axis: Axis, amount: Double = 0.5) {
            self.axis = axis
            self.amount = amount
        }
    }

    public static let range = -1.0...1.0

    /// How far away the sheet is seen from, in halves of the screen along the bend: a hollow, and how the lines of a bulge bow.
    private static let near = 1.0
    private static let far = 3.0
    /// The most pixels a photo is scaled up to for a bend.
    private static let photoArea = 16e6

    /// How far along the sheet a line of the screen meets it, how much wider the sheet's own lines are there, and its lean.
    typealias Meeting = (along: Double, wide: Double, lean: Double)

    /// A curve's cylinder or ball, in halves of the screen along the bend.
    struct Bend {
        let axis: Axis
        /// 1 for a bulge, -1 for a hollow.
        let way: Double
        let radius: Double
        /// One over how far away it is seen from.
        let eye: Double
        /// The same for how the lines along the bend bow.
        let bow: Double
        /// The cosine of the sheet's turn where it is at the screen.
        let level: Double
        /// The most of the sheet that shows, in halves of the screen: a photo is scaled by it to reach the edges.
        private(set) var zoom = 1.0

        init?(_ curve: Curve?) {
            guard let curve, abs(curve.amount) >= 0.005 else { return nil }
            axis = curve.axis
            way = curve.amount < 0 ? -1 : 1
            let turn = min(abs(curve.amount), 1) * .pi / 2
            eye = way > 0 ? 0 : 1 / near
            bow = 1 / (way > 0 ? far : near)
            level = way > 0 ? 1 : cos(turn)
            // The radius that puts that turn at the screen's edge.
            radius = 1 / (sin(turn) - way * (level - cos(turn)) * eye)
            // A cylinder's own lines show the most where they are furthest off.
            let wide = axis == .spherical || axis == .pillow ? 1 : max(meets(0).wide, meets(1).wide)
            zoom = max(radius * turn, wide)
        }

        /// Where a line of the screen `p` along the bend, -1 to 1, meets the sheet.
        func meets(_ p: Double) -> Meeting {
            let a = way * p * eye
            let turn = asin(min(max((p / radius + a * level) / (1 + a * a).squareRoot(), -1), 1)) - atan(a)
            return (radius * turn, 1 + way * radius * (level - cos(turn)) * bow, way * sin(turn))
        }
    }

    /// The pixels of the sheet that show, across and down, in a picture `w` by `h`.
    static func shows(_ curve: Curve?, width w: Int, height h: Int) -> SIMD2<Double> {
        let size = SIMD2(Double(w), Double(h))
        guard let bend = Bend(curve) else { return size }
        let (middle, end) = (bend.meets(0), bend.meets(1))
        let wide = max(middle.wide, end.wide)
        switch bend.axis {
        case .spherical, .pillow: return size * bend.zoom
        case .vertical: return size * SIMD2(wide, end.along)
        case .horizontal: return size * SIMD2(end.along, wide)
        }
    }

    /// A place on the sheet in pixels from its middle, and its lean across and down.
    struct Spot {
        var at = SIMD2<Double>()
        var lean = SIMD2<Double>()
    }

    /// What finds the `Spot` at a place on a picture: a `Sheet`, or the glass over one.
    protocol Seen: Sendable {
        /// The spot at `x`, `y`, in pixels from the picture's corner.
        mutating func spot(_ x: Double, _ y: Double) -> Spot
    }

    /// A pixel's most reads each way, where the pattern closes up.
    fileprivate static let taps = 64.0

    /// The sheet itself. It remembers the last line, which every pixel of a row or column shares, so each row has a copy.
    struct Sheet: Seen {
        private static let pieces = 2048
        let bend: Bend
        private let w: Double
        private let h: Double
        /// A ball's growth and lean by how far in from the edge a place is, as a circle's height: even there the bend is smooth in it.
        private var ball: [SIMD2<Double>] = []
        private var last = Double.nan
        private var met: Meeting = (0, 1, 0)

        init?(_ curve: Curve?, width: Int, height: Int) {
            guard let bend = Bend(curve) else { return nil }
            self.bend = bend
            (w, h) = (Double(width), Double(height))
            guard bend.axis == .spherical else { return }
            ball = (0...Self.pieces).map { i in
                let r = max((1 - pow(Double(i) / Double(Self.pieces), 2)).squareRoot(), 1e-4)
                let m = bend.meets(r)
                return SIMD2(m.along, m.lean) / r
            } + [SIMD2()]
        }

        private mutating func line(_ p: Double) -> Meeting {
            if p != last { (met, last) = (bend.meets(p), p) }
            return met
        }

        mutating func spot(_ x: Double, _ y: Double) -> Spot {
            switch bend.axis {
            case .vertical:
                let m = line(y / (h / 2) - 1)
                return Spot(at: SIMD2((x - w / 2) * m.wide, m.along * h / 2), lean: SIMD2(0, m.lean))
            case .horizontal:
                let m = line(x / (w / 2) - 1)
                return Spot(at: SIMD2(m.along * w / 2, (y - h / 2) * m.wide), lean: SIMD2(m.lean, 0))
            case .pillow:
                let down = line(2 * y / h - 1)
                let across = bend.meets(2 * x / w - 1)
                let (lx, ly) = (across.lean, down.lean)
                // The two slopes together, as one lean.
                let both = max(1 - lx * ly * lx * ly, 1e-9).squareRoot()
                return Spot(at: SIMD2(across.along * w / 2, down.along * h / 2),
                            lean: SIMD2(lx * max(1 - ly * ly, 0).squareRoot(), ly * max(1 - lx * lx, 0).squareRoot()) / both)
            case .spherical:
                let u = min(max(2 * x / w - 1, -1), 1)
                let v = min(max(2 * y / h - 1, -1), 1)
                // The screen's square is drawn out to a circle, whose rim is all four edges.
                let c = ((1 - u * u) * (1 - v * v)).squareRoot() * Double(Self.pieces)
                let i = Int(c)
                let g = ball[i] + (ball[i + 1] - ball[i]) * (c - Double(i))
                return Spot(at: SIMD2(u * g.x * w / 2, v * g.x * h / 2),
                            lean: SIMD2(g.y * u * (1 - v * v / 2).squareRoot(), g.y * v * (1 - u * u / 2).squareRoot()))
            }
        }
    }

    /// The pixels a photo is needed at, to show `curve` in a picture `w` by `h`.
    public static func needs(_ curve: Curve?, width w: Int, height h: Int) -> (width: Int, height: Int) {
        let most = max((photoArea / Double(w * h)).squareRoot(), 1)
        let zoom = min(Bend(curve)?.zoom ?? 1, most)
        return (Int((Double(w) * zoom).rounded(.up)), Int((Double(h) * zoom).rounded(.up)))
    }

    /// A photo at the size it `needs`, laid on the sheet.
    public static func lay(_ photo: [UInt8], _ curve: Curve?, width w: Int, height h: Int) -> [UInt8] {
        guard let sheet = Sheet(curve, width: w, height: h) else { return photo }
        return lay(photo, curve, width: w, height: h, on: sheet)
    }

    /// The photo as `seen` finds it. Past its edges it turns back. `soft` is the photo once blurred, to read in its place.
    static func lay(_ photo: [UInt8], _ curve: Curve?, width w: Int, height h: Int, on seen: some Seen, soft: WallpaperBlur.Soft? = nil) -> [UInt8] {
        let (pw, ph) = needs(curve, width: w, height: h)
        precondition(photo.count == pw * ph * 4)
        let shrunk = Double(soft?.shrunk ?? 1)
        let middle = SIMD2(Double(pw), Double(ph)) / 2 / shrunk
        let scale = Double(pw) / (Double(w) * (Bend(curve)?.zoom ?? 1)) / shrunk
        let (from, fw, fh) = (soft?.px ?? photo, soft?.w ?? pw, soft?.h ?? ph)
        return from.withUnsafeBufferPointer { photo in
            nonisolated(unsafe) let photo = photo
            return filled(w * h * 4, rows: h) { y, out in
                var seen = seen
                for x in 0..<w {
                    let v = seen.read(x, y, middle: middle, scale: scale) { i, j in
                        let p = (inside(j, fh) * fw + inside(i, fw)) * 4
                        return SIMD3(Float(photo[p]), Float(photo[p + 1]), Float(photo[p + 2]))
                    }
                    for k in 0..<3 { out[x * 4 + k] = byte(v[k]) }
                    out[x * 4 + 3] = 255
                }
            }
        }
    }

    /// `i`, or, past an edge of a photo `size` across, the pixel it turns back to.
    @inline(__always)
    private static func inside(_ i: Int, _ size: Int) -> Int {
        if i >= 0 && i < size { return i }
        let turn = (i % (2 * size) + 2 * size) % (2 * size)
        return turn < size ? turn : 2 * size - 1 - turn
    }

    @inline(__always)
    static func byte(_ v: Float) -> UInt8 { UInt8(min(max(v.rounded(.toNearestOrEven), 0), 255)) }

    /// `count` numbers written a row at a time, on every core. The rows left when it is stopped are zeros.
    static func filled<T: Sendable>(_ count: Int, rows: Int, _ row: @Sendable (Int, UnsafeMutablePointer<T>) -> Void) -> [T] {
        [T](unsafeUninitializedCapacity: count) { out, made in
            nonisolated(unsafe) let base = out.baseAddress!
            let across = count / rows
            let stop = WallpaperStop.current
            DispatchQueue.concurrentPerform(iterations: rows) { y in
                if stop?.isStopped == true {
                    UnsafeMutableRawPointer(base + y * across).initializeMemory(as: UInt8.self, repeating: 0, count: across * MemoryLayout<T>.stride)
                } else {
                    row(y, base + y * across)
                }
            }
            made = count
        }
    }
}

extension WallpaperCurve.Seen {
    /// Reads a picture at the screen's pixel `x`, `y`: the mean over the
    /// part of the sheet that pixel holds. `middle` is the picture's place
    /// at the sheet's middle, and `scale` its pixels to the sheet's.
    /// `pixel` is given a column and row that may be past its edges.
    @inline(__always)
    mutating func read(_ x: Int, _ y: Int, middle: SIMD2<Double>, scale: Double, pixel: (Int, Int) -> SIMD3<Float>) -> SIMD3<Float> {
        let (x, y) = (Double(x), Double(y))
        func reads(_ a: WallpaperCurve.Spot, _ b: WallpaperCurve.Spot) -> Int {
            let d = b.at - a.at
            return Int(min(max(((d * d).sum().squareRoot() * scale - 0.01).rounded(.up), 1), WallpaperCurve.taps))
        }
        let across = reads(spot(x, y + 0.5), spot(x + 1, y + 0.5))
        let down = reads(spot(x + 0.5, y), spot(x + 0.5, y + 1))
        var sum = SIMD3<Float>()
        for j in 0..<down {
            for i in 0..<across {
                let on = spot(x + (Double(i) + 0.5) / Double(across), y + (Double(j) + 0.5) / Double(down))
                let p = middle + on.at * scale - 0.5
                let corner = p.rounded(.down)
                let f = SIMD2<Float>(p - corner)
                let (l, t) = (Int(corner.x), Int(corner.y))
                let top = pixel(l, t) * (1 - f.x) + pixel(l + 1, t) * f.x
                let bottom = pixel(l, t + 1) * (1 - f.x) + pixel(l + 1, t + 1) * f.x
                sum += top * (1 - f.y) + bottom * f.y
            }
        }
        return sum / Float(across * down)
    }
}
