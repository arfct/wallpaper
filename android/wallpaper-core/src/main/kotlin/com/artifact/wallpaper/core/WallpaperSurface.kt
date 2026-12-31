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

    /**
     * [kind]'s surface, [w] by [h], unless it is [stopped] between its bands:
     * one tile that wraps, or as much as shows of one that never repeats, at
     * [scale] pixels a dp, the middle of the screen in its middle.
     */
    fun tile(kind: Kind, w: Int, h: Int, scale: Double, stopped: () -> Boolean = ColorWallpaper.NEVER): WallpaperTexture.Tile {
        val sheet = WallpaperScatter.sheet(kind)
        if (sheet != null) {
            val k = ceil(LEAST / scale).toInt().coerceAtLeast(1)
            val left = -(w / 2) * k; val top = -(h / 2) * k
            // A pixel more all round, for the slopes at its edges.
            val draw = sheet(WallpaperScatter.Area(left - 1, top - 1, w * k + 2, h * k + 2, scale * k))
            return normals(w, h, k, scale * k, scale * k, kind.slope, 1, stopped) { draw(top + it) }
        }
        val k = ceil(LEAST * kind.across / w).toInt().coerceAtLeast(1)
        val fh = h * k
        val sx = w * k / kind.across; val sy = fh / kind.down
        val draw = surface(kind, w * k, sx)
        return normals(w, h, k, sx, sy, kind.slope, 0, stopped) { draw((Math.floorMod(it, fh) + 0.5) / sy) }
    }

    /** The normals of a surface [w] by [h], each the mean of [k] by [k], from its rows, which have [pad] pixels more at each side or else wrap. */
    private fun normals(w: Int, h: Int, k: Int, sx: Double, sy: Double, slope: Double, pad: Int, stopped: () -> Boolean, row: (Int) -> Row): WallpaperTexture.Tile {
        val n = w * k + 2 * pad
        val out = FloatArray(w * h * 3)
        // Each band draws the rows above and below its own again.
        val bands = min(h, 32)
        IntStream.range(0, bands).parallel().forEach { band ->
            if (stopped()) return@forEach
            val from = band * h / bands; val to = (band + 1) * h / bands
            var above = row(from * k - 1); var here = row(from * k)
            for (y in from * k until to * k) {
                val below = row(y + 1)
                for (x in pad until n - pad) {
                    val left = here.height[if (x == 0) n - 1 else x - 1]; val right = here.height[if (x == n - 1) 0 else x + 1]
                    val nx = (left - right) / 2 * sx / slope; val ny = (above.height[x] - below.height[x]) / 2 * sy / slope
                    // Steeper than the scale bends over, not clipped, so an edge keeps its direction.
                    val bend = 1 / sqrt(1 + nx * nx + ny * ny)
                    val i = (y / k * w + (x - pad) / k) * 3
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
        Kind.Seeded, Kind.Plaster, Kind.Hammered, Kind.Mosaic -> error("$kind has no tile")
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

    /** The mosaic's shades, 64 by 64, a pair of hex digits each: 80 is the middle. */
    val shades: DoubleArray by lazy { lines("mosaic").flatMap { it.chunked(2) }.map { (it.toInt(16) - 128) / 127.0 }.toDoubleArray() }
}
