import Foundation

/// The surfaces with no pattern to them, drawn without a tile: seeded glass,
/// plaster, beaten metal, mosaic and linen. Each shape comes from a seed and its place
/// on a sheet with no edges, whose 0, 0 is the middle of the screen, so any
/// part of the sheet can be drawn by itself and none of it repeats.
///
/// The web's `scatter.ts` and Android's `WallpaperScatter.kt` draw the same
/// numbers, so a change to one is made to the others.
enum WallpaperScatter {
    typealias Row = WallpaperSurface.Row
    /// An area's rows, by their pixel down from the middle of the screen.
    typealias Sheet = @Sendable (Int) -> Row

    /// Part of the sheet, in pixels from the middle of the screen, at `scale` pixels a point.
    struct Area {
        let left, top, w, h: Int
        let scale: Double
    }

    /// What draws `kind` if it never repeats, and nil if it is a tile.
    static func sheet(_ kind: WallpaperTexture.Kind) -> ((Area) -> Sheet)? {
        switch kind {
        case .seeded: seeded
        case .plaster: plaster
        case .hammered: hammered
        case .mosaic: mosaic
        case .linen: linen
        case .damask, .herringbone, .reeded: nil
        }
    }

    private static func roll(_ seed: Int, _ n: Int) -> Double { WallpaperSurface.roll(seed, n) }
    private static func smooth(_ v: Double, _ from: Double, _ to: Double) -> Double { WallpaperSurface.smooth(v, from, to) }

    /// The `i`th seed of `seed`'s, a whole number.
    private static func branch(_ seed: Int, _ i: Int) -> Int { Int(roll(seed, i) * 4_294_967_296) }

    /// A number from 0 up to 1 for the place `i` across and `j` down.
    private static func spot(_ seed: Int, _ i: Int, _ j: Int) -> Double { roll(branch(seed, j), i) }

    private static func whole(_ v: Double) -> Int { Int(v.rounded(.down)) }

    /// The cells of `side` points that come within `reach` of a stretch from `from` to `to`.
    private static func cells(_ from: Double, _ to: Double, _ side: Double, _ reach: Double) -> ClosedRange<Int> {
        whole((from - reach) / side)...whole((to + reach) / side)
    }

    /// Smooth noise, about -2 to 2, from knots `pitch` points apart.
    private struct Noise {
        let seed: Int
        let pitch: Double
        let area: Area
        let first, count: Int

        init(_ seed: Int, _ pitch: Double, _ area: Area) {
            self.seed = seed
            self.pitch = pitch
            self.area = area
            first = whole((Double(area.left) + 0.5) / area.scale / pitch) - 1
            count = whole((Double(area.left + area.w) - 0.5) / area.scale / pitch) + 3 - first
        }

        // The shares of the four knots around a place `f` of the way from the second to the third.
        private func end(_ f: Double) -> Double { f * f * f / 6 }
        private func inner(_ f: Double) -> Double { (4 - 6 * f * f + 3 * f * f * f) / 6 }

        /// The row `y` points down, by the pixel.
        func row(_ y: Double) -> [Double] {
            let at = y / pitch, j = whole(at), f = at - Double(j)
            let down = [end(1 - f), inner(f), inner(1 - f), end(f)]
            var knots = [Double](repeating: 0, count: count)
            for k in 0..<4 {
                let line = branch(seed, j - 1 + k)
                for i in 0..<count { knots[i] += (roll(line, first + i) * 2 - 1) * 3.6 * down[k] }
            }
            return (0..<area.w).map { x in
                let at = (Double(area.left + x) + 0.5) / area.scale / pitch
                let i = whole(at), f = at - Double(i), k = i - 1 - first
                let before = knots[k] * end(1 - f) + knots[k + 1] * inner(f)
                return before + knots[k + 2] * inner(1 - f) + knots[k + 3] * end(f)
            }
        }
    }

    /// Calls `body` with each pixel of a row whose middle is from `least` to `most` points right of `x`, and how far right it is.
    @inline(__always)
    private static func near(_ x: Double, _ least: Double, _ most: Double, _ area: Area, _ body: (Int, Double) -> Void) {
        let from = max(Int(((x + least) * area.scale - 0.5).rounded(.up)), area.left)
        let to = min(Int(((x + most) * area.scale - 0.5).rounded(.down)), area.left + area.w - 1)
        guard from <= to else { return }
        for i in from...to { body(i - area.left, (Double(i) + 0.5) / area.scale - x) }
    }

    /// Shapes by the bands of 16 points they come into, in order, so a row looks at few.
    private struct Bands<Shape: Sendable>: Sendable {
        private var bands: [Int: [Shape]] = [:]

        init(_ shapes: [Shape], y: (Shape) -> Double, reach: (Shape) -> Double) {
            for shape in shapes {
                for band in cells(y(shape), y(shape), 16, reach(shape)) { bands[band, default: []].append(shape) }
            }
        }

        func at(_ y: Double) -> [Shape] { bands[whole(y / 16)] ?? [] }
    }

    /// Keeps what `make` gives for each cell.
    private final class Kept<T> {
        private var all: [SIMD2<Int>: T] = [:]
        private let make: (Int, Int) -> T

        init(_ make: @escaping (Int, Int) -> T) { self.make = make }

        func at(_ i: Int, _ j: Int) -> T {
            if let made = all[SIMD2(i, j)] { return made }
            let made = make(i, j)
            all[SIMD2(i, j)] = made
            return made
        }
    }

    /// What `of` gives for each cell of `side` points within `reach` of `area`, row by row.
    private static func over<T>(_ area: Area, _ side: Double, _ reach: Double, _ of: (Int, Int) -> [T]) -> [T] {
        let across = cells(Double(area.left) / area.scale, Double(area.left + area.w) / area.scale, side, reach)
        let down = cells(Double(area.top) / area.scale, Double(area.top + area.h) / area.scale, side, reach)
        return down.flatMap { j in across.flatMap { i in of(i, j) } }
    }

    private static func blank(_ w: Int) -> Row { Row(height: .init(repeating: 0, count: w), sheen: .init(repeating: 0, count: w)) }

    // MARK: Seeded

    private struct Bubble {
        let x, y, wide, tall, rank: Double

        func isApart(from b: Bubble) -> Bool {
            let dx = (x - b.x) / (wide + b.wide + 1.2), dy = (y - b.y) / (tall + b.tall + 1.2)
            return dx * dx + dy * dy > 1
        }
    }

    /// The bubbles, the longest first: a cell's side, with four tries in each, then half a bubble's length and how many times as long as wide it is.
    private static let kinds: [(side: Double, least: Double, most: Double, round: Double, thin: Double)] = [
        (149.6, 7, 12.5, 2.3, 4.2),
        (69.5, 3.2, 6.5, 1.7, 4.4),
        (40.8, 1.4, 3, 1.3, 2.9),
        (24.1, 0.45, 1.1, 1, 1.5),
    ]

    /// Every bubble that comes into `area`. One gives way to any longer kind's, and to a try of its own kind with a lower rank.
    private static func bubbles(_ area: Area) -> [Bubble] {
        let kinds = kinds
        let tries = kinds.enumerated().map { k, kind in
            Kept { i, j in
                (0..<4).map { n -> Bubble in
                    func r(_ what: Int) -> Double { spot(410 + k * 40 + n * 10 + what, i, j) }
                    let tall = kind.least + (kind.most - kind.least) * r(2) * r(3)
                    let wide = tall / (kind.round + (kind.thin - kind.round) * r(4))
                    return Bubble(x: (Double(i) + r(0)) * kind.side, y: (Double(j) + r(1)) * kind.side, wide: wide, tall: tall, rank: r(5))
                }
            }
        }
        /// Whether `one` is clear of all of kind `k` in `of` that rank below `under`.
        func clear(_ one: Bubble, _ k: Int, _ of: Kept<[Bubble]>, under: Double) -> Bool {
            let reach = one.tall + kinds[k].most + 1.2
            let across = cells(one.x, one.x, kinds[k].side, reach)
            return cells(one.y, one.y, kinds[k].side, reach).allSatisfy { j in
                across.allSatisfy { i in of.at(i, j).allSatisfy { $0.rank >= under || one.isApart(from: $0) } }
            }
        }
        var stand: [Kept<[Bubble]>] = []
        for k in kinds.indices {
            let longer = stand
            stand.append(Kept { i, j in
                tries[k].at(i, j).filter { one in
                    clear(one, k, tries[k], under: one.rank) && longer.indices.allSatisfy { clear(one, $0, longer[$0], under: 2) }
                }
            })
        }
        return kinds.indices.flatMap { k in over(area, kinds[k].side, kinds[k].most + 1) { stand[k].at($0, $1) } }
    }

    /// Seeded glass: air bubbles drawn out along the sheet like seeds, the small ones still round.
    static func seeded(_ area: Area) -> Sheet {
        let (w, scale) = (area.w, area.scale)
        let bands = Bands(bubbles(area), y: \.y, reach: { $0.tall + 1 / scale })
        let wave = Noise(46, 240.0 / 7, area)
        return { line in
            let y = (Double(line) + 0.5) / scale
            var row = blank(w)
            var aim = [SIMD2<Double>](repeating: .zero, count: w)
            row.height = wave.row(y).map { 0.9 * $0 }
            for bubble in bands.at(y) {
                let (wide, tall) = (bubble.wide, bubble.tall)
                let v = (y - bubble.y) / tall
                if abs(v) >= 1 + 1 / (tall * scale) { continue }
                near(bubble.x, -wide - 1 / scale, wide + 1 / scale, area) { i, right in
                    let u = right / wide, r = (u * u + v * v).squareRoot()
                    let a = u / wide, b = v / tall, fall = (a * a + b * b).squareRoot()
                    if fall == 0 { return }
                    // The rim turns light back like a mirror, wider on a large bubble. It gathers light from all round, so it is never quite dark.
                    let deep = (1 - r) * r / fall
                    let rim = 1 - smooth(deep, 0.25, 0.85 + 0.06 * wide)
                    let cover = min(max(deep * scale + 0.5, 0), 1)
                    let edge = cover * rim * 0.6 / fall
                    // The air inside bends light outward like a lens, so each side of a bubble shows what is past that
                    // side, more of it further from the middle. A long one bends as a round one would, so it turns
                    // from end to end too. Past that is a dim band, whose light stays in the glass.
                    let inside = cover * (1 - rim)
                    aim[i].x += 0.75 * inside * u + edge * a
                    aim[i].y += 0.75 * inside * v + edge * b
                    row.sheen[i] += cover * rim * 0.6 + inside * (0.04 - 0.16 * smooth(r, 0.2, 0.9))
                }
            }
            row.aim = aim
            return row
        }
    }

    // MARK: Plaster

    /// A cell of plaster is this many points, with four strokes in each.
    private static let strokes = 46.0

    private struct Stroke {
        let x, y, cosine, sine, long, wide, bend, base, rank, slack, reachX, reachY: Double

        init(_ i: Int, _ j: Int, _ n: Int) {
            func r(_ what: Int) -> Double { spot(510 + n * 10 + what, i, j) }
            let angle = r(2) * .pi
            x = (Double(i) + r(0)) * strokes
            y = (Double(j) + r(1)) * strokes
            cosine = cos(angle)
            sine = sin(angle)
            long = 31 + 47 * r(3)
            wide = 11.5 + 16.5 * r(4)
            bend = (r(5) - 0.5) * 0.0062
            base = (r(6) - 0.5) * 0.94
            rank = r(7)
            slack = 8 + abs(bend) * long * long
            reachX = abs(cosine) * long + abs(sine) * wide + slack
            reachY = abs(sine) * long + abs(cosine) * wide + slack
        }
    }

    /// Trowelled plaster: broad overlapping strokes, each a plane with a lip, over fine grit.
    static func plaster(_ area: Area) -> Sheet {
        let (w, scale) = (area.w, area.scale)
        // The furthest a stroke reaches: its half length and half width at a slant, its bend and the warp.
        let all = over(area, strokes, 110) { i, j in (0..<4).map { Stroke(i, j, $0) } }.sorted { $0.rank < $1.rank }
        let bands = Bands(all, y: \.y, reach: \.reachY)
        let ground = Noise(52, 37.5, area), sheen = Noise(55, 37.5, area)
        let warpX = Noise(53, 20, area), warpY = Noise(54, 20, area)
        let grit = Noise(56, 300.0 / 110, area), dust = Noise(57, 1, area)
        return { line in
            let y = (Double(line) + 0.5) / scale
            var row = Row(height: ground.row(y).map { 0.42 * $0 }, sheen: sheen.row(y).map { 0.07 * $0 })
            let across = warpX.row(y), along = warpY.row(y)
            for s in bands.at(y) {
                let down = y - s.y
                if abs(down) >= s.reachY { continue }
                // Where the row crosses the stroke, from side to side and from end to end.
                let sideA = (down * s.cosine - s.wide - s.slack) / s.sine, sideB = (down * s.cosine + s.wide + s.slack) / s.sine
                let endA = (-down * s.sine - s.long - s.slack) / s.cosine, endB = (-down * s.sine + s.long + s.slack) / s.cosine
                let least = max(-s.reachX, min(sideA, sideB), min(endA, endB))
                let most = min(s.reachX, max(sideA, sideB), max(endA, endB))
                near(s.x, least, most, area) { i, right in
                    let dx = right + 3.6 * across[i]
                    let dy = down + right * right * s.bend + 3.6 * along[i]
                    let v = (dy * s.cosine - dx * s.sine) / s.wide
                    if abs(v) >= 1 { return }
                    let u = (dx * s.cosine + dy * s.sine) / s.long
                    if abs(u) >= 1 { return }
                    let away = u * u * abs(u).squareRoot() + v * v * abs(v).squareRoot()
                    if away >= 1 { return }
                    let inside = smooth(1 - away.squareRoot(), 0, 0.45)
                    let blade = s.base + 0.78 * v + 0.31 * u + 0.26 * smooth(v, 0.4, 1)
                    row.height[i] += (blade - row.height[i]) * inside * 0.72
                }
            }
            let gritRow = grit.row(y), dustRow = dust.row(y)
            for x in 0..<w { row.height[x] += 0.055 * gritRow[x] + 0.03 * dustRow[x] }
            return row
        }
    }

    // MARK: Hammered

    private struct Blow {
        let x, y, r: Double
        /// As far as its rounded rim goes.
        var reach: Double { r * 1.05 }
    }

    /// A cell of beaten metal is `side` points, more than the least between two blows, `apart`, and is struck at `tries` times.
    private static let beaten = (side: 40.0, tries: 107, apart: 19.5)

    /// The cells are struck in four turns, no two of a turn side by side, so what a cell holds depends on its neighbors alone.
    private final class Blows {
        private var all: [SIMD2<Int>: [Blow]] = [:]

        private func turn(_ i: Int, _ j: Int) -> Int { (i & 1) + 2 * (j & 1) }

        func struck(_ i: Int, _ j: Int) -> [Blow] {
            if let made = all[SIMD2(i, j)] { return made }
            let (side, tries, apart) = beaten
            var around: [Blow] = []
            for b in j - 1...j + 1 {
                for a in i - 1...i + 1 where turn(a, b) < turn(i, j) { around += struck(a, b) }
            }
            var out: [Blow] = []
            let acrosses = branch(branch(61, j), i), downs = branch(branch(62, j), i), sizes = branch(branch(63, j), i)
            for n in 0..<tries {
                let x = (Double(i) + roll(acrosses, n)) * side, y = (Double(j) + roll(downs, n)) * side
                // Nearer than two of them are wide, so some meet and some leave the sheet between.
                func clear(_ other: Blow) -> Bool {
                    let dx = x - other.x, dy = y - other.y
                    return dx * dx + dy * dy > apart * apart
                }
                if around.allSatisfy(clear), out.allSatisfy(clear) { out.append(Blow(x: x, y: y, r: 12.5 + 3.5 * (roll(sizes, n) - 0.5))) }
            }
            all[SIMD2(i, j)] = out
            return out
        }
    }

    /// Beaten metal: round blows into a flat sheet. One alone keeps its round edge, and two that meet share a straight ridge.
    static func hammered(_ area: Area) -> Sheet {
        let bands = Bands(over(area, beaten.side, 15, Blows().struck), y: \.y, reach: \.reach)
        return { line in
            let y = (Double(line) + 0.5) / area.scale
            var row = blank(area.w)
            for blow in bands.at(y) {
                let down = y - blow.y
                if abs(down) >= blow.reach { continue }
                near(blow.x, -blow.reach, blow.reach, area) { i, right in
                    let bowl = 3.4 * ((right * right + down * down) / (blow.r * blow.r) - 1)
                    let level = max(0.3 - abs(bowl - row.height[i]), 0)
                    row.height[i] = min(bowl, row.height[i]) - level * level / 1.2
                }
            }
            return row
        }
    }

    // MARK: Mosaic

    /// Squares of 3 points, each its own shade, with a dark line of 1 between. Neighbors in the file are no more alike than any two shades, so a square takes any of them.
    static func mosaic(_ area: Area) -> Sheet {
        let shades = WallpaperSurface.shades
        return { line in
            let y = (Double(line) + 0.5) / area.scale
            var row = blank(area.w)
            let j = whole(y / 4), v = y - Double(j) * 4
            let edgeY = min(v, 3 - v)
            let seeds = branch(71, j)
            for x in 0..<area.w {
                let at = (Double(area.left + x) + 0.5) / area.scale
                let i = whole(at / 4), u = at - Double(i) * 4
                let edge = min(u, 3 - u, edgeY)
                let shade = shades[Int(roll(seeds, i) * Double(shades.count))]
                row.height[x] = 0.45 * smooth(edge, -0.3, 0.3)
                row.sheen[x] = -1 + (shade + 1) * min(max(edge * area.scale + 0.5, 0), 1)
            }
            return row
        }
    }

    // MARK: Linen

    /// A number around 0 of spread 1, most often near 0: the four bytes of `v` added.
    private static func bell(_ v: Int) -> Double {
        // In steps: as one expression, Xcode 26's compiler gives up on its types.
        var sum = v & 255
        sum += (v >> 8) & 255
        sum += (v >> 16) & 255
        sum += (v >> 24) & 255
        return Double(sum - 510) / 147.8
    }

    /// A knot of the thread `knots`: a bell leaning a little to the light side.
    private static func knotted(_ knots: Int, _ knot: Int) -> Double {
        let v = bell(branch(knots, knot))
        return v + 0.05 * (v * v - 1)
    }

    /// Linen, as Quicksilver for iOS weaves it. A thread is half a point wide and keeps one lightness from a knot
    /// to the next, 7.5 to 16.5 points on, but for a slope of 2 points after the knot. A fiber is half as wide,
    /// fainter, and has a new lightness every half a point to a point with no slope between. `threads` and
    /// `fibers` are the shares of the cloth's spread, squared, that each way's have where a pixel is one thread
    /// wide, and `lift` the share of a thread's that it has its whole length. The cloth's spread is 1 there:
    /// `height` and `sheen` are what that is worth, fitted to the 250 threads each way this replaces.
    private static let woven = (threads: 0.46, fibers: 0.04, lift: 0.05, height: 0.048, sheen: 0.29)

    /// One way's threads, or its fibers if `fine`, each `wide` points and side by side from the middle of the
    /// screen: those under the pixels `from` to `to`, at `scale` pixels a point. Each has the seed of its knots,
    /// how many points apart they are, where along it the first is, and what its lightness is worth.
    private struct Lanes: Sendable {
        let fine: Bool
        /// A pixel in lanes, and how many lanes one can lie over.
        let pixel: Double
        let taps, first, count: Int
        var knots: [Int] = []
        var apart: [Double] = [], phase: [Double] = [], gain: [Double] = [], lift: [Double] = []

        init(_ seed: Int, _ wide: Double, fine: Bool, from: Int, to: Int, scale: Double) {
            self.fine = fine
            pixel = 1 / (scale * wide)
            taps = Int(pixel.rounded(.up)) + 1
            first = whole(Double(from) * pixel)
            count = whole(Double(to) * pixel) + taps - first
            let woven = woven
            for i in 0..<count {
                let key = branch(seed, first + i)
                knots.append(branch(key, 0))
                phase.append(roll(key, 2))
                // From 0.55 to 1.45: some are plain and some slubby. The mean square of that is 1.0675.
                let lively = (0.55 + 0.9 * roll(key, 3)) / (1.0675).squareRoot()
                if fine {
                    apart.append(0.5 + 0.5 * roll(key, 1))
                    // A lightness is drawn evenly from -1 to 1, of mean square a third, and a pixel as wide as a thread is two fibers.
                    gain.append(lively * (woven.fibers * 6).squareRoot())
                    lift.append(0)
                } else {
                    let space = 7.5 + 9 * roll(key, 1)
                    apart.append(space)
                    // A slope between two knots keeps two thirds of their spread, which is made up for here.
                    let kept = 1 - 2 / (3 * space)
                    gain.append(lively * (woven.threads * (1 - woven.lift) / kept).squareRoot())
                    lift.append(bell(branch(key, 4)) * (woven.threads * woven.lift).squareRoot())
                }
            }
        }

        /// The lightness of lane `i`, `place` knots along it.
        private func light(_ i: Int, _ place: Double) -> Double {
            let knot = whole(place)
            if fine { return (roll(knots[i], knot) * 2 - 1) * gain[i] }
            let before = knotted(knots[i], knot)
            let rise = knotted(knots[i], knot + 1) - before
            return lift[i] + (before + rise * min((place - Double(knot)) * apart[i] / 2, 1)) * gain[i]
        }

        /// The lightness of every lane, `at` points along them.
        func lights(_ at: Double) -> [Double] {
            (0..<count).map { light($0, phase[$0] + at / apart[$0]) }
        }

        /// Calls `body` with each lane the pixel `at` lies over, and the share of the pixel that is on it.
        func under(_ at: Int, _ body: (Int, Double) -> Void) {
            let lane = whole(Double(at) * pixel)
            for k in 0..<taps {
                let low = max(Double(lane + k) / pixel, Double(at))
                let high = min(Double(lane + k + 1) / pixel, Double(at) + 1)
                if high > low { body(lane + k - first, high - low) }
            }
        }

        /// Adds `share` of lane `i`'s lightness to `out`, a row of pixels whose middles are `at` points along it.
        func add(_ i: Int, _ share: Double, _ at: [Double], to out: inout [Double]) {
            let start = phase[i], space = apart[i]
            var knot: Int?
            var level = 0.0
            // The lightness between this pixel's knot and the next, and whether the pixel may be on the slope between them.
            var before = 0.0, rise = 0.0, slope = false
            for x in out.indices {
                let place = start + at[x] / space
                var here = knot ?? 0
                if knot != whole(place) {
                    here = whole(place)
                    knot = here
                    if fine {
                        level = share * (roll(knots[i], here) * 2 - 1) * gain[i]
                    } else {
                        before = knotted(knots[i], here)
                        rise = knotted(knots[i], here + 1) - before
                        level = share * (lift[i] + (before + rise) * gain[i])
                        slope = true
                    }
                }
                if slope {
                    let along = (place - Double(here)) * space / 2
                    if along < 1 {
                        out[x] += share * (lift[i] + (before + rise * along) * gain[i])
                        continue
                    }
                    slope = false
                }
                out[x] += level
            }
        }
    }

    /// The lanes that run down, with each pixel's first of them and its share on each it lies over.
    private struct Warp: Sendable {
        let lanes: Lanes
        var first: [Int]
        var shares: [Double]

        init(_ lanes: Lanes, left: Int, w: Int) {
            self.lanes = lanes
            first = .init(repeating: -1, count: w)
            shares = .init(repeating: 0, count: w * lanes.taps)
            for x in 0..<w {
                lanes.under(left + x) { i, share in
                    if first[x] < 0 { first[x] = i }
                    shares[x * lanes.taps + i - first[x]] = share
                }
            }
        }
    }

    /// Fine linen woven from a seed: threads down and across, each lighter and darker along its length, and the fibers they are spun from. A pixel is the mean of the cloth under it.
    static func linen(_ area: Area) -> Sheet {
        let (left, w, scale) = (area.left, area.w, area.scale)
        let down = [false, true].map { fine in
            Warp(Lanes(fine ? 83 : 81, fine ? 0.25 : 0.5, fine: fine, from: left, to: left + w - 1, scale: scale), left: left, w: w)
        }
        let across = [false, true].map { fine in
            Lanes(fine ? 84 : 82, fine ? 0.25 : 0.5, fine: fine, from: area.top, to: area.top + area.h - 1, scale: scale)
        }
        // How high a thread stands: round, once there are pixels enough to show it.
        let round = 0.16 * smooth(scale, 4, 8)
        @Sendable func high(_ at: Double) -> Double {
            let d = at - at.rounded(.down) - 0.5
            return round * (1 - 4 * d * d)
        }
        // The middle of each pixel of a row, in points.
        let middles = (0..<w).map { (Double(left + $0) + 0.5) / scale }
        let woven = woven
        return { line in
            let y = (Double(line) + 0.5) / scale
            var light = [Double](repeating: 0, count: w)
            for way in down {
                let all = way.lanes.lights(y), taps = way.lanes.taps
                for x in 0..<w {
                    for k in 0..<taps { light[x] += way.shares[x * taps + k] * all[way.first[x] + k] }
                }
            }
            for way in across {
                way.under(line) { i, share in way.add(i, share, middles, to: &light) }
            }
            let up = high(y * 2)
            return Row(
                height: (0..<w).map { woven.height * light[$0] + (round > 0 ? high(middles[$0] * 2) + up : 0) },
                sheen: light.map { woven.sheen * $0 }
            )
        }
    }
}
