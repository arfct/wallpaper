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

    /// `kind`'s tile, `w` pixels wide.
    static func tile(_ kind: WallpaperTexture.Kind, width w: Int) -> WallpaperTexture.Tile {
        let (across, down) = (kind.across, kind.down)
        let h = max(Int((Double(w) * down / across).rounded()), 1)
        let k = max(Int((least * across / Double(w)).rounded(.up)), 1)
        let (fw, fh) = (w * k, h * k)
        let (sx, sy) = (Double(fw) / across, Double(fh) / down)
        let draw = surface(kind, width: fw, scale: sx)
        let slope = kind.slope
        var values = [SIMD3<Float>](repeating: .zero, count: w * h)
        values.withUnsafeMutableBufferPointer { buffer in
            nonisolated(unsafe) let out = buffer
            // Each band draws the rows above and below its own again.
            let bands = min(h, 32)
            let stop = WallpaperStop.current
            DispatchQueue.concurrentPerform(iterations: bands) { band in
                let from = band * h / bands, to = (band + 1) * h / bands
                func row(_ y: Int) -> Row { draw((Double((y + fh) % fh) + 0.5) / sy) }
                var above = row(from * k - 1), here = row(from * k)
                for y in from * k..<to * k {
                    if stop?.isStopped == true { return }
                    let below = row(y + 1)
                    for x in 0..<fw {
                        let left = here.height[x == 0 ? fw - 1 : x - 1], right = here.height[x == fw - 1 ? 0 : x + 1]
                        let nx = (left - right) / 2 * sx / slope, ny = (above.height[x] - below.height[x]) / 2 * sy / slope
                        // Steeper than the scale bends over, not clipped, so an edge keeps its direction.
                        let bend = 1 / (1 + nx * nx + ny * ny).squareRoot()
                        let lean = SIMD2(nx * bend, ny * bend) + (here.aim?[x] ?? .zero)
                        // No pixel leans further than all the way.
                        let most = max((lean.x * lean.x + lean.y * lean.y).squareRoot(), 1)
                        let sheen = min(max(here.sheen[x], -1), 1)
                        out[y / k * w + x / k] += SIMD3(Float(lean.x / most), Float(lean.y / most), Float(sheen))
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
        case .seeded: seeded(w, scale)
        case .plaster: plaster(w, scale)
        case .hammered: hammered(w, scale)
        case .mosaic: mosaic(w, scale)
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

    /// Smooth noise over the tile, about -2 to 2, from `n` by `m` knots, wrapping at its edges.
    private struct Noise {
        let n: Int, m: Int
        let knots: [Double]

        init(_ seed: Int, _ n: Int, _ m: Int) {
            self.n = n
            self.m = m
            knots = (0..<n * m).map { (WallpaperSurface.roll(seed, $0) * 2 - 1) * 3.6 }
        }

        /// The row `v` of the way down, 0 to 1, as `n` knots to go across.
        func row(_ v: Double) -> [Double] {
            let at = v * Double(m), i = Int(at.rounded(.down)), s = shares(at - Double(i))
            func line(_ j: Int) -> Int { (j + m) % m * n }
            let (a, b, c, d) = (line(i - 1), line(i), line(i + 1), line(i + 2))
            return (0..<n).map { x in
                let near = knots[a + x] * s.0 + knots[b + x] * s.1
                return near + knots[c + x] * s.2 + knots[d + x] * s.3
            }
        }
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

    /// Seeded glass: air bubbles drawn out along the sheet like seeds, the small ones still round.
    private static func seeded(_ w: Int, _ scale: Double) -> @Sendable (Double) -> Row {
        let (across, down) = (WallpaperTexture.Kind.seeded.across, WallpaperTexture.Kind.seeded.down)
        struct Bubble { let x, y, wide, tall: Double }
        var bubbles: [Bubble] = []
        var n = 0
        let kinds: [(Int, Double, Double, Double, Double)] = [(10, 7, 12.5, 2.3, 4.2), (44, 3.2, 6.5, 1.7, 4.4), (120, 1.4, 3, 1.3, 2.9), (330, 0.45, 1.1, 1, 1.5)]
        // The longest first, so the small ones fill in between: how many, half their length, and how many times as long as wide.
        for (count, least, most, round, thin) in kinds {
            var left = count
            while left > 0 {
                let (x, y, tall) = (roll(41, n) * across, roll(42, n) * down, least + (most - least) * roll(43, n) * roll(44, n))
                let bubble = Bubble(x: x, y: y, wide: tall / (round + (thin - round) * roll(45, n)), tall: tall)
                n += 1
                let clear = bubbles.allSatisfy { other in
                    let dx = apart(x, other.x, across) / (bubble.wide + other.wide + 1.2)
                    let dy = apart(y, other.y, down) / (bubble.tall + other.tall + 1.2)
                    return dx * dx + dy * dy > 1
                }
                if clear {
                    bubbles.append(bubble)
                    left -= 1
                }
            }
        }
        let all = bubbles
        let wave = Noise(46, 7, 7)
        return { y in
            let knots = wave.row(y / down)
            var row = Row(height: (0..<w).map { 0.9 * along(knots, (Double($0) + 0.5) / scale / across) }, sheen: .init(repeating: 0, count: w))
            var aim = [SIMD2<Double>](repeating: .zero, count: w)
            for bubble in all {
                let v = apart(y, bubble.y, down) / bubble.tall
                guard abs(v) < 1 + 1 / (bubble.tall * scale) else { continue }
                near(bubble.x, bubble.wide + 1 / scale, w, scale) { i, right in
                    let u = right / bubble.wide
                    let r = (u * u + v * v).squareRoot()
                    let (a, b) = (u / bubble.wide, v / bubble.tall)
                    let fall = (a * a + b * b).squareRoot()
                    guard fall > 0 else { return }
                    // The rim turns light back like a mirror, wider on a large bubble. It gathers light from all round, so it is never quite dark.
                    let deep = (1 - r) * r / fall
                    let rim = 1 - smooth(deep, 0.25, 0.85 + 0.06 * bubble.wide)
                    let cover = min(max(deep * scale + 0.5, 0), 1)
                    let edge = cover * rim * 0.6 / fall
                    // The air inside bends light outward like a lens, so each side of a bubble shows what is past that
                    // side, more of it further from the middle. A long one bends as a round one would, so it turns
                    // from end to end too. Past that is a dim band, whose light stays in the glass.
                    let inside = cover * (1 - rim)
                    aim[i] += SIMD2(0.75 * inside * u + edge * a, 0.75 * inside * v + edge * b)
                    row.sheen[i] += cover * rim * 0.6 + inside * (0.04 - 0.16 * smooth(r, 0.2, 0.9))
                }
            }
            row.aim = aim
            return row
        }
    }

    /// Trowelled plaster: broad overlapping strokes, each a plane with a lip, over fine grit.
    private static func plaster(_ w: Int, _ scale: Double) -> @Sendable (Double) -> Row {
        let across = WallpaperTexture.Kind.plaster.across
        struct Stroke { let x, y, cosine, sine, long, wide, bend, base, reachX, reachY: Double }
        let strokes = (0..<170).map { i -> Stroke in
            func roll(_ k: Int) -> Double { WallpaperSurface.roll(51, i * 7 + k) }
            let turn = roll(2) * .pi, long = 31 + 47 * roll(3), wide = 11.5 + 16.5 * roll(4), bend = (roll(5) - 0.5) * 0.0062
            let (c, s) = (cos(turn), sin(turn)), slack = 8 + abs(bend) * long * long
            return Stroke(x: roll(0) * across, y: roll(1) * across, cosine: c, sine: s, long: long, wide: wide, bend: bend, base: (roll(6) - 0.5) * 0.94,
                          reachX: min(abs(c) * long + abs(s) * wide + slack, across / 2), reachY: min(abs(s) * long + abs(c) * wide + slack, across / 2))
        }
        let ground = Noise(52, 8, 8), warpX = Noise(53, 15, 15), warpY = Noise(54, 15, 15), sheen = Noise(55, 8, 8), grit = Noise(56, 110, 110), dust = Noise(57, 300, 300)
        return { y in
            let v = y / across
            let (groundRow, warpXRow, warpYRow, sheenRow, gritRow, dustRow) = (ground.row(v), warpX.row(v), warpY.row(v), sheen.row(v), grit.row(v), dust.row(v))
            let places = (0..<w).map { (Double($0) + 0.5) / scale / across }
            var row = Row(height: places.map { 0.42 * along(groundRow, $0) }, sheen: places.map { 0.07 * along(sheenRow, $0) })
            let (warpAcross, warpDown) = (places.map { 3.6 * along(warpXRow, $0) }, places.map { 3.6 * along(warpYRow, $0) })
            for stroke in strokes {
                let down = apart(y, stroke.y, across)
                guard abs(down) < stroke.reachY else { continue }
                near(stroke.x, stroke.reachX, w, scale) { i, right in
                    let dx = right + warpAcross[i], dy = down + right * right * stroke.bend + warpDown[i]
                    let v = (dy * stroke.cosine - dx * stroke.sine) / stroke.wide
                    guard abs(v) < 1 else { return }
                    let u = (dx * stroke.cosine + dy * stroke.sine) / stroke.long
                    guard abs(u) < 1 else { return }
                    let away = u * u * abs(u).squareRoot() + v * v * abs(v).squareRoot()
                    guard away < 1 else { return }
                    let inside = smooth(1 - away.squareRoot(), 0, 0.45)
                    let blade = stroke.base + 0.78 * v + 0.31 * u + 0.26 * smooth(v, 0.4, 1)
                    row.height[i] += (blade - row.height[i]) * inside * 0.72
                }
            }
            for i in 0..<w { row.height[i] += 0.055 * along(gritRow, places[i]) + 0.03 * along(dustRow, places[i]) }
            return row
        }
    }

    /// Beaten metal: round blows, each a shallow bowl over the edges of those before it.
    private static func hammered(_ w: Int, _ scale: Double) -> @Sendable (Double) -> Row {
        let across = WallpaperTexture.Kind.hammered.across
        struct Blow { let x, y, r: Double }
        let count = 360
        var blows: [Blow] = []
        var n = 0
        while blows.count < count {
            let (x, y) = (roll(61, n) * across, roll(62, n) * across)
            // The widest first, so the small ones on top are whole.
            let r = 22 - 9 * Double(blows.count) / Double(count) + 4 * (roll(63, n) - 0.5)
            n += 1
            let clear = blows.allSatisfy { other in
                let (dx, dy) = (apart(x, other.x, across), apart(y, other.y, across))
                return dx * dx + dy * dy > 10.5 * 10.5
            }
            if clear { blows.append(Blow(x: x, y: y, r: r)) }
        }
        let all = blows
        return { y in
            // Only slopes are drawn, as aims: heights would leave a cliff where one blow cuts another.
            var aim = [SIMD2<Double>](repeating: .zero, count: w)
            for blow in all {
                let down = apart(y, blow.y, across)
                guard abs(down) < blow.r else { continue }
                near(blow.x, blow.r, w, scale) { i, right in
                    let cover = smooth(blow.r - (right * right + down * down).squareRoot(), 0, 3)
                    aim[i] += (SIMD2(right, down) * -0.7 / blow.r - aim[i]) * cover
                }
            }
            let flat = [Double](repeating: 0, count: w)
            return Row(height: flat, sheen: flat, aim: aim)
        }
    }

    /// The mosaic's shades, 64 by 64, a pair of hex digits each: 80 is the middle.
    private static let shades: [Double] = {
        guard let file = Bundle.module.url(forResource: "mosaic", withExtension: nil, subdirectory: "Textures"),
              let text = try? String(contentsOf: file, encoding: .utf8) else { fatalError("no mosaic") }
        return text.split(separator: "\n").flatMap { line -> [Double] in
            let digits = Array(line)
            return stride(from: 0, to: digits.count, by: 2).map { (Double(Int(String(digits[$0...$0 + 1]), radix: 16)!) - 128) / 127 }
        }
    }()

    /// Squares of 3 points, each its own shade, with a dark line of 1 between.
    private static func mosaic(_ w: Int, _ scale: Double) -> @Sendable (Double) -> Row {
        let shades = shades
        return { y in
            var row = Row(height: .init(repeating: 0, count: w), sheen: .init(repeating: 0, count: w))
            let j = Int(y / 4), v = y - Double(j) * 4
            let edgeY = min(v, 3 - v)
            for x in 0..<w {
                let at = (Double(x) + 0.5) / scale
                let i = Int(at / 4), u = at - Double(i) * 4
                let edge = min(min(u, 3 - u), edgeY)
                row.height[x] = 0.45 * smooth(edge, -0.3, 0.3)
                row.sheen[x] = -1 + (shades[(j % 64) * 64 + i % 64] + 1) * min(max(edge * scale + 0.5, 0), 1)
            }
            return row
        }
    }
}
