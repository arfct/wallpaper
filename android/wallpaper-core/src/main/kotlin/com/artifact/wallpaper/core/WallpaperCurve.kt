package com.artifact.wallpaper.core

import java.util.stream.IntStream
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.asin
import kotlin.math.atan
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * The sheet the wallpaper is on, bent into part of a cylinder or a ball and
 * seen from straight in front. Its texture or photo bends with it, and the
 * gradient, which is the light on it, stays on the screen.
 *
 * A bulge's middle is at the screen and its edges fall away, and the pattern
 * closes up toward them. A hollow's edges are at the screen and its middle is
 * further off, so the pattern is smallest there. Bent all the way, either is
 * at a right angle to the screen where it ends.
 *
 * A port of the web's `curve.ts`; `web/test/curve.json` holds the two to the
 * same pictures.
 */
object WallpaperCurve {
    /** Bent from top to bottom, from side to side, every way as a ball, or both ways at once as a pillow, whose lines stay straight. [key] is what a wallpaper is kept with. */
    enum class Axis(val key: String, val label: String) {
        Vertical("vertical", "Vertical"),
        Horizontal("horizontal", "Horizontal"),
        Spherical("spherical", "Spherical"),
        Pillow("pillow", "Pillow"),
    }

    const val AMOUNT_MIN = -1.0
    const val AMOUNT_MAX = 1.0

    /** Bent along [axis] by [amount], from -1, hollow, to 1, bulging. */
    data class Curve(val axis: Axis, val amount: Double = 0.5)

    /**
     * How far away the sheet is seen from, in halves of the screen along the
     * bend. A hollow is near, so that its middle recedes. A bulge is seen from
     * too far to matter, or its edges would be hidden before they reached a
     * right angle, but its lines along the bend still bow as from [FAR].
     */
    private const val NEAR = 1.0
    private const val FAR = 3.0

    /** The most pixels a photo is scaled up to for a bend. */
    private const val PHOTO_AREA = 16e6

    /**
     * A curve's cylinder or ball, in halves of the screen along the bend.
     * [way] is 1 for a bulge and -1 for a hollow, [eye] one over how far away
     * it is seen from, [bow] the same for how the lines along the bend bow,
     * and [level] the cosine of the sheet's turn where it is at the screen.
     */
    class Bend internal constructor(val axis: Axis, val way: Double, val radius: Double, val eye: Double, val bow: Double, val level: Double, turn: Double) {
        /** The most of the sheet that shows, in halves of the screen: a photo is scaled by it to reach the edges. */
        val zoom: Double = DoubleArray(3).let { met ->
            // A cylinder's own lines show the most where they are furthest off.
            fun wide(p: Double) = met.also { meets(p, it) }[1]
            max(radius * turn, if (axis == Axis.Spherical || axis == Axis.Pillow) 1.0 else max(wide(0.0), wide(1.0)))
        }

        /**
         * Where a line of the screen [p] along the bend, -1 to 1, meets the
         * sheet: [out] is how far along the sheet that is, how much wider the
         * sheet's own lines are there, and its lean.
         */
        fun meets(p: Double, out: DoubleArray) {
            val a = way * p * eye
            val turn = asin(((p / radius + a * level) / sqrt(1 + a * a)).coerceIn(-1.0, 1.0)) - atan(a)
            out[0] = radius * turn
            out[1] = 1 + way * radius * (level - cos(turn)) * bow
            out[2] = way * sin(turn)
        }
    }

    /** [curve]'s bend, or null where it is as good as flat. */
    fun bend(curve: Curve?): Bend? {
        if (curve == null || abs(curve.amount) < 0.005) return null
        val way = if (curve.amount < 0) -1.0 else 1.0
        val turn = min(abs(curve.amount), 1.0) * PI / 2
        val eye = if (way > 0) 0.0 else 1 / NEAR
        val level = if (way > 0) 1.0 else cos(turn)
        // The radius that puts that turn at the screen's edge.
        val radius = 1 / (sin(turn) - way * (level - cos(turn)) * eye)
        return Bend(curve.axis, way, radius, eye, 1 / (if (way > 0) FAR else NEAR), level, turn)
    }

    /** The pixels of the sheet that show, across and down, in a picture [w] by [h]. */
    fun shows(curve: Curve?, w: Int, h: Int): Pair<Double, Double> {
        val bend = bend(curve) ?: return w.toDouble() to h.toDouble()
        if (bend.axis == Axis.Spherical || bend.axis == Axis.Pillow) return w * bend.zoom to h * bend.zoom
        val middle = DoubleArray(3); val end = DoubleArray(3)
        bend.meets(0.0, middle); bend.meets(1.0, end)
        val wide = max(middle[1], end[1])
        return if (bend.axis == Axis.Vertical) w * wide to h * end[0] else w * end[0] to h * wide
    }

    /**
     * Finds the spot at a place on a picture, in pixels from its corner: four
     * numbers, the place on the sheet in pixels from its middle, across and
     * down, and its lean there.
     */
    internal fun interface Finder {
        fun spot(x: Double, y: Double, out: DoubleArray)
    }

    /** The pieces a ball's bend is kept in. */
    private const val PIECES = 2048

    /** [curve]'s sheet over a picture [w] by [h], or null for a flat one. */
    internal fun sheet(curve: Curve?, w: Int, h: Int): Sheet? = bend(curve)?.let { Sheet(it, w, h) }

    /** The sheet over a picture [w] by [h]. Rows are drawn on every core, and each takes a [finder] of its own. */
    internal class Sheet(private val bend: Bend, private val w: Int, private val h: Int) {
        // A ball's growth and lean by how far in from the edge a place is, as a circle's height: even there the bend is smooth in it.
        private val grow = DoubleArray(if (bend.axis == Axis.Spherical) PIECES + 2 else 0)
        private val tilt = DoubleArray(grow.size)

        init {
            val met = DoubleArray(3)
            if (grow.isNotEmpty()) for (i in 0..PIECES) {
                val r = max(sqrt(1 - (i.toDouble() / PIECES).let { it * it }), 1e-4)
                bend.meets(r, met)
                grow[i] = met[0] / r; tilt[i] = met[2] / r
            }
        }

        /** The last few lines met, which the pixels of a row, or two side by side, share. */
        private inner class Lines {
            private val places = DoubleArray(KEPT) { Double.NaN }
            private val met = Array(KEPT) { DoubleArray(3) }
            private var next = 0

            fun at(p: Double): DoubleArray {
                for (i in 0 until KEPT) if (places[i] == p) return met[i]
                val i = next
                next = (i + 1) % KEPT
                places[i] = p
                return met[i].also { bend.meets(p, it) }
            }
        }

        fun finder(): Finder {
            val halfW = w / 2.0; val halfH = h / 2.0
            return when (bend.axis) {
                Axis.Vertical -> Lines().let { lines ->
                    Finder { x, y, out ->
                        val m = lines.at(y / halfH - 1)
                        out[0] = (x - halfW) * m[1]; out[1] = m[0] * halfH
                        out[2] = 0.0; out[3] = m[2]
                    }
                }
                Axis.Horizontal -> Lines().let { lines ->
                    Finder { x, y, out ->
                        val m = lines.at(x / halfW - 1)
                        out[0] = m[0] * halfW; out[1] = (y - halfH) * m[1]
                        out[2] = m[2]; out[3] = 0.0
                    }
                }
                Axis.Pillow -> {
                    val across = Lines(); val down = Lines()
                    Finder { x, y, out ->
                        val u = across.at(x / halfW - 1); val v = down.at(y / halfH - 1)
                        val leanX = u[2]; val leanY = v[2]
                        // The two slopes together, as one lean.
                        val both = sqrt(max(1 - leanX * leanY * leanX * leanY, 1e-9))
                        out[0] = u[0] * halfW; out[1] = v[0] * halfH
                        out[2] = leanX * sqrt(max(1 - leanY * leanY, 0.0)) / both; out[3] = leanY * sqrt(max(1 - leanX * leanX, 0.0)) / both
                    }
                }
                Axis.Spherical -> Finder { x, y, out ->
                    val u = (x / halfW - 1).coerceIn(-1.0, 1.0); val v = (y / halfH - 1).coerceIn(-1.0, 1.0)
                    // The screen's square is drawn out to a circle, whose rim is all four edges.
                    val c = sqrt((1 - u * u) * (1 - v * v)) * PIECES
                    val i = c.toInt()
                    val g = grow[i] + (grow[i + 1] - grow[i]) * (c - i)
                    val l = tilt[i] + (tilt[i + 1] - tilt[i]) * (c - i)
                    out[0] = u * g * halfW; out[1] = v * g * halfH
                    out[2] = l * u * sqrt(1 - v * v / 2); out[3] = l * v * sqrt(1 - u * u / 2)
                }
            }
        }

        private companion object {
            const val KEPT = 8
        }
    }

    /** A pixel's most reads each way, where the pattern closes up. */
    private const val TAPS = 64.0

    /**
     * Reads a picture [w] by [h] at a screen's pixel on what [on] finds: the
     * mean over the part of the sheet that pixel holds. [midX] and [midY] are
     * the picture's place at the sheet's middle, and [scale] its pixels to the
     * sheet's. It [wraps], or turns back at its edges.
     */
    internal class Reader(val on: Finder, val w: Int, val h: Int, val midX: Double, val midY: Double, val scale: Double, private val wraps: Boolean) {
        val a = DoubleArray(4)
        val b = DoubleArray(4)
        val side = DoubleArray(2)
        var nextX = -1
        var nextY = -1

        /** How many reads the sheet between [a] and [b] takes. */
        fun reads(): Int {
            val dx = b[0] - a[0]; val dy = b[1] - a[1]
            return ceil(sqrt(dx * dx + dy * dy) * scale - 0.01).coerceIn(1.0, TAPS).toInt()
        }

        fun inside(i: Int, size: Int): Int {
            if (i in 0 until size) return i
            if (wraps) return Math.floorMod(i, size)
            val turn = Math.floorMod(i, 2 * size)
            return if (turn < size) turn else 2 * size - 1 - turn
        }

        /** The mean of three numbers at pixel [x], [y], into [out]. [value] gives the picture's number [k] of the pixel at an index, row by row. */
        inline fun read(x: Int, y: Int, out: DoubleArray, value: (at: Int, k: Int) -> Float) {
            // The last pixel's right side is this one's left.
            if (x == nextX && y == nextY) { a[0] = side[0]; a[1] = side[1] } else on.spot(x.toDouble(), y + 0.5, a)
            on.spot(x + 1.0, y + 0.5, b)
            val across = reads()
            side[0] = b[0]; side[1] = b[1]; nextX = x + 1; nextY = y
            on.spot(x + 0.5, y.toDouble(), a); on.spot(x + 0.5, y + 1.0, b)
            val down = reads()
            out[0] = 0.0; out[1] = 0.0; out[2] = 0.0
            val share = 1.0 / (across * down)
            for (j in 0 until down) for (i in 0 until across) {
                on.spot(x + (i + 0.5) / across, y + (j + 0.5) / down, a)
                val px = midX + a[0] * scale - 0.5; val py = midY + a[1] * scale - 0.5
                val x0 = floor(px).toInt(); val y0 = floor(py).toInt()
                val fx = px - x0; val fy = py - y0
                val l = inside(x0, w); val r = inside(x0 + 1, w)
                val t = inside(y0, h) * w; val d = inside(y0 + 1, h) * w
                for (k in 0..2) {
                    val top = value(t + l, k) * (1 - fx) + value(t + r, k) * fx
                    val bottom = value(d + l, k) * (1 - fx) + value(d + r, k) * fx
                    out[k] += (top * (1 - fy) + bottom * fy) * share
                }
            }
        }
    }

    /** The pixels a photo is needed at, to show [curve] in a picture [w] by [h]. */
    fun needs(curve: Curve?, w: Int, h: Int): Pair<Int, Int> {
        val most = max(sqrt(PHOTO_AREA / (w.toDouble() * h)), 1.0)
        val zoom = min(bend(curve)?.zoom ?: 1.0, most)
        return ceil(w * zoom).toInt() to ceil(h * zoom).toInt()
    }

    /**
     * [photo], [pw] by [ph] and the shape of a picture [w] by [h], laid on
     * [curve]'s sheet. [through] finds each row's spots in the sheet's place,
     * for a photo seen through something, and [soft] is the photo once
     * blurred, to read in its place.
     */
    internal fun lay(photo: ByteArray, pw: Int, ph: Int, curve: Curve?, w: Int, h: Int, stopped: () -> Boolean = ColorWallpaper.NEVER, soft: WallpaperBlur.Soft? = null, through: (() -> Finder)?): ByteArray {
        val finder = through ?: sheet(curve, w, h)?.let { it::finder } ?: if (pw == w && ph == h) return photo else ({ Finder { x, y, out -> out[0] = x - w / 2.0; out[1] = y - h / 2.0 } })
        val (from, fw, fh) = if (soft != null) Triple(soft.px, soft.w, soft.h) else Triple(photo, pw, ph)
        val shrunk = soft?.shrunk ?: 1
        val scale = pw / (w * (bend(curve)?.zoom ?: 1.0)) / shrunk
        val out = ByteArray(w * h * 4)
        IntStream.range(0, h).parallel().forEach { y ->
            if (stopped()) return@forEach
            val reader = Reader(finder(), fw, fh, pw / 2.0 / shrunk, ph / 2.0 / shrunk, scale, wraps = false)
            val v = DoubleArray(3)
            var p = y * w * 4
            for (x in 0 until w) {
                reader.read(x, y, v) { at, k -> (from[at * 4 + k].toInt() and 0xFF).toFloat() }
                for (k in 0..2) out[p + k] = Math.rint(v[k]).toInt().toByte()
                out[p + 3] = -1
                p += 4
            }
        }
        ColorWallpaper.check(stopped)
        return out
    }
}
