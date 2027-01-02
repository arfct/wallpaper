package com.artifact.wallpaper.core

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.round
import kotlin.math.sin

/**
 * What part of a photo shows: the place on it at the middle of the picture,
 * [x] and [y] from 0 to 1 across and down, how many times larger it is than it
 * need be to cover, its [zoom], and how far it is turned, its [turn], in degrees
 * clockwise over -180 to 180. A port of `web/src/core/place.ts`, and
 * `web/test/place.json` holds the two together.
 */
data class PhotoPlace(val x: Double = 0.5, val y: Double = 0.5, val zoom: Double = 1.0, val turn: Double = 0.0) {
    /** The cosine and sine of the turn, exact at quarter turns. */
    internal val bearing: Pair<Double, Double>
        get() = when (turn) {
            0.0 -> 1.0 to 0.0
            90.0 -> 0.0 to 1.0
            180.0, -180.0 -> -1.0 to 0.0
            -90.0 -> 0.0 to -1.0
            else -> (turn * PI / 180).let { cos(it) to sin(it) }
        }

    /** What is [px] across and [py] down the picture, as it lies along the photo's own sides. */
    private fun along(px: Double, py: Double): Pair<Double, Double> = bearing.let { (cos, sin) -> cos * px + sin * py to cos * py - sin * px }

    /** How much of the turned photo a picture [across] by [down] takes, along the photo's own sides. */
    private fun taken(across: Double, down: Double): Pair<Double, Double> = bearing.let { (c, s) -> abs(c) * across + abs(s) * down to abs(s) * across + abs(c) * down }

    /** The pixels a photo needs for a picture [across] by [down] to be sharp. */
    fun needs(across: Int, down: Int): Pair<Int, Int> = taken(across.toDouble(), down.toDouble()).let { (w, h) -> ceil(w * zoom).toInt() to ceil(h * zoom).toInt() }

    /** The scale at which a photo [w] by [h] covers a picture [across] by [down]. */
    fun scale(w: Double, h: Double, across: Double, down: Double): Double = taken(across, down).let { (tw, th) -> max(tw / w, th / h) * zoom }

    /** The nearest place at which a photo [w] by [h] covers a picture [across] by [down]. */
    fun fitted(w: Double, h: Double, across: Double, down: Double): PhotoPlace {
        val near = copy(zoom = zoom.coerceIn(ZOOM_MIN, ZOOM_MAX))
        val scale = near.scale(w, h, across, down)
        val (tw, th) = taken(across, down)
        val sides = min(tw / (w * scale), 1.0) / 2; val ends = min(th / (h * scale), 1.0) / 2
        return near.copy(x = x.coerceIn(sides, 1 - sides), y = y.coerceIn(ends, 1 - ends))
    }

    /** The place after a drag of [dx], [dy] over that picture, which the photo follows. */
    fun moved(dx: Double, dy: Double, w: Double, h: Double, across: Double, down: Double): PhotoPlace {
        val scale = scale(w, h, across, down)
        val (ax, ay) = along(dx, dy)
        return copy(x = x - ax / (w * scale), y = y - ay / (h * scale)).fitted(w, h, across, down)
    }

    /** The photo [times] as large and turned [by] degrees, with what is [px], [py] from the picture's middle kept there. It is no smaller than covers, so a turn can make it larger. */
    fun pinched(times: Double, by: Double, px: Double, py: Double, w: Double, h: Double, across: Double, down: Double): PhotoPlace {
        val whole = copy(zoom = 1.0, turn = if (by == 0.0) turn else level(turn + by))
        val was = scale(w, h, across, down)
        val next = whole.copy(zoom = (was * times / whole.scale(w, h, across, down)).coerceIn(ZOOM_MIN, ZOOM_MAX))
        val now = next.scale(w, h, across, down)
        val (fx, fy) = along(px, py); val (tx, ty) = next.along(px, py)
        return next.copy(x = x + fx / (w * was) - tx / (w * now), y = y + fy / (h * was) - ty / (h * now)).fitted(w, h, across, down)
    }

    /** The place as it is kept: three numbers, and its turn if it has one. */
    fun write(): String = "%.5f %.5f %.4f".format(java.util.Locale.ROOT, x, y, zoom) + if (turn == 0.0) "" else " %.2f".format(java.util.Locale.ROOT, turn)

    companion object {
        const val ZOOM_MIN = 1.0
        const val ZOOM_MAX = 3.0

        /** How near upright or a quarter turn a pinch is held there, in degrees. */
        private const val LEVEL = 4.0

        /** [turn] within half a turn either way. */
        internal fun around(turn: Double): Double = ((turn % 360 + 360) % 360).let { if (it > 180) it - 360 else it }

        /** [turn], or the quarter turn it is near. */
        private fun level(turn: Double): Double = (round(turn / 90) * 90).let { around(if (abs(turn - it) <= LEVEL) it else turn) }

        /** The place [text] keeps; null when it isn't one. */
        fun read(text: String): PhotoPlace? {
            val n = text.trim().split(" ").map { it.toDoubleOrNull()?.takeIf(Double::isFinite) ?: return null }
            if (n.size !in 3..4) return null
            return PhotoPlace(n[0].coerceIn(0.0, 1.0), n[1].coerceIn(0.0, 1.0), n[2].coerceIn(ZOOM_MIN, ZOOM_MAX), around(n.getOrElse(3) { 0.0 }))
        }
    }
}
