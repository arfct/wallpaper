package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.ColorWallpaper.Oklch
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * The wallpaper's texture: a surface, such as damask or plaster, that the
 * gradient itself lights.
 *
 * A texture is one tile of normals, drawn from shapes at the screen's own
 * pixels ([WallpaperSurface]) and repeated over it. The light is the gradient's lightest color,
 * where it is on the screen ([Light]), a little to the left. A slope that
 * faces it turns toward that color and lighter; one that faces away turns
 * toward the gradient's darkest color and darker. Under a gradient whose
 * middle is lightest, the slopes above and below it face opposite ways.
 *
 * How far each pixel turns is one signed number, its [face], and what it
 * turns to depends only on its place down the gradient ([Light.lit],
 * [Light.shade]). So a graphics processor can draw it from two small
 * tables and a tile, and moving the gradient moves the light.
 */
object WallpaperTexture {
    /**
     * A surface. [key] is what a wallpaper is kept with, [across] and [down]
     * its tile's size in dp at a size of 1, and [slope] the fall that leans
     * as far as 0.7 of the most a normal can. [middle] is how far down the
     * tile the screen's middle is: Damask's is the middle of a figure.
     */
    enum class Kind(val key: String, val label: String, val across: Double, val down: Double, val slope: Double, val middle: Double = 0.5) {
        Damask("damask", "Damask", 190.0, 285.0, 1.0, middle = 0.75),
        Linen("linen", "Linen", 125.0, 125.0, 1.0),
        Herringbone("herringbone", "Herringbone", 80.0, 80.0, 0.75),
        Reeded("reeded", "Reeded", 72.0, 24.0, 1.05),
        Seeded("seeded", "Seeded", 240.0, 240.0, 0.8),
        Plaster("plaster", "Plaster", 300.0, 300.0, 0.24),
        Hammered("hammered", "Hammered", 300.0, 300.0, 0.95),
        Mosaic("mosaic", "Mosaic", 256.0, 256.0, 1.0),
    }

    const val SIZE_MIN = 0.5
    const val SIZE_MAX = 2.0

    /** [kind] at [depth], from 0 (flat) to 1, and [size], its tile's scale. */
    data class Texture(val kind: Kind, val depth: Double = 0.6, val size: Double = 1.0)

    /**
     * One tile, [w] by [h]: three floats a pixel, the normal's lean across
     * and down (-1 to 1, positive right and down) and how much the surface
     * itself catches the light, as damask's satin does.
     */
    class Tile(val w: Int, val h: Int, val values: FloatArray)

    private var last: Pair<Pair<Kind, Int>, Tile>? = null

    /** [texture]'s tile at [unit] pixels a dp: a whole number of pixels each way, so it repeats with no seam and is drawn unscaled. */
    @Synchronized
    fun tile(texture: Texture, unit: Double): Tile {
        val w = (texture.kind.across * texture.size.coerceIn(SIZE_MIN, SIZE_MAX) * unit).roundToInt().coerceAtLeast(1)
        last?.let { (key, tile) -> if (key == texture.kind to w) return tile }
        return WallpaperSurface.tile(texture.kind, w).also { last = texture.kind to w to it }
    }

    /**
     * The pixel of [kind]'s [tile] at the top left of a picture [w] by [h],
     * across and down. It puts the tile's middle at the picture's, so a
     * change of size grows the texture from there. It is whole, so the tile
     * is drawn unscaled.
     */
    fun start(kind: Kind, tile: Tile, w: Int, h: Int): Pair<Int, Int> =
        Math.floorMod(floor((tile.w - w) / 2.0).toInt(), tile.w) to Math.floorMod(floor(tile.h * kind.middle - h / 2.0).toInt(), tile.h)

    /** Steps down the gradient in a [Light]'s tables. */
    const val STEPS = 256

    /** How far the light stands to the left, against 1 for up or down the gradient: it finds the slopes of an upright rib. */
    const val SIDE = -0.5

    /** How far the light swings to the side as the gradient's center moves, by a tilt or a swipe, for each screen's width of it. */
    const val SWING = 1.6

    /** The distance down the gradient over which the light goes from overhead to raking. */
    const val RAKE = 0.35

    /** How far a lit slope's color goes toward the gradient's lightest, and a shaded one's toward its darkest. */
    private const val PULL = 0.35

    /** The light a gradient gives, and the colors a slope turns to by its place down that gradient. */
    class Light(spec: ColorWallpaper.Spec) {
        private val colors = List(STEPS + 1) { ColorWallpaper.color(spec, it / STEPS.toDouble()) }
        private val lightest: Int
        private val darkest: Int

        init {
            var high = 0; var low = 0
            // A step must be plainly lighter to be the light, so one color, or two as light, is lit from the top.
            for (i in 1..STEPS) {
                if (colors[i].l > colors[high].l + 1e-4) high = i
                if (colors[i].l < colors[low].l - 1e-4) low = i
            }
            lightest = high; darkest = low
        }

        /**
         * Where the light is, 0 at the gradient's top and 1 at its bottom.
         * One at an end stands [RAKE] past it, so nothing on the screen is
         * right under it, and it comes in as the lightest color does.
         */
        val place: Double = (lightest / STEPS.toDouble()).let { t ->
            when {
                t < 0.25 -> -RAKE + (0.25 + RAKE) * t / 0.25
                t > 0.75 -> 1.0 + RAKE - (0.25 + RAKE) * (1.0 - t) / 0.25
                else -> t
            }
        }

        /** The color of a slope full in the light, at step [i]. */
        fun lit(i: Int): Oklch = toward(colors[i], colors[lightest]).let { it.copy(l = it.l + minOf(0.18, (0.99 - it.l).coerceAtLeast(0.0) * 0.75)) }

        /** The color of a slope full in the shade, at step [i]. */
        fun shade(i: Int): Oklch = toward(colors[i], colors[darkest]).let { it.copy(l = it.l - minOf(0.16, it.l * 0.5)) }

        /** [lit] then [shade] for each step, as Display P3's channels from 0 to 1, three floats each: two rows of [STEPS] + 1. */
        fun table(): FloatArray {
            val out = FloatArray((STEPS + 1) * 6)
            for (i in 0..STEPS) for ((row, color) in listOf(lit(i), shade(i)).withIndex()) {
                val c = ColorWallpaper.p3(color)
                for (k in 0..2) out[(row * (STEPS + 1) + i) * 3 + k] = c[k].toFloat()
            }
            return out
        }

        /** [PULL] of the way from [a] to [b], straight across OKLab, so two far hues meet in a gray and not a third hue. */
        private fun toward(a: Oklch, b: Oklch): Oklch {
            fun x(c: Oklch) = c.c * cos(Math.toRadians(c.h))
            fun y(c: Oklch) = c.c * sin(Math.toRadians(c.h))
            val u = x(a) + (x(b) - x(a)) * PULL; val v = y(a) + (y(b) - y(a)) * PULL
            return Oklch(a.l + (b.l - a.l) * PULL, hypot(u, v), (Math.toDegrees(atan2(v, u)) + 360.0) % 360.0)
        }
    }

    /**
     * How a pixel faces the light, from -1 (in the shade) to 1 (lit). [n]
     * is the tile's values from [i], [t] the pixel's place down the
     * gradient, and [ux] how far the gradient's own direction there leans
     * across: toward the middle of its circle.
     */
    fun face(n: FloatArray, i: Int, t: Double, ux: Double, light: Double, depth: Double): Float {
        val q = ((t - light) / RAKE).coerceIn(-1.0, 1.0)
        val lean = n[i] * (ux * q + SIDE) - n[i + 1] * sqrt(1.0 - ux * ux) * q
        return ((lean + n[i + 2]) * depth).coerceIn(-1.0, 1.0).toFloat()
    }

    /** [spec]'s texture over a picture [w] by [h], at [unit] pixels a dp. */
    internal class Painter(spec: ColorWallpaper.Spec, texture: Texture, private val w: Int, h: Int, unit: Double, full: Float) {
        private val tile = tile(texture, unit)
        private val start = start(texture.kind, tile, w, h)
        private val light = Light(spec)
        private val table = light.table().also { for (i in it.indices) it[i] *= full }
        private val depth = texture.depth.coerceIn(0.0, 1.0)

        /** Turns [color], the gradient's at pixel [x], [y], [t] of the way down it, by how the texture faces there. */
        fun paint(color: FloatArray, x: Int, y: Int, t: Double) {
            val ux = (w / 2.0 - (x + 0.5)) / (2.0 * w)
            val face = face(tile.values, ((y + start.second) % tile.h * tile.w + (x + start.first) % tile.w) * 3, t, ux, light.place, depth)
            val s = t * STEPS
            val i = s.toInt().coerceAtMost(STEPS - 1)
            val f = (s - i).toFloat()
            val at = ((if (face < 0) STEPS + 1 else 0) + i) * 3
            for (k in 0..2) {
                val to = table[at + k] + (table[at + 3 + k] - table[at + k]) * f
                color[k] += (to - color[k]) * abs(face)
            }
        }
    }
}
