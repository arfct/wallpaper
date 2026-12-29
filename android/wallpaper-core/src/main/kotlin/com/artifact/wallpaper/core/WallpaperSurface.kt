package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.WallpaperTexture.Kind
import java.util.stream.IntStream
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Draws a texture's surface at any scale, from shapes: outlines, threads,
 * bowls and bubbles, all measured in dp. So a larger one has sharper
 * edges and not larger pixels.
 *
 * Apple's `WallpaperSurface.swift` is a port of this; the two draw the
 * same numbers, so a change to one is made to both.
 */
internal object WallpaperSurface {
    /**
     * One row of a surface: for each pixel its [height] in dp and how much it
     * catches the light itself, its [sheen]. A pixel takes its light from the
     * way its slope faces. One that shows light from elsewhere, as glass bends
     * it or metal throws it back, adds that way as its [aim].
     */
    class Row(val height: DoubleArray, val sheen: DoubleArray, val aim: Aim? = null)

    /** The way each pixel's light comes from besides its slope's, across and down, each -1 to 1. */
    class Aim(w: Int) {
        val x = DoubleArray(w)
        val y = DoubleArray(w)
    }

    /** The pixels a dp that every surface is drawn at, at least; a smaller picture is their mean. */
    private const val LEAST = 2.5

    /** [kind]'s tile, [w] pixels wide, unless it is [stopped] between its bands. */
    fun tile(kind: Kind, w: Int, stopped: () -> Boolean = ColorWallpaper.NEVER): WallpaperTexture.Tile {
        val h = (w * kind.down / kind.across).roundToInt().coerceAtLeast(1)
        val k = ceil(LEAST * kind.across / w).toInt().coerceAtLeast(1)
        val fw = w * k; val fh = h * k
        val sx = fw / kind.across; val sy = fh / kind.down
        val draw = surface(kind, fw, sx)
        val out = FloatArray(w * h * 3)
        // Each band draws the rows above and below its own again.
        val bands = min(h, 32)
        IntStream.range(0, bands).parallel().forEach { band ->
            if (stopped()) return@forEach
            val from = band * h / bands; val to = (band + 1) * h / bands
            fun row(y: Int) = draw((Math.floorMod(y, fh) + 0.5) / sy)
            var above = row(from * k - 1); var here = row(from * k)
            for (y in from * k until to * k) {
                val below = row(y + 1)
                for (x in 0 until fw) {
                    val left = here.height[if (x == 0) fw - 1 else x - 1]; val right = here.height[if (x == fw - 1) 0 else x + 1]
                    val nx = (left - right) / 2 * sx / kind.slope; val ny = (above.height[x] - below.height[x]) / 2 * sy / kind.slope
                    // Steeper than the scale bends over, not clipped, so an edge keeps its direction.
                    val bend = 1 / sqrt(1 + nx * nx + ny * ny)
                    val i = (y / k * w + x / k) * 3
                    val ax = nx * bend + (here.aim?.x?.get(x) ?: 0.0); val ay = ny * bend + (here.aim?.y?.get(x) ?: 0.0)
                    // No pixel leans further than all the way.
                    val most = max(sqrt(ax * ax + ay * ay), 1.0)
                    out[i] += (ax / most).toFloat()
                    out[i + 1] += (ay / most).toFloat()
                    out[i + 2] += here.sheen[x].coerceIn(-1.0, 1.0).toFloat()
                }
                above = here; here = below
            }
            val mean = 1f / (k * k)
            for (i in from * w * 3 until to * w * 3) out[i] *= mean
        }
        ColorWallpaper.check(stopped)
        return WallpaperTexture.Tile(w, h, out)
    }

    /** [kind]'s rows, [w] pixels wide at [scale] pixels a dp, by their place down the tile in dp. */
    private fun surface(kind: Kind, w: Int, scale: Double): (Double) -> Row = when (kind) {
        Kind.Damask -> damask(w, scale)
        Kind.Linen -> linen(w, scale)
        Kind.Herringbone -> herringbone(w, scale)
        Kind.Reeded -> reeded(w, scale)
        Kind.Seeded -> seeded(w, scale)
        Kind.Plaster -> plaster(w, scale)
        Kind.Hammered -> hammered(w, scale)
        Kind.Mosaic -> mosaic(w, scale)
    }

    // Parts

    /** A number from 0 up to 1, the [n]th of [seed]'s, the same on every platform. */
    fun roll(seed: Int, n: Int): Double {
        var v = (n * 0x9E3779B9.toInt()) xor (seed * 0x85EBCA6B.toInt())
        v = (v xor (v ushr 16)) * 0x7FEB352D
        v = (v xor (v ushr 15)) * 0x846CA68B.toInt()
        return ((v xor (v ushr 16)).toLong() and 0xFFFFFFFFL) / 4294967296.0
    }

    fun smooth(v: Double, from: Double, to: Double): Double {
        val t = ((v - from) / (to - from)).coerceIn(0.0, 1.0)
        return t * t * (3 - 2 * t)
    }

    /** What four knots, the second and third around a place [f] of the way between them, come to there. */
    private fun knot(a: Double, b: Double, c: Double, d: Double, f: Double): Double {
        val g = 1 - f
        val near = a * (g * g * g / 6) + b * ((4 - 6 * f * f + 3 * f * f * f) / 6)
        return near + c * ((4 - 6 * g * g + 3 * g * g * g) / 6) + d * (f * f * f / 6)
    }

    /** Smooth noise over the tile, about -2 to 2, from [n] by [m] knots, wrapping at its edges. */
    private class Noise(seed: Int, private val n: Int, private val m: Int) {
        private val knots = DoubleArray(n * m) { (roll(seed, it) * 2 - 1) * 3.6 }

        /** The row [v] of the way down, 0 to 1, as [n] knots to go across. */
        fun row(v: Double): DoubleArray {
            val at = v * m; val i = floor(at).toInt()
            fun line(j: Int) = (j + m) % m * n
            val a = line(i - 1); val b = line(i); val c = line(i + 1); val d = line(i + 2)
            return DoubleArray(n) { knot(knots[a + it], knots[b + it], knots[c + it], knots[d + it], at - i) }
        }
    }

    /** [knots], wrapping, [u] of the way along, 0 to 1. */
    private fun along(knots: DoubleArray, u: Double): Double {
        val n = knots.size; val at = u * n; val i = floor(at).toInt()
        return knot(knots[(i + n - 1) % n], knots[(i + n) % n], knots[(i + 1) % n], knots[(i + 2) % n], at - i)
    }

    /** Calls [body] with each pixel of a row [w] wide whose middle is within [reach] of [x] dp across, the tile wrapping, and how far right of [x] it is. */
    private inline fun near(x: Double, reach: Double, w: Int, scale: Double, body: (Int, Double) -> Unit) {
        val from = ceil((x - reach) * scale - 0.5).toInt(); val to = floor((x + reach) * scale - 0.5).toInt()
        for (i in from..to) body(Math.floorMod(i, w), (i + 0.5) / scale - x)
    }

    /** [y] from [center] the short way round a tile [down] high. */
    private fun apart(y: Double, center: Double, down: Double): Double {
        val d = y - center
        return d - Math.rint(d / down) * down
    }

    private fun lines(name: String): List<String> =
        checkNotNull(WallpaperSurface::class.java.getResourceAsStream("/com/artifact/wallpaper/core/textures/$name")) { "no $name" }.bufferedReader().use { it.readLines() }

    // The surfaces

    /** The figure's outlines, as straight pieces four numbers each, in dp. Half of them are in the file: the rest are half a tile across and down. */
    private val figure: DoubleArray by lazy {
        val unit = Kind.Damask.across / 200
        val out = ArrayList<Double>()
        for (line in lines("damask")) {
            val words = line.split(" ")
            var i = 0
            var x = 0.0; var y = 0.0; var startX = 0.0; var startY = 0.0
            fun number(at: Int) = words[at].toDouble() * unit
            fun go(toX: Double, toY: Double) { out += x; out += y; out += toX; out += toY; x = toX; y = toY }
            while (i < words.size) when (words[i]) {
                "M" -> { x = number(i + 1); y = number(i + 2); startX = x; startY = y; i += 3 }
                "L" -> { go(number(i + 1), number(i + 2)); i += 3 }
                "C" -> {
                    val ax = x; val ay = y; val x1 = number(i + 1); val y1 = number(i + 2); val x2 = number(i + 3); val y2 = number(i + 4); val bx = number(i + 5); val by = number(i + 6)
                    // As many pieces as keep each within a hundredth of a dp of the curve.
                    val bend = max(abs(ax - 2 * x1 + x2) + abs(ay - 2 * y1 + y2), abs(x1 - 2 * x2 + bx) + abs(y1 - 2 * y2 + by))
                    val pieces = ceil(sqrt(bend * 75)).toInt().coerceAtLeast(1)
                    for (p in 1..pieces) {
                        val t = p.toDouble() / pieces; val u = 1 - t
                        val a = u * u * u; val b = 3 * u * u * t; val c = 3 * u * t * t; val d = t * t * t
                        go(a * ax + b * x1 + c * x2 + d * bx, a * ay + b * y1 + c * y2 + d * by)
                    }
                    i += 7
                }
                else -> { if (x != startX || y != startY) go(startX, startY); i += 1 }
            }
        }
        out.toDoubleArray()
    }

    /** Raised like flock: a round shoulder to a level top, its pile darker than the satin ground. */
    private fun damask(w: Int, scale: Double): (Double) -> Row {
        val across = Kind.Damask.across; val down = Kind.Damask.down
        val figure = figure
        val reach = 4.5
        // The pieces that come near each of 64 bands of the tile, so a row looks at few.
        val bands = 64
        val near = List(bands) { ArrayList<DoubleArray>() }
        for (i in figure.indices step 4) for (half in 0..1) {
            val dx = half * across / 2; val dy = half * down / 2
            val ay = figure[i + 1] + dy; val by = figure[i + 3] + dy
            val from = floor((min(ay, by) - reach) / down * bands).toInt(); val to = floor((max(ay, by) + reach) / down * bands).toInt()
            for (band in from..to) {
                // Moved to the copy of the tile the band is in.
                val turn = Math.floorDiv(band, bands) * down
                near[Math.floorMod(band, bands)] += doubleArrayOf(figure[i] + dx, ay - turn, figure[i + 2] + dx, by - turn)
            }
        }
        return { y ->
            val far = DoubleArray(w) { reach * reach }
            val turns = IntArray(w + 1)
            var crossed = 0
            for ((ax, ay, bx, by) in near[min((y / down * bands).toInt(), bands - 1)]) {
                if ((ay <= y) != (by <= y)) {
                    // The outline crosses the row here: every pixel to the right is on its other side.
                    val x = ax + (bx - ax) * (y - ay) / (by - ay)
                    val first = ceil(x * scale - 0.5).toInt()
                    turns[Math.floorMod(first, w)] = turns[Math.floorMod(first, w)] xor 1
                    crossed += Math.floorDiv(first, w)
                }
                val gap = max(max(min(ay, by) - y, y - max(ay, by)), 0.0)
                if (gap >= reach) continue
                val dx = bx - ax; val dy = by - ay
                val long = dx * dx + dy * dy
                val side = sqrt(reach * reach - gap * gap)
                val middle = (ax + bx) / 2
                near(middle, abs(dx) / 2 + side, w, scale) { i, right ->
                    val px = middle + right - ax; val py = y - ay
                    val t = if (long > 0) ((px * dx + py * dy) / long).coerceIn(0.0, 1.0) else 0.0
                    val ex = px - t * dx; val ey = py - t * dy
                    val d = ex * ex + ey * ey
                    if (d < far[i]) far[i] = d
                }
            }
            val sheen = DoubleArray(w)
            // An outline that crosses in another copy of the tile turns this whole row over.
            var inside = crossed and 1
            for (i in 0 until w) {
                inside = inside xor turns[i]
                val d = if (inside == 1) sqrt(far[i]) else -sqrt(far[i])
                far[i] = 1.6 * (1 - exp(-max(d, 0.0) / 0.95)) + 0.32 * smooth(d, -0.45, 0.45)
                sheen[i] = 0.16 - 0.76 * (d * scale + 0.5).coerceIn(0.0, 1.0)
            }
            Row(far, sheen)
        }
    }

    /** Linen's threads, 250 down and then 250 across: how light each is, about -1 to 1, at 25 places along it. */
    private val threads: List<DoubleArray> by lazy { lines("linen").map { line -> line.chunked(2).map { (it.toInt(16) - 128) / 127.0 }.toDoubleArray() } }

    /** Fine linen, each thread lighter and darker along its length, the two ways laid over each other. */
    private fun linen(w: Int, scale: Double): (Double) -> Row {
        val across = Kind.Linen.across
        val threads = threads
        val n = threads.size / 2
        val pitch = across / n; val pixel = 1 / (scale * pitch)
        // A pixel at [at] threads lies on the thread before the nearest edge and the one after it, this share on the second.
        fun edge(at: Double) = floor(at + 0.5).toInt()
        fun share(at: Double) = ((at - edge(at)) / pixel + 0.5).coerceIn(0.0, 1.0)
        // How high a thread stands there: round, once there are pixels enough to show it.
        val round = 0.16 * smooth(scale, 4.0, 8.0)
        fun high(at: Double): Double {
            val d = at - floor(at) - 0.5
            return round * (1 - 4 * d * d)
        }
        return { y ->
            val row = Row(DoubleArray(w), DoubleArray(w))
            val warp = DoubleArray(n) { along(threads[it], y / across) }
            val edgeY = edge(y / pitch); val part = share(y / pitch)
            val above = threads[n + (edgeY - 1 + n) % n]; val below = threads[n + edgeY % n]
            val up = high(y / pitch)
            for (x in 0 until w) {
                val at = (x + 0.5) / scale
                val edgeX = edge(at / pitch)
                val left = warp[(edgeX - 1 + n) % n]; val right = warp[edgeX % n]
                val down = left + (right - left) * share(at / pitch)
                val first = along(above, at / across); val second = along(below, at / across)
                val light = down + first + (second - first) * part
                row.height[x] = 0.25 * light + high(at / pitch) + up
                row.sheen[x] = 1.4 * light
            }
            row
        }
    }

    /** Twill that turns every column: diagonal cords, mirrored, the columns half a cord apart so the chevrons' points break. */
    private fun herringbone(w: Int, scale: Double): (Double) -> Row {
        val column = 20.0; val pitch = 5.0
        return { y ->
            val row = Row(DoubleArray(w), DoubleArray(w))
            for (x in 0 until w) {
                val u = ((x + 0.5) / scale) % (2 * column)
                val first = u < column
                val way = if (first) u else 2 * column - u
                val c = cos(PI * (way + y + (if (first) 0.0 else pitch / 2)) / pitch)
                val cord = sqrt(c * c + 0.01)
                // Each cord is of strands, wound across it.
                val strand = cos(2 * PI * (way - y) / 2.5)
                // Each column dips to the seam between them.
                val seam = min(way, column - way)
                row.height[x] = 1.3 * sqrt(cord) + 0.07 * strand - 0.7 * (1 - smooth(seam, 0.0, 0.8))
                row.sheen[x] = if (first) 0.13 else -0.13
            }
            row
        }
    }

    /** Reeded glass: round ribs side by side with a narrow groove between. */
    private fun reeded(w: Int, scale: Double): (Double) -> Row {
        val pitch = 18.0
        val row = Row(DoubleArray(w) { x -> (((x + 0.5) / scale) % pitch / pitch * 2 - 1).let { 5.6 * sqrt(1 - 0.92 * it * it) } }, DoubleArray(w))
        return { row }
    }

    private class Bubble(val x: Double, val y: Double, val wide: Double, val tall: Double)

    private class Seeds(val count: Int, val least: Double, val most: Double, val round: Double, val thin: Double)

    /** Seeded glass: air bubbles drawn out along the sheet like seeds, the small ones still round. */
    private fun seeded(w: Int, scale: Double): (Double) -> Row {
        val across = Kind.Seeded.across; val down = Kind.Seeded.down
        val bubbles = ArrayList<Bubble>()
        var n = 0
        // The longest first, so the small ones fill in between: how many, half their length, and how many times as long as wide.
        for (seeds in listOf(Seeds(10, 7.0, 12.5, 2.3, 4.2), Seeds(44, 3.2, 6.5, 1.7, 4.4), Seeds(120, 1.4, 3.0, 1.3, 2.9), Seeds(330, 0.45, 1.1, 1.0, 1.5))) {
            var left = seeds.count
            while (left > 0) {
                val tall = seeds.least + (seeds.most - seeds.least) * roll(43, n) * roll(44, n)
                val bubble = Bubble(roll(41, n) * across, roll(42, n) * down, tall / (seeds.round + (seeds.thin - seeds.round) * roll(45, n)), tall)
                n++
                val clear = bubbles.all { other ->
                    val dx = apart(bubble.x, other.x, across) / (bubble.wide + other.wide + 1.2)
                    val dy = apart(bubble.y, other.y, down) / (bubble.tall + other.tall + 1.2)
                    dx * dx + dy * dy > 1
                }
                if (clear) { bubbles += bubble; left-- }
            }
        }
        val wave = Noise(46, 7, 7)
        return { y ->
            val knots = wave.row(y / down)
            val aim = Aim(w)
            val row = Row(DoubleArray(w) { 0.9 * along(knots, (it + 0.5) / scale / across) }, DoubleArray(w), aim)
            for (bubble in bubbles) {
                val v = apart(y, bubble.y, down) / bubble.tall
                if (abs(v) >= 1 + 1 / (bubble.tall * scale)) continue
                near(bubble.x, bubble.wide + 1 / scale, w, scale) { i, right ->
                    val u = right / bubble.wide
                    val r = sqrt(u * u + v * v)
                    val a = u / bubble.wide; val b = v / bubble.tall; val fall = sqrt(a * a + b * b)
                    if (fall > 0) {
                        // The rim turns light back like a mirror, wider on a large bubble. It gathers light from all round, so it is never quite dark.
                        val deep = (1 - r) * r / fall
                        val rim = 1 - smooth(deep, 0.25, 0.85 + 0.06 * bubble.wide)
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

    private class Stroke(val x: Double, val y: Double, val cosine: Double, val sine: Double, val long: Double, val wide: Double, val bend: Double, val base: Double, val reachX: Double, val reachY: Double)

    /** Trowelled plaster: broad overlapping strokes, each a plane with a lip, over fine grit. */
    private fun plaster(w: Int, scale: Double): (Double) -> Row {
        val across = Kind.Plaster.across
        val strokes = List(170) { i ->
            fun roll(k: Int) = roll(51, i * 7 + k)
            val turn = roll(2) * PI; val long = 31 + 47 * roll(3); val wide = 11.5 + 16.5 * roll(4); val bend = (roll(5) - 0.5) * 0.0062
            val c = cos(turn); val s = sin(turn); val slack = 8 + abs(bend) * long * long
            Stroke(
                roll(0) * across, roll(1) * across, c, s, long, wide, bend, (roll(6) - 0.5) * 0.94,
                min(abs(c) * long + abs(s) * wide + slack, across / 2), min(abs(s) * long + abs(c) * wide + slack, across / 2),
            )
        }
        val ground = Noise(52, 8, 8); val warpX = Noise(53, 15, 15); val warpY = Noise(54, 15, 15); val shine = Noise(55, 8, 8); val grit = Noise(56, 110, 110); val dust = Noise(57, 300, 300)
        val places = DoubleArray(w) { (it + 0.5) / scale / across }
        return { y ->
            val v0 = y / across
            val groundRow = ground.row(v0); val warpXRow = warpX.row(v0); val warpYRow = warpY.row(v0); val shineRow = shine.row(v0); val gritRow = grit.row(v0); val dustRow = dust.row(v0)
            val row = Row(DoubleArray(w) { 0.42 * along(groundRow, places[it]) }, DoubleArray(w) { 0.07 * along(shineRow, places[it]) })
            val warpAcross = DoubleArray(w) { 3.6 * along(warpXRow, places[it]) }; val warpDown = DoubleArray(w) { 3.6 * along(warpYRow, places[it]) }
            for (stroke in strokes) {
                val down = apart(y, stroke.y, across)
                if (abs(down) >= stroke.reachY) continue
                near(stroke.x, stroke.reachX, w, scale) { i, right ->
                    val dx = right + warpAcross[i]; val dy = down + right * right * stroke.bend + warpDown[i]
                    val v = (dy * stroke.cosine - dx * stroke.sine) / stroke.wide
                    val u = (dx * stroke.cosine + dy * stroke.sine) / stroke.long
                    if (abs(v) < 1 && abs(u) < 1) {
                        val away = u * u * sqrt(abs(u)) + v * v * sqrt(abs(v))
                        if (away < 1) {
                            val inside = smooth(1 - sqrt(away), 0.0, 0.45)
                            val blade = stroke.base + 0.78 * v + 0.31 * u + 0.26 * smooth(v, 0.4, 1.0)
                            row.height[i] += (blade - row.height[i]) * inside * 0.72
                        }
                    }
                }
            }
            for (i in 0 until w) row.height[i] += 0.055 * along(gritRow, places[i]) + 0.03 * along(dustRow, places[i])
            row
        }
    }

    private class Blow(val x: Double, val y: Double, val r: Double)

    /** Beaten metal: round blows, each a shallow bowl over the edges of those before it. */
    private fun hammered(w: Int, scale: Double): (Double) -> Row {
        val across = Kind.Hammered.across
        val count = 360
        val blows = ArrayList<Blow>()
        var n = 0
        while (blows.size < count) {
            // The widest first, so the small ones on top are whole.
            val blow = Blow(roll(61, n) * across, roll(62, n) * across, 22 - 9.0 * blows.size / count + 4 * (roll(63, n) - 0.5))
            n++
            val clear = blows.all { other ->
                val dx = apart(blow.x, other.x, across); val dy = apart(blow.y, other.y, across)
                dx * dx + dy * dy > 10.5 * 10.5
            }
            if (clear) blows += blow
        }
        return { y ->
            // Only slopes are drawn, as aims: heights would leave a cliff where one blow cuts another.
            val aim = Aim(w)
            for (blow in blows) {
                val r = blow.r
                val down = apart(y, blow.y, across)
                if (abs(down) >= r) continue
                near(blow.x, r, w, scale) { i, right ->
                    val cover = smooth(r - sqrt(right * right + down * down), 0.0, 3.0)
                    aim.x[i] += (-0.7 * right / r - aim.x[i]) * cover
                    aim.y[i] += (-0.7 * down / r - aim.y[i]) * cover
                }
            }
            Row(DoubleArray(w), DoubleArray(w), aim)
        }
    }

    /** The mosaic's shades, 64 by 64, a pair of hex digits each: 80 is the middle. */
    private val shades: DoubleArray by lazy { lines("mosaic").flatMap { it.chunked(2) }.map { (it.toInt(16) - 128) / 127.0 }.toDoubleArray() }

    /** Squares of 3 dp, each its own shade, with a dark line of 1 between. */
    private fun mosaic(w: Int, scale: Double): (Double) -> Row {
        val shades = shades
        return { y ->
            val row = Row(DoubleArray(w), DoubleArray(w))
            val j = (y / 4).toInt(); val v = y - j * 4
            val edgeY = min(v, 3 - v)
            for (x in 0 until w) {
                val at = (x + 0.5) / scale
                val i = (at / 4).toInt(); val u = at - i * 4
                val edge = min(min(u, 3 - u), edgeY)
                row.height[x] = 0.45 * smooth(edge, -0.3, 0.3)
                row.sheen[x] = -1 + (shades[j % 64 * 64 + i % 64] + 1) * (edge * scale + 0.5).coerceIn(0.0, 1.0)
            }
            row
        }
    }
}
