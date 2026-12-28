package com.artifact.wallpaper.core

import kotlin.math.max
import kotlin.math.min

/**
 * What part of a photo shows: the place on it at the middle of the picture,
 * [x] and [y] from 0 to 1 across and down, and how many times larger it is
 * than it need be to cover, its [zoom]. A port of the iPhone's
 * `WallpaperPicture.Place`.
 */
data class PhotoPlace(val x: Double = 0.5, val y: Double = 0.5, val zoom: Double = 1.0) {
    /** The scale at which a photo [w] by [h] covers a picture [across] by [down]. */
    fun scale(w: Double, h: Double, across: Double, down: Double): Double = max(across / w, down / h) * zoom

    /** The nearest place at which a photo [w] by [h] covers a picture [across] by [down]. */
    fun fitted(w: Double, h: Double, across: Double, down: Double): PhotoPlace {
        val near = copy(zoom = zoom.coerceIn(ZOOM_MIN, ZOOM_MAX))
        val scale = near.scale(w, h, across, down)
        val sides = min(across / (w * scale), 1.0) / 2; val ends = min(down / (h * scale), 1.0) / 2
        return near.copy(x = x.coerceIn(sides, 1 - sides), y = y.coerceIn(ends, 1 - ends))
    }

    /** The place after a drag of [dx], [dy] over that picture, which the photo follows. */
    fun moved(dx: Double, dy: Double, w: Double, h: Double, across: Double, down: Double): PhotoPlace {
        val scale = scale(w, h, across, down)
        return copy(x = x - dx / (w * scale), y = y - dy / (h * scale)).fitted(w, h, across, down)
    }

    /** The photo [times] as large, with what is [px], [py] from the picture's middle kept there. */
    fun zoomed(times: Double, px: Double, py: Double, w: Double, h: Double, across: Double, down: Double): PhotoPlace {
        val next = copy(zoom = (zoom * times).coerceIn(ZOOM_MIN, ZOOM_MAX))
        val was = scale(w, h, across, down); val now = next.scale(w, h, across, down)
        return next.copy(x = x + px / (w * was) - px / (w * now), y = y + py / (h * was) - py / (h * now)).fitted(w, h, across, down)
    }

    /** The place as it is kept, three numbers. */
    fun write(): String = "%.5f %.5f %.4f".format(java.util.Locale.ROOT, x, y, zoom)

    companion object {
        const val ZOOM_MIN = 1.0
        const val ZOOM_MAX = 3.0

        /** The place [text] keeps; null when it isn't one. */
        fun read(text: String): PhotoPlace? {
            val n = text.trim().split(" ").map { it.toDoubleOrNull()?.takeIf(Double::isFinite) ?: return null }
            if (n.size != 3) return null
            return PhotoPlace(n[0].coerceIn(0.0, 1.0), n[1].coerceIn(0.0, 1.0), n[2].coerceIn(ZOOM_MIN, ZOOM_MAX))
        }
    }
}
