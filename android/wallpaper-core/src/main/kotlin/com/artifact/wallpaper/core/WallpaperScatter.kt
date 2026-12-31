package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.WallpaperSurface.Aim
import com.artifact.wallpaper.core.WallpaperSurface.Row
import com.artifact.wallpaper.core.WallpaperSurface.roll
import com.artifact.wallpaper.core.WallpaperSurface.smooth
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * The surfaces with no pattern to them, drawn without a tile: seeded glass,
 * plaster, beaten metal, mosaic and linen. Each shape comes from a seed and its place
 * on a sheet with no edges, whose 0, 0 is the middle of the screen, so any
 * part of the sheet can be drawn by itself and none of it repeats.
 *
 * The web's `scatter.ts` and Apple's `WallpaperScatter.swift` draw the same
 * numbers, so a change to one is made to the others.
 */
internal object WallpaperScatter {
    /** Part of the sheet, in pixels from the middle of the screen, at [scale] pixels a dp. */
    class Area(val left: Int, val top: Int, val w: Int, val h: Int, val scale: Double)

    /** What draws [kind] if it never repeats, and null if it is a tile. */
    fun sheet(kind: WallpaperTexture.Kind): ((Area) -> (Int) -> Row)? = when (kind) {
        WallpaperTexture.Kind.Seeded -> ::seeded
        WallpaperTexture.Kind.Plaster -> ::plaster
        WallpaperTexture.Kind.Hammered -> ::hammered
        WallpaperTexture.Kind.Mosaic -> ::mosaic
        WallpaperTexture.Kind.Linen -> ::linen
        else -> null
    }

    /** The [i]th seed of [seed]'s, a whole number. */
    private fun branch(seed: Int, i: Int): Int = (roll(seed, i) * 4294967296.0).toLong().toInt()

    /** A number from 0 up to 1 for the place [i] across and [j] down. */
    private fun spot(seed: Int, i: Int, j: Int): Double = roll(branch(seed, j), i)

    private fun whole(v: Double): Int = floor(v).toInt()

    /** The cells of [side] dp that come within [reach] of a stretch from [from] to [to]. */
    private fun cells(from: Double, to: Double, side: Double, reach: Double): IntRange = whole((from - reach) / side)..whole((to + reach) / side)

    /** Smooth noise, about -2 to 2, from knots [pitch] dp apart. */
    private class Noise(private val seed: Int, private val pitch: Double, private val area: Area) {
        private val first = whole((area.left + 0.5) / area.scale / pitch) - 1
        private val count = whole((area.left + area.w - 0.5) / area.scale / pitch) + 3 - first

        // The shares of the four knots around a place f of the way from the second to the third.
        private fun end(f: Double) = f * f * f / 6
        private fun inner(f: Double) = (4 - 6 * f * f + 3 * f * f * f) / 6

        /** The row [y] dp down, by the pixel. */
        fun row(y: Double): DoubleArray {
            val at = y / pitch; val j = whole(at); val f = at - j
            val down = doubleArrayOf(end(1 - f), inner(f), inner(1 - f), end(f))
            val knots = DoubleArray(count)
            for (k in 0 until 4) {
                val line = branch(seed, j - 1 + k)
                for (i in 0 until count) knots[i] += (roll(line, first + i) * 2 - 1) * 3.6 * down[k]
            }
            return DoubleArray(area.w) { x ->
                val across = (area.left + x + 0.5) / area.scale / pitch
                val i = whole(across); val g = across - i; val k = i - 1 - first
                val before = knots[k] * end(1 - g) + knots[k + 1] * inner(g)
                before + knots[k + 2] * inner(1 - g) + knots[k + 3] * end(g)
            }
        }
    }

    /** Calls [body] with each pixel of a row whose middle is from [least] to [most] dp right of [x], and how far right it is. */
    private inline fun near(x: Double, least: Double, most: Double, area: Area, body: (Int, Double) -> Unit) {
        val from = max(ceil((x + least) * area.scale - 0.5).toInt(), area.left)
        val to = min(floor((x + most) * area.scale - 0.5).toInt(), area.left + area.w - 1)
        for (i in from..to) body(i - area.left, (i + 0.5) / area.scale - x)
    }

    /** [shapes] by the bands of 16 dp they come into, in order, so a row looks at few. */
    private fun <T> banded(shapes: List<T>, y: (T) -> Double, reach: (T) -> Double): (Double) -> List<T> {
        val bands = HashMap<Int, ArrayList<T>>()
        for (shape in shapes) for (band in cells(y(shape), y(shape), 16.0, reach(shape))) bands.getOrPut(band) { ArrayList() } += shape
        return { bands[whole(it / 16)] ?: emptyList() }
    }

    /** Keeps what [make] gives for each cell. */
    private class Kept<T : Any>(private val make: (Int, Int) -> T) {
        private val all = HashMap<Long, T>()
        operator fun invoke(i: Int, j: Int): T {
            val key = (i.toLong() shl 32) or (j.toLong() and 0xFFFFFFFFL)
            return all[key] ?: make(i, j).also { all[key] = it }
        }
    }

    /** What [of] gives for each cell of [side] dp within [reach] of [area], row by row. */
    private inline fun <T> over(area: Area, side: Double, reach: Double, of: (Int, Int) -> List<T>): List<T> {
        val out = ArrayList<T>()
        val across = cells(area.left / area.scale, (area.left + area.w) / area.scale, side, reach)
        for (j in cells(area.top / area.scale, (area.top + area.h) / area.scale, side, reach)) for (i in across) out += of(i, j)
        return out
    }

    // Seeded

    private class Bubble(val x: Double, val y: Double, val wide: Double, val tall: Double, val rank: Double)

    /** A kind of bubble: a cell's [side], with four tries in each, then half a bubble's length and how many times as long as wide it is. */
    private class Bubbles(val side: Double, val least: Double, val most: Double, val round: Double, val thin: Double)

    /** The longest first. */
    private val BUBBLES = listOf(
        Bubbles(149.6, 7.0, 12.5, 2.3, 4.2),
        Bubbles(69.5, 3.2, 6.5, 1.7, 4.4),
        Bubbles(40.8, 1.4, 3.0, 1.3, 2.9),
        Bubbles(24.1, 0.45, 1.1, 1.0, 1.5),
    )

    private fun apart(a: Bubble, b: Bubble): Boolean {
        val dx = (a.x - b.x) / (a.wide + b.wide + 1.2); val dy = (a.y - b.y) / (a.tall + b.tall + 1.2)
        return dx * dx + dy * dy > 1
    }

    /** Every bubble that comes into [area]. One gives way to any longer kind's, and to a try of its own kind with a lower rank. */
    private fun bubbles(area: Area): List<Bubble> {
        val tries = BUBBLES.mapIndexed { k, kind ->
            Kept { i, j ->
                List(4) { n ->
                    fun r(what: Int) = spot(410 + k * 40 + n * 10 + what, i, j)
                    val tall = kind.least + (kind.most - kind.least) * r(2) * r(3)
                    Bubble((i + r(0)) * kind.side, (j + r(1)) * kind.side, tall / (kind.round + (kind.thin - kind.round) * r(4)), tall, r(5))
                }
            }
        }
        /** Whether [one] is clear of all of kind [k] in [of] that rank below [under]. */
        fun clear(one: Bubble, k: Int, of: Kept<List<Bubble>>, under: Double): Boolean {
            val reach = one.tall + BUBBLES[k].most + 1.2
            val across = cells(one.x, one.x, BUBBLES[k].side, reach)
            return cells(one.y, one.y, BUBBLES[k].side, reach).all { j -> across.all { i -> of(i, j).all { it.rank >= under || apart(one, it) } } }
        }
        val stand = ArrayList<Kept<List<Bubble>>>()
        for (k in BUBBLES.indices) stand += Kept { i, j ->
            tries[k](i, j).filter { one -> clear(one, k, tries[k], one.rank) && (0 until k).all { clear(one, it, stand[it], 2.0) } }
        }
        return BUBBLES.indices.flatMap { k -> over(area, BUBBLES[k].side, BUBBLES[k].most + 1) { i, j -> stand[k](i, j) } }
    }

    /** Seeded glass: air bubbles drawn out along the sheet like seeds, the small ones still round. */
    fun seeded(area: Area): (Int) -> Row {
        val w = area.w; val scale = area.scale
        val at = banded(bubbles(area), { it.y }) { it.tall + 1 / scale }
        val wave = Noise(46, 240.0 / 7, area)
        return { line ->
            val y = (line + 0.5) / scale
            val aim = Aim(w)
            val waves = wave.row(y)
            val row = Row(DoubleArray(w) { 0.9 * waves[it] }, DoubleArray(w), aim)
            for (bubble in at(y)) {
                val wide = bubble.wide; val tall = bubble.tall
                val v = (y - bubble.y) / tall
                if (abs(v) >= 1 + 1 / (tall * scale)) continue
                near(bubble.x, -wide - 1 / scale, wide + 1 / scale, area) { i, right ->
                    val u = right / wide; val r = sqrt(u * u + v * v)
                    val a = u / wide; val b = v / tall; val fall = sqrt(a * a + b * b)
                    if (fall > 0) {
                        // The rim turns light back like a mirror, wider on a large bubble. It gathers light from all round, so it is never quite dark.
                        val deep = (1 - r) * r / fall
                        val rim = 1 - smooth(deep, 0.25, 0.85 + 0.06 * wide)
                        val cover = (deep * scale + 0.5).coerceIn(0.0, 1.0)
                        val edge = cover * rim * 0.6 / fall
                        // The air inside bends light outward like a lens, so each side of a bubble shows what is past that
                        // side, more of it further from the middle. A long one bends as a round one would, so it turns
                        // from end to end too. Past that is a dim band, whose light stays in the glass.
                        val inside = cover * (1 - rim)
                        aim.x[i] += 0.75 * inside * u + edge * a
                        aim.y[i] += 0.75 * inside * v + edge * b
                        row.sheen[i] += cover * rim * 0.6 + inside * (0.04 - 0.16 * smooth(r, 0.2, 0.9))
                    }
                }
            }
            row
        }
    }

    // Plaster

    /** A cell of plaster is this many dp, with four strokes in each. */
    private const val STROKES = 46.0

    private class Stroke(i: Int, j: Int, n: Int) {
        private val seed = 510 + n * 10
        private val angle = spot(seed + 2, i, j) * PI
        val x = (i + spot(seed, i, j)) * STROKES
        val y = (j + spot(seed + 1, i, j)) * STROKES
        val cosine = cos(angle)
        val sine = sin(angle)
        val long = 31 + 47 * spot(seed + 3, i, j)
        val wide = 11.5 + 16.5 * spot(seed + 4, i, j)
        val bend = (spot(seed + 5, i, j) - 0.5) * 0.0062
        val base = (spot(seed + 6, i, j) - 0.5) * 0.94
        val rank = spot(seed + 7, i, j)
        val slack = 8 + abs(bend) * long * long
        val reachX = abs(cosine) * long + abs(sine) * wide + slack
        val reachY = abs(sine) * long + abs(cosine) * wide + slack
    }

    /** Trowelled plaster: broad overlapping strokes, each a plane with a lip, over fine grit. */
    fun plaster(area: Area): (Int) -> Row {
        val w = area.w; val scale = area.scale
        // The furthest a stroke reaches: its half length and half width at a slant, its bend and the warp.
        val strokes = over(area, STROKES, 110.0) { i, j -> List(4) { Stroke(i, j, it) } }.sortedBy { it.rank }
        val at = banded(strokes, { it.y }) { it.reachY }
        val ground = Noise(52, 37.5, area); val sheen = Noise(55, 37.5, area)
        val warpX = Noise(53, 20.0, area); val warpY = Noise(54, 20.0, area)
        val grit = Noise(56, 300.0 / 110, area); val dust = Noise(57, 1.0, area)
        return { line ->
            val y = (line + 0.5) / scale
            val groundRow = ground.row(y); val sheenRow = sheen.row(y)
            val across = warpX.row(y); val along = warpY.row(y)
            val gritRow = grit.row(y); val dustRow = dust.row(y)
            val row = Row(DoubleArray(w) { 0.42 * groundRow[it] }, DoubleArray(w) { 0.07 * sheenRow[it] })
            for (s in at(y)) {
                val down = y - s.y
                if (abs(down) >= s.reachY) continue
                // Where the row crosses the stroke, from side to side and from end to end.
                val sideA = (down * s.cosine - s.wide - s.slack) / s.sine; val sideB = (down * s.cosine + s.wide + s.slack) / s.sine
                val endA = (-down * s.sine - s.long - s.slack) / s.cosine; val endB = (-down * s.sine + s.long + s.slack) / s.cosine
                val least = max(-s.reachX, max(min(sideA, sideB), min(endA, endB)))
                val most = min(s.reachX, min(max(sideA, sideB), max(endA, endB)))
                near(s.x, least, most, area) { i, right ->
                    val dx = right + 3.6 * across[i]
                    val dy = down + right * right * s.bend + 3.6 * along[i]
                    val v = (dy * s.cosine - dx * s.sine) / s.wide
                    val u = (dx * s.cosine + dy * s.sine) / s.long
                    if (abs(v) < 1 && abs(u) < 1) {
                        val away = u * u * sqrt(abs(u)) + v * v * sqrt(abs(v))
                        if (away < 1) {
                            val inside = smooth(1 - sqrt(away), 0.0, 0.45)
                            val blade = s.base + 0.78 * v + 0.31 * u + 0.26 * smooth(v, 0.4, 1.0)
                            row.height[i] += (blade - row.height[i]) * inside * 0.72
                        }
                    }
                }
            }
            for (x in 0 until w) row.height[x] += 0.055 * gritRow[x] + 0.03 * dustRow[x]
            row
        }
    }

    // Hammered

    private class Blow(val x: Double, val y: Double, val r: Double) {
        /** As far as its rounded rim goes. */
        val reach = r * 1.05
    }

    /** A cell of beaten metal is this many dp, more than the least between two blows, [APART], and is struck at [TRIES] times. */
    private const val BLOWS = 40.0
    private const val TRIES = 107
    private const val APART = 19.5

    private class Blows {
        private fun turn(i: Int, j: Int) = (i and 1) + 2 * (j and 1)

        /** A cell's blows. The cells are struck in four turns, no two of a turn side by side, so what a cell holds depends on its neighbors alone. */
        val struck: Kept<List<Blow>> = Kept { i, j -> strike(i, j) }

        private fun strike(i: Int, j: Int): List<Blow> {
            val around = ArrayList<Blow>()
            for (b in j - 1..j + 1) for (a in i - 1..i + 1) if (turn(a, b) < turn(i, j)) around += struck(a, b)
            val out = ArrayList<Blow>()
            val acrosses = branch(branch(61, j), i); val downs = branch(branch(62, j), i); val sizes = branch(branch(63, j), i)
            for (n in 0 until TRIES) {
                val x = (i + roll(acrosses, n)) * BLOWS; val y = (j + roll(downs, n)) * BLOWS
                // Nearer than two of them are wide, so some meet and some leave the sheet between.
                fun clear(other: Blow): Boolean {
                    val dx = x - other.x; val dy = y - other.y
                    return dx * dx + dy * dy > APART * APART
                }
                if (around.all(::clear) && out.all(::clear)) out += Blow(x, y, 12.5 + 3.5 * (roll(sizes, n) - 0.5))
            }
            return out
        }
    }

    /** Beaten metal: round blows into a flat sheet. One alone keeps its round edge, and two that meet share a straight ridge. */
    fun hammered(area: Area): (Int) -> Row {
        val blows = Blows()
        val at = banded(over(area, BLOWS, 15.0) { i, j -> blows.struck(i, j) }, { it.y }) { it.reach }
        return { line ->
            val y = (line + 0.5) / area.scale
            val row = Row(DoubleArray(area.w), DoubleArray(area.w))
            for (blow in at(y)) {
                val down = y - blow.y
                if (abs(down) >= blow.reach) continue
                near(blow.x, -blow.reach, blow.reach, area) { i, right ->
                    val bowl = 3.4 * ((right * right + down * down) / (blow.r * blow.r) - 1)
                    val level = max(0.3 - abs(bowl - row.height[i]), 0.0)
                    row.height[i] = min(bowl, row.height[i]) - level * level / 1.2
                }
            }
            row
        }
    }

    // Mosaic

    /** Squares of 3 dp, each its own shade, with a dark line of 1 between. Neighbors in the file are no more alike than any two shades, so a square takes any of them. */
    fun mosaic(area: Area): (Int) -> Row {
        val shades = WallpaperSurface.shades
        return { line ->
            val y = (line + 0.5) / area.scale
            val row = Row(DoubleArray(area.w), DoubleArray(area.w))
            val j = whole(y / 4); val v = y - j * 4
            val edgeY = min(v, 3 - v)
            val seeds = branch(71, j)
            for (x in 0 until area.w) {
                val at = (area.left + x + 0.5) / area.scale
                val i = whole(at / 4); val u = at - i * 4
                val edge = min(min(u, 3 - u), edgeY)
                row.height[x] = 0.45 * smooth(edge, -0.3, 0.3)
                row.sheen[x] = -1 + (shades[(roll(seeds, i) * shades.size).toInt()] + 1) * (edge * area.scale + 0.5).coerceIn(0.0, 1.0)
            }
            row
        }
    }

    // Linen

    /** A number around 0 of spread 1, most often near 0: the four bytes of [v] added. */
    private fun bell(v: Int): Double = ((v and 255) + ((v ushr 8) and 255) + ((v ushr 16) and 255) + (v ushr 24) - 510) / 147.8

    /** A knot of the thread [knots]: a bell leaning a little to the light side. */
    private fun knotted(knots: Int, knot: Int): Double {
        val v = bell(branch(knots, knot))
        return v + 0.05 * (v * v - 1)
    }

    // Linen, as Quicksilver for iOS weaves it. A thread is half a dp wide and keeps one lightness from a knot
    // to the next, 7.5 to 16.5 dp on, but for a slope of 2 dp after the knot. A fiber is half as wide, fainter,
    // and has a new lightness every half a dp to a dp with no slope between. THREADS and FIBERS are the shares
    // of the cloth's spread, squared, that each way's have where a pixel is one thread wide, and LIFT the share
    // of a thread's that it has its whole length. The cloth's spread is 1 there: LINEN_HEIGHT and LINEN_SHEEN
    // are what that is worth, fitted to the 250 threads each way this replaces.
    private const val THREADS = 0.46
    private const val FIBERS = 0.04
    private const val LIFT = 0.05
    private const val LINEN_HEIGHT = 0.048
    private const val LINEN_SHEEN = 0.29

    /**
     * One way's threads, or its fibers if [fine], each [wide] dp and side by side from the middle of the
     * screen: those under the pixels [from] to [to], at [scale] pixels a dp. Each has the seed of its knots,
     * how many dp apart they are, where along it the first is, and what its lightness is worth.
     */
    private class Lanes(seed: Int, wide: Double, private val fine: Boolean, from: Int, to: Int, scale: Double) {
        // A pixel in lanes, and how many lanes one can lie over.
        private val pixel = 1 / (scale * wide)
        val taps = ceil(pixel).toInt() + 1
        private val first = whole(from * pixel)
        val count = whole(to * pixel) + taps - first
        private val knots = IntArray(count)
        private val apart = DoubleArray(count)
        private val phase = DoubleArray(count)
        private val gain = DoubleArray(count)
        private val lift = DoubleArray(count)

        init {
            for (i in 0 until count) {
                val key = branch(seed, first + i)
                knots[i] = branch(key, 0)
                phase[i] = roll(key, 2)
                // From 0.55 to 1.45: some are plain and some slubby. The mean square of that is 1.0675.
                val lively = (0.55 + 0.9 * roll(key, 3)) / sqrt(1.0675)
                if (fine) {
                    apart[i] = 0.5 + 0.5 * roll(key, 1)
                    // A lightness is drawn evenly from -1 to 1, of mean square a third, and a pixel as wide as a thread is two fibers.
                    gain[i] = lively * sqrt(FIBERS * 6)
                } else {
                    apart[i] = 7.5 + 9 * roll(key, 1)
                    // A slope between two knots keeps two thirds of their spread, which is made up for here.
                    val kept = 1 - 2 / (3 * apart[i])
                    gain[i] = lively * sqrt(THREADS * (1 - LIFT) / kept)
                    lift[i] = bell(branch(key, 4)) * sqrt(THREADS * LIFT)
                }
            }
        }

        /** The lightness of lane [i], [place] knots along it. */
        private fun light(i: Int, place: Double): Double {
            val knot = whole(place)
            if (fine) return (roll(knots[i], knot) * 2 - 1) * gain[i]
            val before = knotted(knots[i], knot)
            val rise = knotted(knots[i], knot + 1) - before
            return lift[i] + (before + rise * min((place - knot) * apart[i] / 2, 1.0)) * gain[i]
        }

        /** The lightness of every lane, [at] dp along them. */
        fun lights(at: Double) = DoubleArray(count) { light(it, phase[it] + at / apart[it]) }

        /** Calls [body] with each lane the pixel [at] lies over, and the share of the pixel that is on it. */
        inline fun under(at: Int, body: (Int, Double) -> Unit) {
            val lane = whole(at * pixel)
            for (k in 0 until taps) {
                val low = max((lane + k) / pixel, at.toDouble())
                val high = min((lane + k + 1) / pixel, at + 1.0)
                if (high > low) body(lane + k - first, high - low)
            }
        }

        /** Adds [share] of lane [i]'s lightness to [out], a row of pixels whose middles are [at] dp along it. */
        fun add(i: Int, share: Double, at: DoubleArray, out: DoubleArray) {
            val start = phase[i]; val space = apart[i]
            var knot = 0; var known = false
            var level = 0.0
            // The lightness between this pixel's knot and the next, and whether the pixel may be on the slope between them.
            var before = 0.0; var rise = 0.0; var slope = false
            for (x in out.indices) {
                val place = start + at[x] / space
                if (!known || whole(place) != knot) {
                    knot = whole(place); known = true
                    if (fine) level = share * (roll(knots[i], knot) * 2 - 1) * gain[i]
                    else {
                        before = knotted(knots[i], knot)
                        rise = knotted(knots[i], knot + 1) - before
                        level = share * (lift[i] + (before + rise) * gain[i])
                        slope = true
                    }
                }
                if (slope) {
                    val along = (place - knot) * space / 2
                    if (along < 1) {
                        out[x] += share * (lift[i] + (before + rise * along) * gain[i])
                        continue
                    }
                    slope = false
                }
                out[x] += level
            }
        }
    }

    /** The lanes that run down, with each pixel's first of them and its share on each it lies over. */
    private class Warp(val lanes: Lanes, left: Int, w: Int) {
        val first = IntArray(w) { -1 }
        val shares = DoubleArray(w * lanes.taps)

        init {
            for (x in 0 until w) lanes.under(left + x) { i, share ->
                if (first[x] < 0) first[x] = i
                shares[x * lanes.taps + i - first[x]] = share
            }
        }
    }

    /** Fine linen woven from a seed: threads down and across, each lighter and darker along its length, and the fibers they are spun from. A pixel is the mean of the cloth under it. */
    fun linen(area: Area): (Int) -> Row {
        val left = area.left; val w = area.w; val scale = area.scale
        val down = listOf(false, true).map { fine -> Warp(Lanes(if (fine) 83 else 81, if (fine) 0.25 else 0.5, fine, left, left + w - 1, scale), left, w) }
        val across = listOf(false, true).map { fine -> Lanes(if (fine) 84 else 82, if (fine) 0.25 else 0.5, fine, area.top, area.top + area.h - 1, scale) }
        // How high a thread stands: round, once there are pixels enough to show it.
        val round = 0.16 * smooth(scale, 4.0, 8.0)
        fun high(at: Double): Double {
            val d = at - floor(at) - 0.5
            return round * (1 - 4 * d * d)
        }
        // The middle of each pixel of a row, in dp.
        val middles = DoubleArray(w) { (left + it + 0.5) / scale }
        return { line ->
            val y = (line + 0.5) / scale
            val light = DoubleArray(w)
            for (way in down) {
                val all = way.lanes.lights(y); val taps = way.lanes.taps
                for (x in 0 until w) for (k in 0 until taps) light[x] += way.shares[x * taps + k] * all[way.first[x] + k]
            }
            for (way in across) way.under(line) { i, share -> way.add(i, share, middles, light) }
            val up = high(y * 2)
            Row(DoubleArray(w) { LINEN_HEIGHT * light[it] + if (round > 0) high(middles[it] * 2) + up else 0.0 }, DoubleArray(w) { LINEN_SHEEN * light[it] })
        }
    }
}
