package com.artifact.wallpaper.core

import java.util.stream.IntStream
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * Softens the photo seen through a texture ([WallpaperTexture.behind]), as
 * `web/src/core/blur.ts` does; `web/test/glass.json` holds the two to the
 * same pictures.
 */
internal object WallpaperBlur {
    /** A photo, [w] by [h], with one pixel for each [shrunk] by [shrunk] of the one it was made from. */
    class Soft(val px: ByteArray, val w: Int, val h: Int, val shrunk: Int)

    /**
     * The least a blur is, in the pixels it is done at. One wider is done at
     * fewer pixels, which none can see and which are quicker to bend.
     */
    private const val LEAST = 0.9

    /**
     * [photo], [w] by [h], blurred by [across] and [down], each a Gaussian's
     * standard deviation in its pixels. Past its edges it turns back.
     */
    fun soften(photo: ByteArray, w: Int, h: Int, across: Double, down: Double, stopped: () -> Boolean = ColorWallpaper.NEVER): Soft {
        val k = floor(min(across, down) / LEAST).toInt().coerceAtLeast(1)
        val small = if (k > 1) shrink(photo, w, h, k, stopped) else Soft(photo, w, h, 1)
        // Taking the mean of k pixels and reading between the results blur it a little already.
        fun left(s: Double) = max(s * s - (k * k - 1) / 4.0, 0.0) / (k * k)
        val turned = lines(small.px, small.w, small.h, left(across), stopped)
        return Soft(lines(turned, small.h, small.w, left(down), stopped), small.w, small.h, k)
    }

    /** The mean of each [k] by [k] pixels, or of those there are at the far edges. */
    private fun shrink(photo: ByteArray, w: Int, h: Int, k: Int, stopped: () -> Boolean): Soft {
        val sw = (w + k - 1) / k; val sh = (h + k - 1) / k
        val px = ByteArray(sw * sh * 4)
        IntStream.range(0, sh).parallel().forEach { y ->
            if (stopped()) return@forEach
            val to = min((y + 1) * k, h)
            for (x in 0 until sw) {
                val end = min((x + 1) * k, w)
                var r = 0; var g = 0; var b = 0
                for (j in y * k until to) {
                    var p = (j * w + x * k) * 4
                    for (i in x * k until end) {
                        r += photo[p].toInt() and 0xFF; g += photo[p + 1].toInt() and 0xFF; b += photo[p + 2].toInt() and 0xFF
                        p += 4
                    }
                }
                val count = ((to - y * k) * (end - x * k)).toDouble()
                val o = (y * sw + x) * 4
                px[o] = Math.rint(r / count).toInt().toByte(); px[o + 1] = Math.rint(g / count).toInt().toByte(); px[o + 2] = Math.rint(b / count).toInt().toByte()
                px[o + 3] = -1
            }
        }
        ColorWallpaper.check(stopped)
        return Soft(px, sw, sh, k)
    }

    /**
     * Each line blurred by three boxes, together near a Gaussian of
     * [variance]. The picture comes out turned, its lines as columns, so
     * doing it twice blurs both ways.
     */
    private fun lines(px: ByteArray, w: Int, h: Int, variance: Double, stopped: () -> Boolean): ByteArray {
        val out = ByteArray(w * h * 4)
        val v = variance / 3
        // Each box is whole for r pixels either side, and the next one out counts for a part, so any width can be had.
        val r = floor((sqrt(1 + 12 * v) - 1) / 2).toInt()
        val part = (2 * r + 1) * (v - r * (r + 1) / 3.0) / (2 * ((r + 1) * (r + 1) - v))
        val share = 1 / (2 * r + 1 + 2 * part)
        val step = r + 1
        val long = w + 6 * step
        // Where on the line each place is, turning back at its ends.
        val from = IntArray(long) { val at = Math.floorMod(it - 3 * step, 2 * w); (if (at < w) at else 2 * w - 1 - at) * 4 }
        // A few lines at a time, which share their room and are written side by side.
        val bands = (h + BAND - 1) / BAND
        IntStream.range(0, bands).parallel().forEach { band ->
            if (stopped()) return@forEach
            var a = DoubleArray(long); var b = DoubleArray(long)
            for (y in band * BAND until min((band + 1) * BAND, h)) for (c in 0..3) {
                if (c == 3) {
                    for (x in 0 until w) out[(x * h + y) * 4 + 3] = -1
                    continue
                }
                val line = y * w * 4 + c
                for (i in 0 until long) a[i] = (px[line + from[i]].toInt() and 0xFF).toDouble()
                for (pass in 1..3) {
                    val first = pass * step
                    var sum = 0.0
                    for (i in first - r until first + r) sum += a[i]
                    for (i in first until long - first) {
                        sum += a[i + r]
                        b[i] = (sum + part * (a[i - step] + a[i + step])) * share
                        sum -= a[i - r]
                    }
                    val t = a; a = b; b = t
                }
                for (x in 0 until w) out[(x * h + y) * 4 + c] = Math.rint(a[x + 3 * step]).toInt().coerceIn(0, 255).toByte()
            }
        }
        ColorWallpaper.check(stopped)
        return out
    }

    private const val BAND = 16
}
