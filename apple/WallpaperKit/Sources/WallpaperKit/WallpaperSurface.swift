import Foundation

/// Draws a texture's surface at any scale, from shapes: outlines, threads,
/// bowls and bubbles, all measured in points. So a larger one has sharper
/// edges and not larger pixels.
///
/// A port of Android's `WallpaperSurface.kt`; the two draw the same
/// numbers, so a change to one is made to both.
enum WallpaperSurface {
    /// One row of a surface: for each pixel its height in points and how much
    /// it catches the light itself. A pixel takes its light from the way its
    /// slope faces. One that shows light from elsewhere, as glass bends it or
    /// metal throws it back, adds that way as its aim, across and down, each -1 to 1.
    struct Row {
        var height: [Double]
        var sheen: [Double]
        var aim: [SIMD2<Double>]?
    }

    /// The pixels a point that every surface is drawn at, at least; a smaller picture is their mean.
    private static let least = 2.5

    /// `kind`'s surface, `w` by `h`: one tile that wraps, or as much as shows
    /// of one that never repeats, at `scale` pixels a point, the middle of the
    /// screen in its middle.
    static func tile(_ kind: WallpaperTexture.Kind, width w: Int, height h: Int, scale: Double) -> WallpaperTexture.Tile {
        if let sheet = WallpaperScatter.sheet(kind) {
            let k = max(Int((least / scale).rounded(.up)), 1)
            let (left, top) = (-(w / 2) * k, -(h / 2) * k)
            let fine = scale * Double(k)
            // A pixel more all round, for the slopes at its edges.
            let draw = sheet(.init(left: left - 1, top: top - 1, w: w * k + 2, h: h * k + 2, scale: fine))
            return normals(w, h, each: k, (fine, fine), kind.slope, pad: 1) { draw(top + $0) }
        }
        let (across, down) = (kind.across, kind.down)
        let k = max(Int((least * across / Double(w)).rounded(.up)), 1)
        let fh = h * k
        let (sx, sy) = (Double(w * k) / across, Double(fh) / down)
        let draw = surface(kind, width: w * k, scale: sx)
        return normals(w, h, each: k, (sx, sy), kind.slope, pad: 0) { draw((Double(($0 + fh) % fh) + 0.5) / sy) }
    }

    /// The normals of a surface `w` by `h`, each the mean of `k` by `k`, from its rows, which have `pad` pixels more at each side or else wrap.
    private static func normals(_ w: Int, _ h: Int, each k: Int, _ scale: (Double, Double), _ slope: Double, pad: Int, row: @Sendable (Int) -> Row) -> WallpaperTexture.Tile {
        let (sx, sy) = scale
        let n = w * k + 2 * pad
        var values = [SIMD3<Float>](repeating: .zero, count: w * h)
        values.withUnsafeMutableBufferPointer { buffer in
            nonisolated(unsafe) let out = buffer
            // Each band draws the rows above and below its own again.
            let bands = min(h, 32)
            let stop = WallpaperStop.current
            DispatchQueue.concurrentPerform(iterations: bands) { band in
                let from = band * h / bands, to = (band + 1) * h / bands
                var above = row(from * k - 1), here = row(from * k)
                for y in from * k..<to * k {
                    if stop?.isStopped == true { return }
                    let below = row(y + 1)
                    for x in pad..<n - pad {
                        let left = here.height[x == 0 ? n - 1 : x - 1], right = here.height[x == n - 1 ? 0 : x + 1]
                        let nx = (left - right) / 2 * sx / slope, ny = (above.height[x] - below.height[x]) / 2 * sy / slope
                        // Steeper than the scale bends over, not clipped, so an edge keeps its direction.
                        let bend = 1 / (1 + nx * nx + ny * ny).squareRoot()
                        let lean = SIMD2(nx * bend, ny * bend) + (here.aim?[x] ?? .zero)
                        // No pixel leans further than all the way.
                        let most = max((lean.x * lean.x + lean.y * lean.y).squareRoot(), 1)
                        let sheen = min(max(here.sheen[x], -1), 1)
                        out[y / k * w + (x - pad) / k] += SIMD3(Float(lean.x / most), Float(lean.y / most), Float(sheen))
                    }
                    above = here
                    here = below
                }
                let mean = Float(1) / Float(k * k)
                for i in from * w..<to * w { out[i] *= mean }
            }
        }
        return .init(w: w, h: h, values: values)
    }

    /// `kind`'s rows, `w` pixels wide at `scale` pixels a point, by their place down the tile in points.
    private static func surface(_ kind: WallpaperTexture.Kind, width w: Int, scale: Double) -> @Sendable (Double) -> Row {
        switch kind {
        case .damask: damask(w, scale)
        case .linen: linen(w, scale)
        case .herringbone: herringbone(w, scale)
        case .reeded: reeded(w, scale)
        case .seeded, .plaster, .hammered, .mosaic: fatalError("\(kind) has no tile")
        }
    }

    // MARK: Parts

    /// A number from 0 up to 1, the `n`th of `seed`'s, the same on every platform.
    static func roll(_ seed: Int, _ n: Int) -> Double {
        var v = UInt32(truncatingIfNeeded: n) &* 0x9E37_79B9 ^ UInt32(truncatingIfNeeded: seed) &* 0x85EB_CA6B
        v = (v ^ v >> 16) &* 0x7FEB_352D
        v = (v ^ v >> 15) &* 0x846C_A68B
        return Double(v ^ v >> 16) / 4_294_967_296
    }

    static func smooth(_ v: Double, _ from: Double, _ to: Double) -> Double {
        let t = min(max((v - from) / (to - from), 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// The shares of the four knots around a place `f` of the way from the second to the third.
    private static func shares(_ f: Double) -> (Double, Double, Double, Double) {
        let g = 1 - f
        return (g * g * g / 6, (4 - 6 * f * f + 3 * f * f * f) / 6, (4 - 6 * g * g + 3 * g * g * g) / 6, f * f * f / 6)
    }

    /// `knots`, wrapping, `u` of the way along, 0 to 1.
    private static func along(_ knots: [Double], _ u: Double) -> Double {
        let n = knots.count, at = u * Double(n), i = Int(at.rounded(.down)), s = shares(at - Double(i))
        let near = knots[(i + n - 1) % n] * s.0 + knots[(i + n) % n] * s.1
        return near + knots[(i + 1) % n] * s.2 + knots[(i + 2) % n] * s.3
    }

    /// Calls `body` with each pixel of a row `w` wide whose middle is within `reach` of `x` points across, the tile wrapping, and how far right of `x` it is.
    @inline(__always)
    private static func near(_ x: Double, _ reach: Double, _ w: Int, _ scale: Double, _ body: (Int, Double) -> Void) {
        let from = Int(((x - reach) * scale - 0.5).rounded(.up)), to = Int(((x + reach) * scale - 0.5).rounded(.down))
        guard from <= to else { return }
        for i in from...to { body(((i % w) + w) % w, (Double(i) + 0.5) / scale - x) }
    }

    /// `y` from `center` the short way round a tile `down` high.
    private static func apart(_ y: Double, _ center: Double, _ down: Double) -> Double {
        let d = y - center
        return d - (d / down).rounded() * down
    }

    // MARK: The surfaces

    /// The figure's outlines, as straight pieces four numbers each, in points. Half of them are in the file: the rest are half a tile across and down.
    private static let figure: [Double] = {
        guard let file = Bundle.module.url(forResource: "damask", withExtension: nil, subdirectory: "Textures"),
              let text = try? String(contentsOf: file, encoding: .utf8) else { fatalError("no damask") }
        let unit = WallpaperTexture.Kind.damask.across / 200
        var out: [Double] = []
        for line in text.split(separator: "\n") {
            let words = line.split(separator: " ")
            var i = 0
            var (x, y, startX, startY) = (0.0, 0.0, 0.0, 0.0)
            func number(_ at: Int) -> Double { Double(words[at])! * unit }
            func go(_ toX: Double, _ toY: Double) {
                out += [x, y, toX, toY]
                (x, y) = (toX, toY)
            }
            while i < words.count {
                switch words[i] {
                case "M":
                    (x, y) = (number(i + 1), number(i + 2))
                    (startX, startY) = (x, y)
                    i += 3
                case "L":
                    go(number(i + 1), number(i + 2))
                    i += 3
                case "C":
                    let (ax, ay, x1, y1, x2, y2, bx, by) = (x, y, number(i + 1), number(i + 2), number(i + 3), number(i + 4), number(i + 5), number(i + 6))
                    // As many pieces as keep each within a hundredth of a point of the curve.
                    let bend = max(abs(ax - 2 * x1 + x2) + abs(ay - 2 * y1 + y2), abs(x1 - 2 * x2 + bx) + abs(y1 - 2 * y2 + by))
                    let pieces = max(Int((bend * 75).squareRoot().rounded(.up)), 1)
                    for p in 1...pieces {
                        let t = Double(p) / Double(pieces), u = 1 - t
                        let (a, b, c, d) = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
                        go(a * ax + b * x1 + c * x2 + d * bx, a * ay + b * y1 + c * y2 + d * by)
                    }
                    i += 7
                default:
                    if x != startX || y != startY { go(startX, startY) }
                    i += 1
                }
            }
        }
        return out
    }()

    /// Raised like flock: a round shoulder to a level top, its pile darker than the satin ground.
    private static func damask(_ w: Int, _ scale: Double) -> @Sendable (Double) -> Row {
        let (across, down) = (WallpaperTexture.Kind.damask.across, WallpaperTexture.Kind.damask.down)
        let figure = figure
        let reach = 4.5
        // The pieces that come near each of 64 bands of the tile, so a row looks at few.
        let bands = 64
        var near = [[(Double, Double, Double, Double)]](repeating: [], count: bands)
        for i in stride(from: 0, to: figure.count, by: 4) {
            for half in [0.0, 0.5] {
                let (dx, dy) = (half * across, half * down)
                let piece = (figure[i] + dx, figure[i + 1] + dy, figure[i + 2] + dx, figure[i + 3] + dy)
                let from = Int(((min(piece.1, piece.3) - reach) / down * Double(bands)).rounded(.down))
                let to = Int(((max(piece.1, piece.3) + reach) / down * Double(bands)).rounded(.down))
                for band in from...to {
                    // Moved to the copy of the tile the band is in.
                    let turn = Double(Int((Double(band) / Double(bands)).rounded(.down))) * down
                    near[(band % bands + bands) % bands].append((piece.0, piece.1 - turn, piece.2, piece.3 - turn))
                }
            }
        }
        let pieces = near
        return { y in
            var far = [Double](repeating: reach * reach, count: w)
            var turns = [Int](repeating: 0, count: w + 1)
            var crossed = 0
            for (ax, ay, bx, by) in pieces[min(Int(y / down * Double(bands)), bands - 1)] {
                if (ay <= y) != (by <= y) {
                    // The outline crosses the row here: every pixel to the right is on its other side.
                    let x = ax + (bx - ax) * (y - ay) / (by - ay)
                    let first = Int((x * scale - 0.5).rounded(.up))
                    let turn = Int((Double(first) / Double(w)).rounded(.down))
                    turns[first - turn * w] ^= 1
                    crossed += turn
                }
                let gap = max(max(min(ay, by) - y, y - max(ay, by)), 0)
                guard gap < reach else { continue }
                let (dx, dy) = (bx - ax, by - ay)
                let long = dx * dx + dy * dy
                let side = (reach * reach - gap * gap).squareRoot()
                let middle = (ax + bx) / 2
                WallpaperSurface.near(middle, abs(dx) / 2 + side, w, scale) { i, right in
                    let px = middle + right - ax, py = y - ay
                    let t = long > 0 ? min(max((px * dx + py * dy) / long, 0), 1) : 0
                    let (ex, ey) = (px - t * dx, py - t * dy)
                    let d = ex * ex + ey * ey
                    if d < far[i] { far[i] = d }
                }
            }
            var row = Row(height: far, sheen: far)
            // An outline that crosses in another copy of the tile turns this whole row over.
            var inside = crossed & 1
            for i in 0..<w {
                inside ^= turns[i]
                let d = inside == 1 ? far[i].squareRoot() : -far[i].squareRoot()
                row.height[i] = 1.6 * (1 - exp(-max(d, 0) / 0.95)) + 0.32 * smooth(d, -0.45, 0.45)
                row.sheen[i] = 0.16 - 0.76 * min(max(d * scale + 0.5, 0), 1)
            }
            return row
        }
    }

    /// Linen's threads, 250 down and then 250 across: how light each is, about -1 to 1, at 25 places along it.
    private static let threads: [[Double]] = {
        guard let file = Bundle.module.url(forResource: "linen", withExtension: nil, subdirectory: "Textures"),
              let text = try? String(contentsOf: file, encoding: .utf8) else { fatalError("no linen") }
        return text.split(separator: "\n").map { line in
            let digits = Array(line)
            return stride(from: 0, to: digits.count, by: 2).map { (Double(Int(String(digits[$0...$0 + 1]), radix: 16)!) - 128) / 127 }
        }
    }()

    /// Fine linen, each thread lighter and darker along its length, the two ways laid over each other.
    private static func linen(_ w: Int, _ scale: Double) -> @Sendable (Double) -> Row {
        let across = WallpaperTexture.Kind.linen.across
        let threads = threads
        let n = threads.count / 2
        let pitch = across / Double(n), pixel = 1 / (scale * pitch)
        /// The two threads a pixel at `at` threads lies on, and its share on the second.
        @Sendable func lies(_ at: Double) -> (Int, Int, Double) {
            let edge = (at + 0.5).rounded(.down)
            return ((Int(edge) - 1 + n) % n, Int(edge) % n, min(max((at - edge) / pixel + 0.5, 0), 1))
        }
        /// How high a thread stands there: round, once there are pixels enough to show it.
        let round = 0.16 * smooth(scale, 4, 8)
        @Sendable func high(_ at: Double) -> Double {
            let d = at - at.rounded(.down) - 0.5
            return round * (1 - 4 * d * d)
        }
        return { y in
            var row = Row(height: .init(repeating: 0, count: w), sheen: .init(repeating: 0, count: w))
            let warp = (0..<n).map { along(threads[$0], y / across) }
            let (above, below, part) = lies(y / pitch)
            let up = high(y / pitch)
            for x in 0..<w {
                let at = (Double(x) + 0.5) / scale
                let (left, right, share) = lies(at / pitch)
                let down = warp[left] + (warp[right] - warp[left]) * share
                let first = along(threads[n + above], at / across), second = along(threads[n + below], at / across)
                let light = down + first + (second - first) * part
                row.height[x] = 0.25 * light + high(at / pitch) + up
                row.sheen[x] = 1.4 * light
            }
            return row
        }
    }

    /// Twill that turns every column: diagonal cords, mirrored, the columns half a cord apart so the chevrons' points break.
    private static func herringbone(_ w: Int, _ scale: Double) -> @Sendable (Double) -> Row {
        let column = 20.0, pitch = 5.0
        return { y in
            var row = Row(height: .init(repeating: 0, count: w), sheen: .init(repeating: 0, count: w))
            for x in 0..<w {
                let u = ((Double(x) + 0.5) / scale).truncatingRemainder(dividingBy: 2 * column)
                let first = u < column
                let way = first ? u : 2 * column - u
                let c = cos(.pi * (way + y + (first ? 0 : pitch / 2)) / pitch)
                let cord = (c * c + 0.01).squareRoot()
                // Each cord is of strands, wound across it.
                let strand = cos(2 * .pi * (way - y) / 2.5)
                // Each column dips to the seam between them.
                let seam = min(way, column - way)
                row.height[x] = 1.3 * cord.squareRoot() + 0.07 * strand - 0.7 * (1 - smooth(seam, 0, 0.8))
                row.sheen[x] = first ? 0.13 : -0.13
            }
            return row
        }
    }

    /// Reeded glass: round ribs side by side with a narrow groove between.
    private static func reeded(_ w: Int, _ scale: Double) -> @Sendable (Double) -> Row {
        let pitch = 18.0
        return { _ in
            var row = Row(height: .init(repeating: 0, count: w), sheen: .init(repeating: 0, count: w))
            for x in 0..<w {
                let u = ((Double(x) + 0.5) / scale).truncatingRemainder(dividingBy: pitch) / pitch * 2 - 1
                row.height[x] = 5.6 * (1 - 0.92 * u * u).squareRoot()
            }
            return row
        }
    }

    /// The mosaic's shades, 64 by 64, a pair of hex digits each: 80 is the middle.
    static let shades: [Double] = {
        guard let file = Bundle.module.url(forResource: "mosaic", withExtension: nil, subdirectory: "Textures"),
              let text = try? String(contentsOf: file, encoding: .utf8) else { fatalError("no mosaic") }
        return text.split(separator: "\n").flatMap { line -> [Double] in
            let digits = Array(line)
            return stride(from: 0, to: digits.count, by: 2).map { (Double(Int(String(digits[$0...$0 + 1]), radix: 16)!) - 128) / 127 }
        }
    }()
}
