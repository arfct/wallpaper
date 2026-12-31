package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.ColorWallpaper.Oklch
import java.util.stream.IntStream
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sign
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * The wallpaper's texture: a surface, such as damask or plaster, that the
 * gradient itself lights.
 *
 * A texture is normals, drawn from shapes at the screen's own pixels: one
 * tile repeated over it ([WallpaperSurface]), or for an irregular one as
 * much as the screen shows, with no repeat ([WallpaperScatter]). The light is the gradient's lightest color,
 * where it is on the screen ([Light]), a little to the left. A slope that
 * faces it turns toward that color and lighter; one that faces away turns
 * toward the gradient's darkest color and darker. Under a gradient whose
 * middle is lightest, the slopes above and below it face opposite ways.
 *
 * How far each pixel turns is one signed number, its [face], and what it
 * turns to depends only on its place down the gradient ([Light.lit],
 * [Light.shade]). So a graphics processor can draw it from two small
 * tables and a tile, and moving the gradient moves the light.
 *
 * The sheet the texture is on can be bent ([WallpaperCurve]), and leans with
 * it. A Highlight ([ColorWallpaper.Spec.reflect]) has the surface reflect the
 * gradient as a sphere around it, with two soft glows on it. A photo is seen
 * through the texture ([behind]) and lit in its own colors ([shine]);
 * `web/test/glass.json` holds that to the web's.
 */
object WallpaperTexture {
    /**
     * A surface. [key] is what a wallpaper is kept with, [across] and [down]
     * its tile's size in dp at a size of 1, and [slope] the fall that leans
     * as far as 0.7 of the most a normal can. [middle] is how far down the
     * tile the screen's middle is: Damask's is the middle of a figure.
     * [shine] is the Highlight it starts with, and [bends] how far in dp a
     * slope all the way over moves the photo seen through it. [blurs] is how
     * far in dp it scatters that photo: plaster soaks it up, and clear glass
     * hardly does.
     */
    enum class Kind(val key: String, val label: String, val across: Double, val down: Double, val slope: Double, val shine: Double, val bends: Double, val blurs: Double, val middle: Double = 0.5) {
        Damask("damask", "Damask", 190.0, 285.0, 1.0, shine = 0.2, bends = 14.0, blurs = 1.5, middle = 0.75),
        Linen("linen", "Linen", 125.0, 125.0, 1.0, shine = 0.0, bends = 6.0, blurs = 1.2),
        Herringbone("herringbone", "Herringbone", 80.0, 80.0, 0.75, shine = 0.1, bends = 7.0, blurs = 1.6),
        Reeded("reeded", "Reeded", 72.0, 24.0, 1.05, shine = 0.8, bends = 16.0, blurs = 1.8),
        Seeded("seeded", "Seeded", 240.0, 240.0, 0.8, shine = 0.4, bends = 30.0, blurs = 1.0),
        Plaster("plaster", "Plaster", 300.0, 300.0, 0.24, shine = 0.0, bends = 22.0, blurs = 5.0),
        Hammered("hammered", "Hammered", 300.0, 300.0, 0.95, shine = 0.9, bends = 28.0, blurs = 3.0),
        Mosaic("mosaic", "Mosaic", 256.0, 256.0, 1.0, shine = 0.4, bends = 0.0, blurs = 1.6),
    }

    /** Mosaic's squares and the lines between are this many dp, and the square's middle is [SQUARE_MIDDLE] of the way across. Each shows one color of the photo. */
    private const val SQUARE = 4.0
    private const val SQUARE_MIDDLE = 0.375

    /** Reeded bends the photo by its slope and not its lean, so the most at a rib's edges, where the glass is steep. This is the least of 1 - lean² it is divided by the root of. */
    private const val STEEP = 0.04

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

    /** The last few tiles, the newest at the end: the sheet's preview and the wallpaper behind it ask for theirs in turn. */
    private val kept = LinkedHashMap<Shape, Tile>()

    /** What a [Tile] is kept by. [scale] is a sheet's pixels a dp; a tile's size says its own. */
    private data class Shape(val kind: Kind, val w: Int, val h: Int, val scale: Double)

    /** The most pixels kept besides the newest tile's: a large one is 30 MB. */
    private const val KEPT_AREA = 1_000_000

    private fun shape(texture: Texture, unit: Double, w: Int, h: Int, curve: WallpaperCurve.Curve?): Shape {
        val kind = texture.kind
        val scale = texture.size.coerceIn(SIZE_MIN, SIZE_MAX) * unit
        if (WallpaperScatter.sheet(kind) != null) {
            val seen = WallpaperCurve.shows(curve, w, h)
            // As much more at each side, so its middle is the picture's, and two pixels to read between.
            fun most(n: Int, shows: Double) = n + 2 * (ceil((shows - n) / 2).toInt() + 2)
            return Shape(kind, most(w, seen.first), most(h, seen.second), scale)
        }
        val tw = (kind.across * scale).roundToInt().coerceAtLeast(1)
        return Shape(kind, tw, (tw * kind.down / kind.across).roundToInt().coerceAtLeast(1), 0.0)
    }

    /**
     * What a picture [w] by [h] at [unit] pixels a dp needs of [texture]: a
     * tile a whole number of pixels each way, so it repeats with no seam and
     * is drawn unscaled, or for one that never repeats as much as shows of it
     * on [curve].
     */
    fun tile(texture: Texture, unit: Double, w: Int, h: Int, curve: WallpaperCurve.Curve? = null, stopped: () -> Boolean = ColorWallpaper.NEVER): Tile {
        val key = shape(texture, unit, w, h, curve)
        // Drawn outside the lock: a large tile must not hold up a small one.
        val drawn = if (synchronized(kept) { key in kept }) null else WallpaperSurface.tile(key.kind, key.w, key.h, texture.size.coerceIn(SIZE_MIN, SIZE_MAX) * unit, stopped)
        return synchronized(kept) {
            val tile = kept.remove(key) ?: drawn
            if (tile != null) {
                while (kept.values.sumOf { it.w * it.h } > KEPT_AREA) kept.remove(kept.keys.first())
                kept[key] = tile
            }
            tile
        } ?: tile(texture, unit, w, h, curve, stopped)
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

    /** How far down the gradient a slope all the way over reflects from. */
    const val WRAP = 0.45

    /** The lightboxes' glows on the sphere a slope reflects: the lean at each one's middle, how far it reaches along and across, and the strength of the one at the left. */
    const val GLOW_MIDDLE = 0.6
    const val GLOW_ALONG = 0.6
    const val GLOW_ACROSS = 0.75
    const val GLOW_SIDE = 0.6

    /** How far a full Highlight takes a color to the lit one. */
    const val GLOW = 0.9

    /** The leans between which a slope goes from none to all of itself in the lightboxes. */
    const val SETTLE_FROM = 0.04
    const val SETTLE_TO = 0.2

    /** How much a photo's own color goes toward white full in the light, and toward black full in the shade. */
    const val PHOTO_LIT = 0.3
    const val PHOTO_SHADE = 0.55

    /** How much of the way to white the brightest of a full Highlight takes a photo. */
    const val PHOTO_GLOW = 0.6

    /** A glow [along] and [across] from its middle, 1 there and fading smoothly to 0 where it ends. */
    private fun glow(along: Double, across: Double): Double {
        val a = (along - GLOW_MIDDLE) / GLOW_ALONG; val b = across / GLOW_ACROSS
        val near = (1 - a * a - b * b).coerceAtLeast(0.0)
        return near * near
    }

    /** The light a slope reflects from the two: one where the light is, [q] above or below, and a dimmer one at the left. */
    private fun boxes(nx: Double, ny: Double, q: Double): Double =
        1 - (1 - glow(ny * -sign(q), nx) * abs(q)) * (1 - glow(-nx, ny) * GLOW_SIDE)

    /** How much of a slope the lightboxes see: none of its slight waviness, which would ripple a glow the whole sheet reflects, and show where the tile repeats. */
    private fun settled(nx: Double, ny: Double): Double = WallpaperSurface.smooth(sqrt(nx * nx + ny * ny), SETTLE_FROM, SETTLE_TO)

    /**
     * How a pixel faces the light, from -1 (in the shade) to 1 (lit). [n]
     * is the tile's values from [i], [t] the pixel's place down the
     * gradient, and [ux] how far the gradient's own direction there leans
     * across: toward the middle of its circle.
     */
    fun face(n: FloatArray, i: Int, t: Double, ux: Double, light: Double, depth: Double): Float =
        face(n[i] * depth, n[i + 1] * depth, n[i + 2] * depth, side(t, light), ux).toFloat()

    /** Where the light is from [t] down the gradient, from straight below, -1, to straight above, 1. */
    private fun side(t: Double, light: Double): Double = ((t - light) / RAKE).coerceIn(-1.0, 1.0)

    private fun face(nx: Double, ny: Double, sheen: Double, q: Double, ux: Double): Double =
        (nx * (ux * q + SIDE) - ny * sqrt(1.0 - ux * ux) * q + sheen).coerceIn(-1.0, 1.0)

    /** How far over the sheet a light that was put somewhere is, in pictures' heights, and how tight its glow. */
    const val LAMP_OVER = 0.5
    const val LAMP_TIGHT = 14.0

    /** How much a full Highlight darkens the sheet far from that light, and how far that is, in pictures' heights. */
    const val LAMP_DIMS = 0.55
    const val LAMP_FAR = 0.8

    /** How far that light swings as the gradient's center moves, for each screen's width of it. */
    const val LAMP_SWING = 0.5

    /**
     * A light put over the sheet at [spec]'s [ColorWallpaper.Spec.light], on
     * a picture [w] by [h] whose middle [across] is the screen's. A weak
     * Highlight still shows where it is, so its strength is the root of that.
     */
    private class Lamp(light: ColorWallpaper.Point, reflect: Double, w: Int, h: Int, across: Double) {
        private val x = w / 2.0 + (light.x - 0.5) * across
        private val y = light.y * h
        private val h = h.toDouble()
        private val strength = sqrt(reflect)

        /** From the light to the middle of pixel [px] or [py], in pictures' heights. */
        fun right(px: Int): Double = (px + 0.5 - x) / h
        fun below(py: Int): Double = (py + 0.5 - y) / h

        /** As [WallpaperTexture.face], for a slope [ax], [ay] from it. */
        fun face(nx: Double, ny: Double, sheen: Double, ax: Double, ay: Double): Double {
            val far = minOf(sqrt(ax * ax + ay * ay) / LAMP_FAR, 1.0)
            val dim = LAMP_DIMS * strength * far * far * (3 - 2 * far)
            return (sheen - nx * (ax / RAKE).coerceIn(-1.0, 1.0) - ny * (ay / RAKE).coerceIn(-1.0, 1.0) - dim).coerceIn(-1.0, 1.0)
        }

        /** How much of it a slope reflects straight out of the screen. */
        fun glow(nx: Double, ny: Double, ax: Double, ay: Double): Double {
            val far = sqrt(ax * ax + ay * ay + LAMP_OVER * LAMP_OVER)
            val hx = -ax / far; val hy = -ay / far; val hz = LAMP_OVER / far + 1
            val up = sqrt((1 - (nx * nx + ny * ny)).coerceAtLeast(0.0))
            val facing = (nx * hx + ny * hy + up * hz) / sqrt(hx * hx + hy * hy + hz * hz)
            return facing.coerceAtLeast(0.0).pow(LAMP_TIGHT) * strength
        }
    }

    /** A slope as it faces a viewer: the texture's lean on the sheet, what catches the light by itself, and the sheet's own lean. */
    private class Slope {
        var x = 0.0; var y = 0.0; var sheen = 0.0
        var bentX = 0.0; var bentY = 0.0
    }

    /** The slopes of [spec]'s texture and curve over a picture [w] by [h], at [unit] pixels a dp. */
    private class Slopes(spec: ColorWallpaper.Spec, w: Int, h: Int, unit: Double, stopped: () -> Boolean) {
        private val tile = spec.texture?.let { tile(it, unit, w, h, spec.curve, stopped) }
        private val start = if (tile == null) 0 to 0 else start(spec.texture!!.kind, tile, w, h)
        private val depth = spec.texture?.depth?.coerceIn(0.0, 1.0) ?: 0.0
        private val sheet = WallpaperCurve.sheet(spec.curve, w, h)
        private val midX = start.first + w / 2.0
        private val midY = start.second + h / 2.0

        /** One row's: it keeps what the row's pixels share. */
        inner class Row {
            private val on = sheet?.finder()
            private val reader = if (on == null || tile == null) null else WallpaperCurve.Reader(on, tile.w, tile.h, midX, midY, 1.0, wraps = true)
            private val m = DoubleArray(3)
            private val spot = DoubleArray(4)

            fun at(x: Int, y: Int, out: Slope) {
                if (tile != null) {
                    val values = tile.values
                    if (reader != null) reader.read(x, y, m) { at, k -> values[at * 3 + k] }
                    else {
                        // Flat, the tile lies on whole pixels and is read as it is.
                        val n = ((y + start.second) % tile.h * tile.w + (x + start.first) % tile.w) * 3
                        for (k in 0..2) m[k] = values[n + k].toDouble()
                    }
                }
                out.x = m[0] * depth; out.y = m[1] * depth; out.sheen = m[2] * depth
                if (on == null) return
                on.spot(x + 0.5, y + 0.5, spot)
                val bentX = spot[2]; val bentY = spot[3]
                // A slope is foreshortened where the sheet turns away.
                val away = (out.x * bentX + out.y * bentY) / (1 + sqrt((1 - bentX * bentX - bentY * bentY).coerceAtLeast(0.0)))
                out.x -= bentX * away; out.y -= bentY * away
                out.bentX = bentX; out.bentY = bentY
            }
        }
    }

    /**
     * [spec]'s texture, curve and Highlight over a picture [w] by [h], at
     * [unit] pixels a dp. [ramp] is the gradient's colors, a channel's most
     * being [full].
     */
    internal class Painter(spec: ColorWallpaper.Spec, private val ramp: FloatArray, private val w: Int, h: Int, unit: Double, full: Float, stopped: () -> Boolean) {
        private val slopes = Slopes(spec, w, h, unit, stopped)
        private val place: Double
        private val table: FloatArray
        private val reflect = spec.reflect?.coerceIn(0.0, 1.0) ?: 0.0
        private val lamp = spec.light?.let { Lamp(it, reflect, w, h, w.toDouble()) }

        init {
            val light = Light(spec)
            place = light.place
            table = light.table().also { for (i in it.indices) it[i] *= full }
        }

        /** Paints one row; each row takes its own, so they can be painted at once. */
        inner class Row {
            private val row = slopes.Row()
            private val at = Slope()

            /** Turns the color at [c] of [color], the gradient's at pixel [x], [y], [down] of the way down it, by how the surface faces there. */
            fun paint(color: FloatArray, c: Int, x: Int, y: Int, down: Double) {
                val ux = (w / 2.0 - (x + 0.5)) / (2.0 * w)
                val q = side(down, place)
                row.at(x, y, at)
                val nx = at.x + at.bentX; val ny = at.y + at.bentY
                val ax = lamp?.right(x) ?: 0.0; val ay = lamp?.below(y) ?: 0.0
                val face = lamp?.face(nx, ny, at.sheen, ax, ay) ?: face(nx, ny, at.sheen, q, ux)
                var t = down
                if (reflect > 0) {
                    t = (t + reflect * WRAP * ny).coerceIn(0.0, 1.0)
                    val s = t * ColorWallpaper.STEPS
                    val i = s.toInt().coerceAtMost(ColorWallpaper.STEPS - 1)
                    val f = (s - i).toFloat()
                    for (k in 0..2) color[c + k] = ramp[i * 3 + k] + (ramp[i * 3 + 3 + k] - ramp[i * 3 + k]) * f
                }
                val s = t * STEPS
                val i = s.toInt().coerceAtMost(STEPS - 1)
                val f = (s - i).toFloat()
                fun toward(at: Int, share: Float) {
                    for (k in 0..2) {
                        val to = table[at + k] + (table[at + 3 + k] - table[at + k]) * f
                        color[c + k] += (to - color[c + k]) * share
                    }
                }
                toward(((if (face < 0) STEPS + 1 else 0) + i) * 3, abs(face).toFloat())
                if (reflect > 0) {
                    val own = settled(at.x, at.y)
                    val sx = at.x * own + at.bentX; val sy = at.y * own + at.bentY
                    toward(i * 3, ((lamp?.glow(sx, sy, ax, ay) ?: (boxes(sx, sy, q) * reflect)) * GLOW).toFloat())
                }
            }
        }
    }

    /**
     * [photo], [pw] by [ph], laid on the sheet of a picture [w] by [h] and
     * seen through the texture as through a pane of glass whose back is flat:
     * a slope shows what is behind its higher side, so a bump makes it
     * larger. Past its edges the photo turns back. The texture scatters it
     * too, by [Kind.blurs] and the wash's blur, and Mosaic lays it in squares of one color each. [photo] is in the
     * picture's shape, at the size [WallpaperCurve.needs] or a smaller one
     * where it has no more detail.
     */
    fun behind(photo: ByteArray, pw: Int, ph: Int, spec: ColorWallpaper.Spec, w: Int, h: Int, unit: Double = ColorWallpaper.unit(w, h), stopped: () -> Boolean = ColorWallpaper.NEVER): ByteArray {
        val texture = spec.texture?.takeIf { it.depth > 0 } ?: return WallpaperCurve.lay(photo, pw, ph, spec.curve, w, h, stopped, through = null)
        val tile = tile(texture, unit, w, h, spec.curve, stopped)
        val values = tile.values; val tw = tile.w; val th = tile.h
        val (startX, startY) = start(texture.kind, tile, w, h)
        // A larger texture is thicker, and moves the photo further.
        val depth = texture.depth.coerceAtMost(1.0)
        val by = depth * texture.size.coerceIn(SIZE_MIN, SIZE_MAX) * unit
        val far = by * texture.kind.bends
        val steep = texture.kind == Kind.Reeded
        val square = if (texture.kind == Kind.Mosaic) SQUARE * texture.size.coerceIn(SIZE_MIN, SIZE_MAX) * unit else 0.0
        val scale = pw / (w * (WallpaperCurve.bend(spec.curve)?.zoom ?: 1.0))
        val soft = WallpaperBlur.soften(photo, pw, ph, texture.kind.blurs * (spec.wash?.blur ?: 1.0) * by * scale, stopped)
        val sheet = WallpaperCurve.sheet(spec.curve, w, h)
        val midX = startX + w / 2.0 - 0.5; val midY = startY + h / 2.0 - 0.5
        return WallpaperCurve.lay(photo, pw, ph, spec.curve, w, h, stopped, soft) {
            val on = sheet?.finder()
            WallpaperCurve.Finder { x, y, out ->
                if (on != null) on.spot(x, y, out) else { out[0] = x - w / 2.0; out[1] = y - h / 2.0 }
                if (square > 0) {
                    // The squares are counted from the picture's middle pixel.
                    val ax = w / 2.0 - w / 2 + out[0]; val ay = h / 2.0 - h / 2 + out[1]
                    out[0] += ((floor(ax / square) + SQUARE_MIDDLE) * square - ax) * depth
                    out[1] += ((floor(ay / square) + SQUARE_MIDDLE) * square - ay) * depth
                    return@Finder
                }
                val px = midX + out[0]; val py = midY + out[1]
                val x0 = floor(px).toInt(); val y0 = floor(py).toInt()
                val fx = px - x0; val fy = py - y0
                val l = Math.floorMod(x0, tw); val r = if (l + 1 == tw) 0 else l + 1
                val t = Math.floorMod(y0, th); val d = (if (t + 1 == th) 0 else t + 1) * tw
                for (k in 0..1) {
                    val top = values[(t * tw + l) * 3 + k] * (1 - fx) + values[(t * tw + r) * 3 + k] * fx
                    val bottom = values[(d + l) * 3 + k] * (1 - fx) + values[(d + r) * 3 + k] * fx
                    val lean = top * (1 - fy) + bottom * fy
                    out[k] -= (if (steep) lean / sqrt((1 - lean * lean).coerceAtLeast(STEEP)) else lean) * far
                }
            }
        }
    }

    /**
     * Lights [px], a photo already on the sheet, as its texture and curve face
     * the gradient's light, in the photo's own colors; a Highlight takes them
     * toward white. The gradient's arc is a screen [across] wide's, as
     * [PhotoWash.apply] has it.
     */
    fun shine(px: ByteArray, spec: ColorWallpaper.Spec, w: Int, h: Int, unit: Double = ColorWallpaper.unit(w, h), across: Double = w.toDouble(), stopped: () -> Boolean = ColorWallpaper.NEVER) {
        // A flat sheet has no slopes to light.
        if (spec.texture == null && WallpaperCurve.bend(spec.curve) == null) return
        val place = Light(spec).place
        val sags = ColorWallpaper.sags(w, across)
        val slopes = Slopes(spec, w, h, unit, stopped)
        val reflect = spec.reflect?.coerceIn(0.0, 1.0) ?: 0.0
        val lamp = spec.light?.let { Lamp(it, reflect, w, h, across) }
        IntStream.range(0, h).parallel().forEach { y ->
            if (stopped()) return@forEach
            val row = slopes.Row()
            val at = Slope()
            var p = y * w * 4
            for (x in 0 until w) {
                val t = (1 - (h - (y + 0.5) - sags[x]) / h).coerceIn(0.0, 1.0)
                val ux = (w / 2.0 - (x + 0.5)) / (2.0 * across)
                val q = side(t, place)
                row.at(x, y, at)
                val ax = lamp?.right(x) ?: 0.0; val ay = lamp?.below(y) ?: 0.0
                val face = lamp?.face(at.x + at.bentX, at.y + at.bentY, at.sheen, ax, ay) ?: face(at.x + at.bentX, at.y + at.bentY, at.sheen, q, ux)
                val box = if (reflect > 0) {
                    val own = settled(at.x, at.y)
                    val sx = at.x * own + at.bentX; val sy = at.y * own + at.bentY
                    (lamp?.glow(sx, sy, ax, ay) ?: (boxes(sx, sy, q) * reflect)) * PHOTO_GLOW
                } else 0.0
                for (k in 0..2) {
                    val v = px[p + k].toInt() and 0xFF
                    val c = if (face > 0) v + (255 - v) * PHOTO_LIT * face else v * (1 + PHOTO_SHADE * face)
                    px[p + k] = Math.rint(c + (255 - c) * box).toInt().toByte()
                }
                p += 4
            }
        }
        ColorWallpaper.check(stopped)
    }
}
