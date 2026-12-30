package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.ColorWallpaper.Oklch
import kotlin.math.cbrt
import kotlin.math.roundToInt
import kotlin.math.sqrt

/**
 * The wallpaper's wash: the color or
 * gradient of [ColorWallpaper] laid over the kept photo by one of
 * [Blend]'s ways, by [Wash.amount] of the way from the photo to the
 * blend.
 *
 * Pixels are Display P3, four bytes each as a bitmap's memory holds them,
 * and the photo is the screen's shape already, so the gradient's rake
 * lies on it as it lies on the screen. The separable blends work on
 * the channels as stored, on P3's curve, as CSS and image editors do.
 * Color and Duotone work in OKLCH: Color keeps the photo's lightness and
 * takes the gradient's hue and vividness there; Duotone maps the photo's
 * lightness, stretched to its own darkest and lightest, onto a ramp of
 * the colors ([tones]). Soft light and Hard light lay the photo on the
 * gradient, the photo the source over the gradient; Soft overlay lays
 * the gradient on the photo. The photo hard-lighting the gradient is the
 * same arithmetic as the gradient overlaying the photo, so Hard light is
 * the blend kept as `overlay`.
 * Then [Wash.saturation] moves each pixel from its gray (0) through
 * itself (1) to twice as vivid (2). Each channel gets
 * [ColorWallpaper.NOISE] of noise before it is rounded, as the gradient
 * does, so a smooth wash has no bands.
 */
object PhotoWash {
    /** A way of laying the color over the photo, with the [amount] it starts at when chosen. The names and keys are older than the labels: Tint is shown as Fade, and Color as Tint. */
    enum class Blend(val key: String, val label: String, val amount: Double) {
        /** No blend: the photo, with only its [Wash.saturation]. The sheet no longer offers it; a wallpaper kept with it still reads. */
        None("none", "None", 0.0),
        /** CSS normal blending, the color over the photo at the strength; shown as Fade, its key Tint's as it was. */
        Tint("tint", "Fade", 0.5),
        Multiply("multiply", "Darken", 1.0),
        Screen("screen", "Lighten", 1.0),
        /** The photo soft-lighting the gradient: the gradient's colors, lit and shaded by the photo. */
        PhotoSoftLight("photo-soft-light", "Soft", 1.0),
        /** The photo hard-lighting the gradient; the same as the gradient overlaid on the photo. Its key is Overlay's, as it was. */
        Overlay("overlay", "Bold", 1.0),
        /** The gradient soft-lighting the photo: the photo, tinted gently. The sheet no longer offers it; a wallpaper kept with it still reads. */
        SoftLight("soft-light", "Soft overlay", 1.0),
        Color("color", "Tint", 1.0),
        Duotone("duotone", "Recolor", 1.0),
    }

    /** The least and most [Wash.saturation]. */
    const val SATURATION_MIN = 0.0
    const val SATURATION_MAX = 2.0

    /** The least and most [Wash.blur]. */
    const val BLUR_MIN = 0.0
    const val BLUR_MAX = 2.0

    /**
     * How the color lies over the photo: [blend], [amount] from 0 (the
     * photo) to 1 (the blend whole), and the [saturation] of the result,
     * 1 as it is. [blur] is how much of its own blur a texture over the
     * photo has.
     */
    data class Wash(val blend: Blend, val amount: Double = blend.amount, val saturation: Double = 1.0, val blur: Double = 1.0) {
        /** Whether it leaves the photo as it is. */
        val bare: Boolean get() = (blend == Blend.None || amount <= 0.0) && saturation == 1.0
    }

    /** Duotone's darkest and lightest, for a color with no chosen second: a shade and a tint of it. */
    const val SHADOW_L = 0.14
    const val HIGHLIGHT_L = 0.97

    /** The share of the photo's darkest and lightest pixels Duotone leaves out when it stretches the photo's lightness. */
    const val CLIP = 0.01

    /**
     * Duotone's ramp from the photo's darkest to its lightest, as stops
     * of position and color. A gradient with a chosen second color runs
     * from its bottom color to its top one, whichever is darker, and through
     * its middle color, a tritone, as far from each as on the gradient
     * ([ColorWallpaper.Spec.bias]). Otherwise
     * the color is a monotone: from its shade at [SHADOW_L], bent as
     * Euclid bends it ([ColorWallpaper.darker]), through the color itself
     * at its own lightness, to a tint at [HIGHLIGHT_L].
     */
    fun tones(spec: ColorWallpaper.Spec): List<Pair<Double, Oklch>> {
        val first = ColorWallpaper.fit(spec.first)
        val second = spec.second?.takeIf { spec.gradient }?.let(ColorWallpaper::fit)
        if (second != null) {
            val mid = spec.middle?.let(ColorWallpaper::fit) ?: return listOf(0.0 to second, 1.0 to first)
            // The bias is from the top color, and this ramp is from the bottom one.
            return listOf(0.0 to second, 1.0 - spec.bias to mid, 1.0 to first)
        }
        val shadow = ColorWallpaper.darker(first, (first.l - SHADOW_L).coerceAtLeast(0.0))
        val highlight = ColorWallpaper.Pick(HIGHLIGHT_L, ColorWallpaper.vivid(first) * 0.5, first.h).color
        val at = ((first.l - SHADOW_L) / (HIGHLIGHT_L - SHADOW_L)).coerceIn(0.02, 0.98)
        return listOf(0.0 to shadow, at to first, 1.0 to highlight)
    }

    /** The color [t] of the way along [stops], 0 to 1. */
    fun along(stops: List<Pair<Double, Oklch>>, t: Double): Oklch {
        if (t <= stops.first().first) return stops.first().second
        for (i in 1 until stops.size) {
            val (b, cb) = stops[i]
            if (t <= b) { val (a, ca) = stops[i - 1]; return ColorWallpaper.mix(ca, cb, if (b > a) (t - a) / (b - a) else 1.0) }
        }
        return stops.last().second
    }

    private val LINEAR = FloatArray(256) { ColorWallpaper.decode(it / 255.0).toFloat() }

    /** Display P3's luminance from its linear channels. */
    private const val YR = 0.2289746f
    private const val YG = 0.6917385f
    private const val YB = 0.0792869f

    /** The lightness of a pixel as OKLab has it for a gray of the same luminance: the cube root of its luminance. */
    private fun lightness(r: Int, g: Int, b: Int): Float = cbrt(YR * LINEAR[r] + YG * LINEAR[g] + YB * LINEAR[b])

    /** Lightness levels of Color's table; between them it is linear. */
    private const val LEVELS = 64

    /** Places down the gradient in Color's table. */
    private const val PLACES = 256

    /**
     * [photo], [w] by [h], washed with [spec] as its [ColorWallpaper.Spec.wash]
     * says; the photo as it is without a wash. A new array; [seed] fixes
     * the noise. The gradient's arc is a screen [across] wide's, the
     * photo's own width unless it reaches past the screen's sides.
     */
    fun apply(photo: ByteArray, w: Int, h: Int, spec: ColorWallpaper.Spec, seed: Long = 1L, across: Double = w.toDouble(), stopped: () -> Boolean = ColorWallpaper.NEVER): ByteArray {
        val wash = spec.wash ?: return photo.copyOf()
        val out = ByteArray(w * h * 4)
        if (wash.bare) return photo.copyOf()
        val amount = if (wash.blend == Blend.None) 0f else wash.amount.toFloat().coerceIn(0f, 1f)
        val saturation = wash.saturation.toFloat().coerceIn(SATURATION_MIN.toFloat(), SATURATION_MAX.toFloat())
        val ramp = ColorWallpaper.ramp(spec)
        val steps = ColorWallpaper.STEPS
        val sags = ColorWallpaper.sags(w, across)
        // Color: for each place down the gradient and each lightness, the gradient's hue and vividness at that lightness.
        val colorTable = if (wash.blend == Blend.Color) FloatArray(PLACES * (LEVELS + 1) * 3).also { table ->
            for (p in 0 until PLACES) {
                val g = ColorWallpaper.color(spec, p / (PLACES - 1.0))
                val vivid = ColorWallpaper.vivid(g)
                for (l in 0..LEVELS) {
                    val c = ColorWallpaper.p3(ColorWallpaper.Pick(l / LEVELS.toDouble(), vivid, g.h).color)
                    for (k in 0..2) table[(p * (LEVELS + 1) + l) * 3 + k] = c[k].toFloat()
                }
            }
        } else null
        // Duotone: the photo's lightness stretched between its own darkest and lightest, then the tones' ramp.
        var low = 0f; var span = 1f
        val toneRamp = if (wash.blend == Blend.Duotone) {
            val counts = IntArray(256)
            var i = 0
            while (i < photo.size) {
                counts[(lightness(photo[i].toInt() and 0xFF, photo[i + 1].toInt() and 0xFF, photo[i + 2].toInt() and 0xFF) * 255f).roundToInt().coerceIn(0, 255)]++
                i += 4
            }
            val total = w * h; val cut = (total * CLIP).toInt()
            var sum = 0; var lo = 0; while (lo < 255 && sum + counts[lo] <= cut) { sum += counts[lo]; lo++ }
            sum = 0; var hi = 255; while (hi > 0 && sum + counts[hi] <= cut) { sum += counts[hi]; hi-- }
            if (hi > lo) { low = lo / 255f; span = (hi - lo) / 255f }
            val stops = tones(spec)
            FloatArray((steps + 1) * 3).also { t ->
                for (s in 0..steps) { val c = ColorWallpaper.p3(along(stops, s / steps.toDouble())); for (k in 0..2) t[s * 3 + k] = c[k].toFloat() }
            }
        } else null
        var state = seed xor 0x5DEECE66DL
        if (state == 0L) state = 1L
        val noise = ColorWallpaper.NOISE.toFloat()
        val px = FloatArray(3); val gc = FloatArray(3); val bl = FloatArray(3)
        var p = 0
        for (y in 0 until h) {
            if (y % ColorWallpaper.BAND == 0) ColorWallpaper.check(stopped)
            val fromBottom = h - (y + 0.5)
            for (x in 0 until w) {
                for (k in 0..2) px[k] = (photo[p + k].toInt() and 0xFF) / 255f
                val t = (1.0 - (fromBottom - sags[x]) / h).coerceIn(0.0, 1.0)
                when (wash.blend) {
                    Blend.Color -> {
                        val l = lightness(photo[p].toInt() and 0xFF, photo[p + 1].toInt() and 0xFF, photo[p + 2].toInt() and 0xFF) * LEVELS
                        val li = l.toInt().coerceAtMost(LEVELS - 1); val lf = l - li
                        val base = ((t * (PLACES - 1)).roundToInt() * (LEVELS + 1) + li) * 3
                        val table = colorTable!!
                        for (k in 0..2) bl[k] = table[base + k] + (table[base + 3 + k] - table[base + k]) * lf
                    }
                    Blend.Duotone -> {
                        val l = ((lightness(photo[p].toInt() and 0xFF, photo[p + 1].toInt() and 0xFF, photo[p + 2].toInt() and 0xFF) - low) / span).coerceIn(0f, 1f) * steps
                        val i = l.toInt().coerceAtMost(steps - 1); val f = l - i
                        val tones = toneRamp!!
                        for (k in 0..2) bl[k] = tones[i * 3 + k] + (tones[(i + 1) * 3 + k] - tones[i * 3 + k]) * f
                    }
                    Blend.None -> for (k in 0..2) bl[k] = px[k]
                    else -> {
                        val s = t * steps
                        val i = s.toInt().coerceAtMost(steps - 1); val f = (s - i).toFloat()
                        for (k in 0..2) gc[k] = ramp[i * 3 + k] + (ramp[(i + 1) * 3 + k] - ramp[i * 3 + k]) * f
                        for (k in 0..2) bl[k] = separable(wash.blend, px[k], gc[k])
                    }
                }
                for (k in 0..2) gc[k] = px[k] + (bl[k] - px[k]) * amount
                if (saturation != 1f) {
                    // From the pixel's gray, its luminance's weights on the stored channels, out to the pixel and past it.
                    val y = YR * gc[0] + YG * gc[1] + YB * gc[2]
                    for (k in 0..2) gc[k] = y + (gc[k] - y) * saturation
                }
                for (k in 0..2) {
                    // xorshift64, a fresh number for each channel, as ColorWallpaper.render draws its noise.
                    state = state xor (state shl 13); state = state xor (state ushr 7); state = state xor (state shl 17)
                    val n = ((state ushr 40).toFloat() / (1 shl 24) - 0.5f) * noise
                    val v = gc[k] * 255f + n
                    out[p + k] = (v + 0.5f).toInt().coerceIn(0, 255).toByte()
                }
                out[p + 3] = -1
                p += 4
            }
        }
        return out
    }

    /**
     * The photo as the wallpaper has it: laid on [spec]'s curve and seen
     * through its texture ([WallpaperTexture.behind]), washed ([apply]), then
     * lit ([WallpaperTexture.shine]). [photo], [pw] by [ph], is in the shape
     * of the picture drawn, [w] by [h] at [unit] pixels a dp. It ends as
     * [ColorWallpaper.render] does where it is [stopped].
     */
    fun draw(photo: ByteArray, pw: Int, ph: Int, spec: ColorWallpaper.Spec, w: Int, h: Int, seed: Long = 1L, unit: Double = ColorWallpaper.unit(w, h), across: Double = w.toDouble(), stopped: () -> Boolean = ColorWallpaper.NEVER): ByteArray =
        apply(WallpaperTexture.behind(photo, pw, ph, spec, w, h, unit, stopped), w, h, spec, seed, across, stopped).also { WallpaperTexture.shine(it, spec, w, h, unit, across, stopped) }

    /**
     * A separable blend of the photo's channel [b] and the color's [s], as
     * CSS Compositing defines it: the photo the backdrop, or for
     * [Blend.PhotoSoftLight] the source over the color.
     */
    fun separable(blend: Blend, b: Float, s: Float): Float = when (blend) {
        Blend.Multiply -> b * s
        Blend.Screen -> b + s - b * s
        Blend.Overlay -> if (b <= 0.5f) 2f * b * s else 1f - 2f * (1f - b) * (1f - s)
        Blend.SoftLight -> softLight(b, s)
        Blend.PhotoSoftLight -> softLight(s, b)
        Blend.None -> b
        else -> s
    }

    /** CSS Compositing's soft light of source [s] over backdrop [b]. */
    private fun softLight(b: Float, s: Float): Float = if (s <= 0.5f) b - (1f - 2f * s) * b * (1f - b) else {
        val d = if (b <= 0.25f) ((16f * b - 12f) * b + 4f) * b else sqrt(b)
        b + (2f * s - 1f) * (d - b)
    }

    /** CSS Compositing's hard light of source [s] over backdrop [b]: Overlay with the two swapped. */
    fun hardLight(b: Float, s: Float): Float = separable(Blend.Overlay, s, b)
}
