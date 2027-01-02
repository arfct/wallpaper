package com.artifact.wallpaper.core

import java.util.concurrent.CancellationException
import java.util.stream.IntStream
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cbrt
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * The wallpaper's color: one color, or two as a
 * raking gradient. Colors are chosen and mixed in OKLCH and drawn in
 * Display P3; a color P3 cannot show keeps its lightness and hue and loses
 * chroma until it fits.
 *
 * The gradient is gradient.bitty.site's: a circle twice the picture's width
 * across slides from the bottom edge to the top, so each line of one color
 * is an arc that sags at the sides, as light raking down a wall. Each
 * channel of each pixel then gets its own noise before it is rounded to 8
 * bits (rainbow noise), so the steps between neighbouring values never
 * line up into bands.
 */
object ColorWallpaper {
    /** OKLCH: lightness 0 to 1, chroma 0 to about 0.37, hue in degrees. */
    data class Oklch(val l: Double, val c: Double, val h: Double)

    /** A place on the picture, 0 to 1 across and down. */
    data class Point(val x: Double, val y: Double) {
        /** The place as it is kept, two numbers. */
        fun write(): String = "%.5f %.5f".format(java.util.Locale.ROOT, x, y)

        companion object {
            /** The place [text] keeps; null when it isn't one. */
            fun read(text: String): Point? {
                val n = text.trim().split(" ").map { it.toDoubleOrNull()?.takeIf(Double::isFinite) ?: return null }
                return if (n.size == 2) Point(n[0].coerceIn(0.0, 1.0), n[1].coerceIn(0.0, 1.0)) else null
            }
        }
    }

    /**
     * What is drawn: [first] alone, or with [gradient] a gradient from
     * [first] at the top to [second] at the bottom. With no [second] the
     * gradient is automatic: the piece of Euclid's ramp that [first] is the
     * middle of ([Euclid.around]). A chosen [second] can
     * have a [mid] color, which the gradient passes through [bias] of the
     * way down ([color]). With a [wash] it is drawn over the kept photo as
     * that wash says ([PhotoWash]), not in place of it. A [texture] is lit by
     * the color or gradient ([WallpaperTexture]), and a photo is seen through
     * it. A [curve] bends the sheet all of it is on ([WallpaperCurve]), and
     * [reflect], the Highlight, is how much the surface reflects the gradient
     * and its two lightboxes, 0 to 1. [light] is where the light was put;
     * null has the gradient place it. [write] leaves it out, since an app
     * that reads a word it doesn't know refuses the whole line: an app keeps
     * it beside the line.
     */
    data class Spec(
        val first: Oklch,
        val gradient: Boolean = false,
        val second: Oklch? = null,
        val wash: PhotoWash.Wash? = null,
        val mid: Oklch? = null,
        val bias: Double = 0.5,
        val texture: WallpaperTexture.Texture? = null,
        val curve: WallpaperCurve.Curve? = null,
        val reflect: Double? = null,
        val light: Point? = null,
    ) {
        /** Whether the gradient is Euclid's ramp around [first]. */
        val auto: Boolean get() = gradient && second == null

        /** That ramp, lightest first. */
        internal val around: List<Oklch> by lazy { Euclid.around(first) }

        val top: Oklch get() = if (auto) around.first() else first
        val bottom: Oklch get() = second ?: around.last()

        /** An automatic gradient as one of chosen colors, its ends and its middle; any other as it is. */
        val chosen: Spec get() = if (auto) copy(first = top, second = bottom, mid = first, bias = 0.5) else this

        /** The gradient turned over; one color as it is. An automatic one becomes chosen colors, since its own run from light to dark. */
        val swapped: Spec get() = if (gradient) chosen.let { it.copy(first = it.bottom, second = it.top, bias = 1.0 - it.bias) } else this

        /** With the lighter of its ends on top, so Recolor keeps a photo's light and dark. */
        val lightTop: Spec get() = if (gradient && top.l < bottom.l) swapped else this

        /** Whether it has a surface to light: a texture, a curve or a Highlight. */
        val lit: Boolean get() = texture != null || curve != null || (reflect ?: 0.0) > 0.0

        /** The middle color where it is drawn: only on a gradient with a chosen bottom. */
        val middle: Oklch? get() = mid?.takeIf { gradient && second != null }
    }

    /**
     * The least and most [Spec.bias]: the easing curve's handle stays
     * between the ends, so it never turns back on itself, and the middle
     * dot stays clear of the top and bottom ones.
     */
    const val BIAS_MIN = 0.25
    const val BIAS_MAX = 0.75

    /**
     * Euclid's shading bend (arfct/quantum, `palette/euclid-palette.json`
     * `bend.shade`): the degrees a hue turns between a ramp's 500 and its
     * 950, as a Fourier series in hue, fitted to Tailwind's ramps (rms
     * 3.22°). Shading turns toward red or blue. [a1, b1, a2, b2, …].
     */
    val SHADE_BEND = doubleArrayOf(-5.107, -12.175, 10.051, -0.639, 2.868, 2.957, -1.424, -0.378)

    /** Euclid's lightness at its 500 and its 950: the span over which the bend reaches its full turn. */
    const val PIVOT_L = 0.7045
    const val SHADE_END_L = 0.2631

    /** Euclid's `hueBend.ease`: the bend grows as distance to this power, so the ramp leaves its color without a corner. */
    const val BEND_EASE = 1.5

    /**
     * Chartreuse, whose hue Euclid holds as it darkens (`shadeBend` 0 in
     * `palette/spec.json`), and its neighbors yellow and lime, by where the
     * bend is whole again.
     */
    const val HELD_HUE = 120.0
    const val HELD_FROM = 98.32
    const val HELD_TO = 130.85

    /** The degrees Euclid's shading turns a ramp of hue [h] by its 950. */
    fun shadeBend(h: Double): Double {
        val th = Math.toRadians(h)
        var sum = 0.0
        for (n in 1..SHADE_BEND.size / 2) sum += SHADE_BEND[2 * n - 2] * cos(n * th) + SHADE_BEND[2 * n - 1] * sin(n * th)
        val hue = (h % 360.0 + 360.0) % 360.0
        val share = if (hue < HELD_HUE) (HELD_HUE - hue) / (HELD_HUE - HELD_FROM) else (hue - HELD_HUE) / (HELD_TO - HELD_HUE)
        return sum * minOf(share, 1.0)
    }

    /** The most chroma Home's picker offers: about the most Display P3 holds, at its green. */
    const val MAX_CHROMA = 0.37

    /** The width of each channel's noise, in 8-bit steps: gradient.bitty.site's 4, plus or minus 2. */
    const val NOISE = 4.0

    /** gradient.bitty.site's six colors, for the picker. */
    val SWATCHES = listOf("#1e1e1e", "#eeeeee", "#928a82", "#005493", "#33815c", "#941751")

    /**
     * A shade of [color], [by] darker, its hue bent as
     * Euclid bends a ramp when shading it, and as vivid ([vivid]) there as
     * [color] is at its own lightness and hue (Euclid's chroma is a share
     * of the P3 maximum too).
     * The bend is Euclid's from its 500: a darkening of [by] over the
     * 500 to 950's span of lightness, eased by [BEND_EASE].
     */
    fun darker(color: Oklch, by: Double): Oklch {
        val l = (color.l - by).coerceAtLeast(0.0)
        val position = ((color.l - l) / (PIVOT_L - SHADE_END_L)).coerceIn(0.0, 1.0)
        val h = ((color.h + shadeBend(color.h) * position.pow(BEND_EASE)) % 360.0 + 360.0) % 360.0
        return Pick(l, vivid(color), h).color
    }

    /**
     * A color as the picker holds it: lightness, hue, and [vivid], the share
     * 0 to 1 of the most chroma Display P3 holds at that lightness and hue.
     * Every one is a color P3 shows, so a picker laid out on these has no
     * corner it cannot draw.
     */
    data class Pick(val l: Double, val vivid: Double, val h: Double) {
        val color: Oklch get() = Oklch(l, vivid * maxChroma(l, h), h)
    }

    /** The share of the most chroma P3 holds at [color]'s lightness and hue that it has, 0 to 1. A color outside P3 has it all. */
    fun vivid(color: Oklch): Double {
        val most = maxChroma(color.l, color.h)
        return if (most > 1e-6) (color.c / most).coerceIn(0.0, 1.0) else 0.0
    }

    /** [color] as the picker holds it. A gray has no hue of its own and takes [hue], so the picker stays where it was. */
    fun pick(color: Oklch, hue: Double = color.h): Pick {
        val vivid = vivid(color)
        return Pick(color.l.coerceIn(0.0, 1.0), vivid, if (vivid < GRAY) hue else color.h)
    }

    /** The vividness under which a color counts as gray. */
    const val GRAY = 0.004

    /** A lightness, and a chroma Display P3 holds at every hue there: the picker's strip of hues starts from them. */
    const val STRIP_L = 0.76
    const val STRIP_C = 0.125

    /**
     * The colors a strip of hues is drawn in, from hue 0 round to 360: each
     * [vivid] of the way from one lightness and chroma for all of them, 0, to
     * its purest ([cusp]), 1. Close together, since the purest turn sharply
     * at P3's primaries.
     */
    fun hues(vivid: Double): List<Oklch> = List(181) { i ->
        val h = i * 2.0
        val (l, c) = cusp(h)
        Oklch(STRIP_L + (l - STRIP_L) * vivid, STRIP_C + (c - STRIP_C) * vivid, h)
    }

    /**
     * The picker's field for hue [h], [cols] by [rows], as Display P3
     * pixels like [render]'s, laid out as Okhsv ([okhsv]): saturation runs
     * from 0 at the left column to 1 at the right, value from 1 at the top
     * row to 0 at the bottom. Its top left is white, its top right the
     * hue's purest P3 color ([cusp]), and its bottom row black.
     */
    fun field(h: Double, cols: Int, rows: Int): ByteArray {
        val out = ByteArray(cols * rows * 4)
        val cusp = cusp(h)
        var p = 0
        for (y in 0 until rows) {
            val v = 1.0 - y / (rows - 1.0)
            for (x in 0 until cols) {
                val c = p3(okhsv(h, x / (cols - 1.0), v, cusp))
                for (k in 0..2) out[p++] = (c[k] * 255).roundToInt().toByte()
                out[p++] = -1
            }
        }
        return out
    }

    /** Where a color is on the picker's field: saturation [s] and value [v], each 0 to 1. */
    data class Hsv(val s: Double, val v: Double)

    /**
     * Okhsv (Björn Ottosson, "Okhsv and Okhsl", 2021) over Display P3: the
     * color at hue [h], saturation [s] and value [v], each 0 to 1. Value 1
     * runs from white at saturation 0 to the hue's [cusp] at 1, and value
     * scales toward black along lines a cubic "toe" evens out in lightness,
     * so every point is a color P3 shows, or within rounding of one.
     */
    fun okhsv(h: Double, s: Double, v: Double, cusp: DoubleArray = cusp(h)): Oklch {
        if (v <= 0.0) return Oklch(0.0, 0.0, h)
        val (lc, cc) = cusp[0] to cusp[1]
        val sMax = cc / lc; val tMax = cc / (1 - lc)
        val k = 1 - HSV_S0 / sMax
        val d = HSV_S0 + tMax - tMax * k * s
        val lv = 1 - s * HSV_S0 / d
        val cv = s * tMax * HSV_S0 / d
        var l = v * lv
        var c = v * cv
        val lvt = toeInv(lv); val cvt = cv * lvt / lv
        val lt = toeInv(l)
        c *= lt / l; l = lt
        val scale = hsvScale(lvt, cvt, h)
        return Oklch((l * scale).coerceIn(0.0, 1.0), c * scale, h)
    }

    /** Where [color] is on the field for its hue, or for [hue] when it is a gray. Black is at saturation 0. */
    fun hsv(color: Oklch, hue: Double = color.h): Hsv {
        if (color.l <= 1e-9) return Hsv(0.0, 0.0)
        val h = if (color.c < 1e-6) hue else color.h
        val cusp = cusp(h)
        val lc = cusp[0]; val cc = cusp[1]
        val sMax = cc / lc; val tMax = cc / (1 - lc)
        val k = 1 - HSV_S0 / sMax
        val t = tMax / (color.c + color.l * tMax)
        val lv = t * color.l; val cv = t * color.c
        val lvt = toeInv(lv); val cvt = cv * lvt / lv
        val l = color.l / hsvScale(lvt, cvt, h)
        val v = toe(l) / lv
        val s = (HSV_S0 + tMax) * cv / (tMax * HSV_S0 + tMax * k * cv)
        return Hsv(s.coerceIn(0.0, 1.0), v.coerceIn(0.0, 1.0))
    }

    /**
     * The hue [h]'s cusp in P3: the lightness and chroma of its purest
     * color, `[l, c]`. Found as Ottosson finds sRGB's, from the most
     * saturation (chroma over lightness) the hue holds from black, but by
     * bisection on P3's own channels rather than his fitted polynomials.
     */
    fun cusp(h: Double): DoubleArray {
        // A channel goes below 0 along the ray from black once the saturation is past P3's edge, at any lightness.
        fun inside(s: Double) = linearP3(Oklch(1.0, s, h)).all { it >= 0.0 }
        var low = 0.0
        var high = 0.05
        while (inside(high) && high < 4.0) { low = high; high += 0.05 }
        repeat(40) { val mid = (low + high) / 2; if (inside(mid)) low = mid else high = mid }
        val top = linearP3(Oklch(1.0, low, h)).max()
        val l = cbrt(1.0 / top)
        return doubleArrayOf(l, l * low)
    }

    /** Okhsv's S0: how far saturation bends the line from white to the cusp toward the gray axis. */
    private const val HSV_S0 = 0.5

    // Okhsv's toe, which takes OKLab lightness to one closer to CIE L*, so value 0.5 reads half way to black.
    private const val TOE_K1 = 0.206
    private const val TOE_K2 = 0.03
    private const val TOE_K3 = (1 + TOE_K1) / (1 + TOE_K2)

    private fun toe(x: Double): Double {
        val a = TOE_K3 * x - TOE_K1
        return 0.5 * (a + sqrt(a * a + 4 * TOE_K2 * TOE_K3 * x))
    }

    private fun toeInv(x: Double): Double = (x * x + TOE_K1 * x) / (TOE_K3 * (x + TOE_K2))

    /** How far Okhsv scales a color so its line from black ends on P3's surface. */
    private fun hsvScale(lvt: Double, cvt: Double, h: Double): Double {
        val top = linearP3(Oklch(lvt, cvt, h)).max()
        return if (top > 1e-9) cbrt(1.0 / top) else 1.0
    }

    /** The most chroma Display P3 holds at lightness [l] and hue [h]. */
    fun maxChroma(l: Double, h: Double): Double = fit(Oklch(l, 0.5, h)).c

    // region Color spaces

    private val SRGB_TO_XYZ = doubleArrayOf(
        0.4123907993, 0.3575843394, 0.1804807884,
        0.2126390059, 0.7151686788, 0.0721923954,
        0.0193308187, 0.1191947798, 0.9505321522,
    )
    private val P3_TO_XYZ = doubleArrayOf(
        0.4865709486, 0.2656676932, 0.1982172852,
        0.2289745641, 0.6917385218, 0.0792869141,
        0.0, 0.0451133819, 1.0439443689,
    )
    // Björn Ottosson's linear sRGB to LMS, which takes white to equal cone responses; P3 reaches LMS through XYZ from it.
    private val SRGB_TO_LMS = doubleArrayOf(
        0.4122214708, 0.5363325363, 0.0514459929,
        0.2119034982, 0.6806995451, 0.1073969566,
        0.0883024619, 0.2817188376, 0.6299787005,
    )
    private val LMS_TO_LAB = doubleArrayOf(
        0.2104542553, 0.7936177850, -0.0040720468,
        1.9779984951, -2.4285922050, 0.4505937099,
        0.0259040371, 0.7827717662, -0.8086757660,
    )
    private val P3_TO_LMS = multiply(multiply(SRGB_TO_LMS, invert(SRGB_TO_XYZ)), P3_TO_XYZ)
    private val LMS_TO_P3 = invert(P3_TO_LMS)
    private val LAB_TO_LMS = invert(LMS_TO_LAB)

    /** sRGB's curve, which Display P3 shares: a channel 0 to 1 to linear light. */
    fun decode(v: Double): Double = if (v <= 0.04045) v / 12.92 else ((v + 0.055) / 1.055).pow(2.4)

    fun encode(v: Double): Double = if (v <= 0.0031308) v * 12.92 else 1.055 * v.pow(1 / 2.4) - 0.055

    private fun fromLinear(rgbToLms: DoubleArray, r: Double, g: Double, b: Double): Oklch {
        val lms = apply(rgbToLms, r, g, b)
        val lab = apply(LMS_TO_LAB, cbrt(lms[0]), cbrt(lms[1]), cbrt(lms[2]))
        val c = hypot(lab[1], lab[2])
        val h = if (c < 1e-7) 0.0 else (Math.toDegrees(atan2(lab[2], lab[1])) + 360.0) % 360.0
        return Oklch(lab[0], if (c < 1e-7) 0.0 else c, h)
    }

    /** Linear Display P3 for [color], unclamped: a channel under 0 or over 1 is outside P3. */
    fun linearP3(color: Oklch): DoubleArray {
        val a = color.c * cos(Math.toRadians(color.h))
        val b = color.c * sin(Math.toRadians(color.h))
        val lms = apply(LAB_TO_LMS, color.l, a, b)
        return apply(LMS_TO_P3, lms[0].pow(3), lms[1].pow(3), lms[2].pow(3))
    }

    /** [color] as Display P3's three channels, 0 to 1 on its curve, fitted first. */
    fun p3(color: Oklch): DoubleArray = linearP3(fit(color)).let { lin -> DoubleArray(3) { encode(lin[it].coerceIn(0.0, 1.0)) } }

    /** The color of Display P3's channels [r], [g], [b], 0 to 1 on its curve. */
    fun fromP3(r: Double, g: Double, b: Double): Oklch = fromLinear(P3_TO_LMS, decode(r), decode(g), decode(b))

    /** The color of sRGB's channels, 0 to 1 on its curve. */
    fun fromSrgb(r: Double, g: Double, b: Double): Oklch = fromLinear(SRGB_TO_LMS, decode(r), decode(g), decode(b))

    /** `#rrggbb` read as sRGB, as the web writes colors; null when it isn't one. */
    fun parse(hex: String): Oklch? {
        val digits = hex.trim().removePrefix("#")
        if (digits.length != 6) return null
        val v = digits.toIntOrNull(16) ?: return null
        return fromSrgb((v shr 16 and 0xFF) / 255.0, (v shr 8 and 0xFF) / 255.0, (v and 0xFF) / 255.0)
    }

    /** Whether P3 shows [color] as it is. */
    fun inGamut(color: Oklch): Boolean = linearP3(color).all { it >= -1e-6 && it <= 1 + 1e-6 }

    /** [color], with less chroma where P3 cannot show it, at the same lightness and hue. */
    fun fit(color: Oklch): Oklch {
        val l = color.l.coerceIn(0.0, 1.0)
        val c = color.c.coerceAtLeast(0.0)
        val start = Oklch(l, c, color.h)
        if (inGamut(start)) return start
        var low = 0.0
        var high = c
        repeat(24) {
            val mid = (low + high) / 2
            if (inGamut(Oklch(l, mid, color.h))) low = mid else high = mid
        }
        return Oklch(l, low, color.h)
    }

    /** The color [t] of the way from [a] to [b] in OKLCH, the short way round the hue. A gray takes the other's hue. */
    fun mix(a: Oklch, b: Oklch, t: Double): Oklch {
        val ha = if (a.c < 1e-4) b.h else a.h
        val hb = if (b.c < 1e-4) a.h else b.h
        var dh = (hb - ha) % 360.0
        if (dh > 180) dh -= 360 else if (dh < -180) dh += 360
        return Oklch(a.l + (b.l - a.l) * t, a.c + (b.c - a.c) * t, ((ha + dh * t) % 360.0 + 360.0) % 360.0)
    }

    /**
     * How far along the color curve the gradient is [t] of the way down,
     * for a middle color [bias] of the way down. The easing curve runs
     * from (0, 0) through (bias, 0.5) to (1, 1) as two cubic Béziers, in
     * Hermite form, that meet with one slope: each end leaves at its own
     * half's mean slope, and the join takes their harmonic mean, as
     * Fritsch and Carlson's monotone cubic does, so the curve never turns
     * back and nowhere grows steep. At a bias of 0.5 it is a straight line.
     */
    fun ease(t: Double, bias: Double): Double {
        val b = bias.coerceIn(BIAS_MIN, BIAS_MAX)
        val s1 = 0.5 / b; val s2 = 0.5 / (1.0 - b)
        val m = 2.0 / (1.0 / s1 + 1.0 / s2)
        val (x0, w, y0, m0, m1) = if (t <= b) listOf(0.0, b, 0.0, s1, m) else listOf(b, 1.0 - b, 0.5, m, s2)
        val x = ((t - x0) / w).coerceIn(0.0, 1.0)
        val x2 = x * x; val x3 = x2 * x
        val u = y0 * (2 * x3 - 3 * x2 + 1) + w * m0 * (x3 - 2 * x2 + x) + (y0 + 0.5) * (-2 * x3 + 3 * x2) + w * m1 * (x3 - x2)
        return u.coerceIn(0.0, 1.0)
    }

    /**
     * The gradient's color [t] of the way down, in gamut. With a middle
     * color it is the quadratic Bézier in OKLab from the top to the bottom
     * that passes through the middle half way along ([ease]), so it bends
     * through the middle color with no corner; without one it is [mix]. An
     * automatic one is Euclid's ramp ([Euclid.around]).
     */
    fun color(spec: Spec, t: Double): Oklch {
        if (!spec.gradient) return fit(spec.first)
        if (spec.auto) {
            val at = t.coerceIn(0.0, 1.0) * (spec.around.size - 1)
            val i = at.toInt().coerceAtMost(spec.around.size - 2)
            return fit(mix(spec.around[i], spec.around[i + 1], at - i))
        }
        val top = fit(spec.first); val bottom = fit(spec.bottom)
        val mid = spec.middle?.let(::fit) ?: return mix(top, bottom, t)
        val u = ease(t, spec.bias)
        fun lab(c: Oklch) = doubleArrayOf(c.l, c.c * cos(Math.toRadians(c.h)), c.c * sin(Math.toRadians(c.h)))
        val a = lab(top); val m = lab(mid); val b = lab(bottom)
        val v = DoubleArray(3) { k ->
            val handle = 2.0 * m[k] - (a[k] + b[k]) / 2.0
            (1 - u) * (1 - u) * a[k] + 2 * u * (1 - u) * handle + u * u * b[k]
        }
        val c = sqrt(v[1] * v[1] + v[2] * v[2])
        val h = if (c < 1e-6) mid.h else (Math.toDegrees(atan2(v[2], v[1])) + 360.0) % 360.0
        return fit(Oklch(v[0].coerceIn(0.0, 1.0), c, h))
    }

    // endregion

    // region Drawing

    /**
     * How far down the gradient the pixel at [x], [y] of a picture [w] by
     * [h] is: 0 is the top color, 1 the bottom. gradient.bitty.site's
     * radial gradient from a circle of radius 2w centered 2w above the
     * bottom edge's middle to the same circle h higher: the pixel's line is
     * the circle's lower arc, which sags at the sides.
     */
    fun rake(x: Double, y: Double, w: Int, h: Int): Double {
        val r = 2.0 * w
        val dx = x - w / 2.0
        val sag = r - sqrt((r * r - dx * dx).coerceAtLeast(0.0))
        val up = (h - y - sag) / h
        return (1.0 - up).coerceIn(0.0, 1.0)
    }

    /** The pixels to a dp taken for a picture [w] by [h] of a screen no one has described: a phone's 400 dp across, or a display's 720 down. */
    fun unit(w: Int, h: Int): Double = if (w > h) h / 720.0 else w / 400.0

    /** Steps of the gradient computed in OKLCH; between them it is linear in P3's channels, well under one 8-bit step. */
    const val STEPS = 1024

    /**
     * The picture, [w] by [h], as Display P3 pixels: four bytes each, red,
     * green, blue and 255, as a bitmap's memory holds them. [seed] fixes
     * the noise. [unit] is the picture's pixels to a dp of the screen it is
     * a picture of, which sizes a texture. It is asked between bands of rows
     * whether it is [stopped], and then throws a [CancellationException].
     */
    fun render(spec: Spec, w: Int, h: Int, seed: Long = 1L, unit: Double = unit(w, h), stopped: () -> Boolean = NEVER): ByteArray {
        val out = ByteArray(w * h * 4)
        if (!spec.gradient && !spec.lit) {
            val c = p3(spec.first)
            val r = (c[0] * 255).roundToInt().toByte(); val g = (c[1] * 255).roundToInt().toByte(); val b = (c[2] * 255).roundToInt().toByte()
            var p = 0
            for (i in 0 until w * h) { out[p++] = r; out[p++] = g; out[p++] = b; out[p++] = -1 }
            return out
        }
        var state = seed xor 0x5DEECE66DL
        if (state == 0L) state = 1L
        val noise = NOISE.toFloat()
        var p = 0
        bands(spec, w, h, unit, 255f, stopped) { colors, pixels ->
            for (i in 0 until pixels) {
                for (k in 0..2) {
                    // xorshift64: a fresh number for each channel, so the noise is a different color at every pixel.
                    state = state xor (state shl 13); state = state xor (state ushr 7); state = state xor (state shl 17)
                    val n = ((state ushr 40).toFloat() / (1 shl 24) - 0.5f) * noise
                    val v = colors[i * 3 + k] + n
                    out[p++] = (v + 0.5f).toInt().coerceIn(0, 255).toByte()
                }
                out[p++] = -1
            }
        }
        return out
    }

    /** Rows drawn at once, on every core. */
    internal const val BAND = 64

    /** For a drawing nothing stops. */
    val NEVER: () -> Boolean = { false }

    /** Ends a drawing that is [stopped]. Not called on a stream's threads, which would wrap what it throws. */
    internal fun check(stopped: () -> Boolean) { if (stopped()) throw CancellationException("the drawing was stopped") }

    /**
     * [spec]'s colors before their noise, three floats a pixel with a
     * channel's most being [full], given to [use] a band of rows at a time
     * from the top. The noise is one run of numbers, so it is added in order.
     */
    private inline fun bands(spec: Spec, w: Int, h: Int, unit: Double, full: Float, noinline stopped: () -> Boolean, use: (colors: FloatArray, pixels: Int) -> Unit) {
        val lut = ramp(spec).also { for (i in it.indices) it[i] *= full }
        val sags = sags(w)
        val painter = if (spec.lit) WallpaperTexture.Painter(spec, lut, w, h, unit, full, stopped) else null
        val colors = FloatArray(minOf(BAND, h) * w * 3)
        for (from in 0 until h step BAND) {
            check(stopped)
            val rows = minOf(BAND, h - from)
            IntStream.range(0, rows).parallel().forEach { row ->
                val y = from + row
                val fromBottom = h - (y + 0.5)
                val paint = painter?.Row()
                for (x in 0 until w) {
                    val at = (row * w + x) * 3
                    val t = (1.0 - (fromBottom - sags[x]) / h).coerceIn(0.0, 1.0) * STEPS
                    val i = t.toInt().coerceAtMost(STEPS - 1)
                    val f = (t - i).toFloat()
                    for (k in 0..2) colors[at + k] = lut[i * 3 + k] + (lut[(i + 1) * 3 + k] - lut[i * 3 + k]) * f
                    paint?.paint(colors, at, x, y, t / STEPS)
                }
            }
            use(colors, rows * w)
        }
    }

    /** How far each column's line of one color sags below the middle's, in a picture [w] wide: the arc of a screen [across] wide. */
    internal fun sags(w: Int, across: Double = w.toDouble()): DoubleArray {
        val r = 2.0 * across
        return DoubleArray(w) { x -> val dx = x + 0.5 - w / 2.0; r - sqrt((r * r - dx * dx).coerceAtLeast(0.0)) }
    }

    /**
     * The gradient's [STEPS] + 1 colors from top to bottom, as Display P3's
     * channels from 0 to 1, three floats each: what [render] and
     * [renderDeep] interpolate between, for a picture drawn elsewhere.
     */
    fun ramp(spec: Spec): FloatArray {
        val out = FloatArray((STEPS + 1) * 3)
        for (i in 0..STEPS) {
            val c = p3(color(spec, i / STEPS.toDouble()))
            for (k in 0..2) out[i * 3 + k] = c[k].toFloat()
        }
        return out
    }

    /** The deep picture's noise: triangular, its two halves each this wide in 10-bit steps, so it spans one 8-bit step either way. */
    const val DEEP_NOISE = 4.0

    /**
     * The picture, [w] by [h], as Display P3 pixels of 10 bits a channel,
     * each an int as `RGBA_1010102` packs it: red in the low ten bits,
     * then green, then blue, then two bits of alpha. Four times finer than
     * [render]'s steps, and the noise is triangular (the sum of two even
     * ones), the dither that leaves no trace of the steps behind it: a
     * 10-bit screen shows a gradient with no bands, and one that keeps
     * 8 bits still gets one step of noise to break them.
     */
    fun renderDeep(spec: Spec, w: Int, h: Int, seed: Long = 1L, unit: Double = unit(w, h)): IntArray {
        val out = IntArray(w * h)
        fun pack(r: Int, g: Int, b: Int) = r or (g shl 10) or (b shl 20) or (3 shl 30)
        if (!spec.gradient && !spec.lit) {
            val c = p3(spec.first)
            out.fill(pack((c[0] * 1023).roundToInt(), (c[1] * 1023).roundToInt(), (c[2] * 1023).roundToInt()))
            return out
        }
        var state = seed xor 0x5DEECE66DL
        if (state == 0L) state = 1L
        val noise = DEEP_NOISE.toFloat()
        val channel = IntArray(3)
        var p = 0
        bands(spec, w, h, unit, 1023f, NEVER) { colors, pixels ->
            for (i in 0 until pixels) {
                for (k in 0..2) {
                    state = state xor (state shl 13); state = state xor (state ushr 7); state = state xor (state shl 17)
                    // Two even numbers from one draw's two halves: their sum is triangular.
                    val a = ((state ushr 40) and 0xFFFFFF).toFloat() / (1 shl 24)
                    val b = ((state ushr 16) and 0xFFFFFF).toFloat() / (1 shl 24)
                    val n = (a + b - 1f) * noise
                    val v = colors[i * 3 + k] + n
                    channel[k] = (v + 0.5f).toInt().coerceIn(0, 1023)
                }
                out[p++] = pack(channel[0], channel[1], channel[2])
            }
        }
        return out
    }

    // endregion

    // region Keeping

    /**
     * The spec as one line: `solid` or `gradient`, then the colors as
     * L C H, then for a middle color `mid`, its L C H and its bias, then for a
     * texture `texture`, its key, its depth and its size, then for a curve
     * `curve`, its axis and its amount, then for a Highlight `reflect` and its
     * amount, then for a wash over the photo `wash`, its
     * blend's key, its amount, and its saturation where it is not 1,
     * and after that the photo's blur where that is not 1.
     */
    fun write(spec: Spec): String = buildString {
        append(if (spec.gradient) "gradient" else "solid")
        append(' ').append(lch(spec.first))
        spec.second?.let { append(' ').append(lch(it)) }
        spec.mid?.takeIf { spec.second != null }?.let { append(" mid ").append(lch(it)).append(' ').append("%.3f".format(java.util.Locale.ROOT, spec.bias)) }
        spec.texture?.let { append(" texture ").append(it.kind.key).append(' ').append("%.3f %.3f".format(java.util.Locale.ROOT, it.depth, it.size)) }
        spec.curve?.let { append(" curve ").append(it.axis.key).append(' ').append("%.3f".format(java.util.Locale.ROOT, it.amount)) }
        spec.reflect?.takeIf { it > 0.0 }?.let { append(" reflect ").append("%.3f".format(java.util.Locale.ROOT, it)) }
        spec.wash?.let {
            append(" wash ").append(it.blend.key).append(' ').append("%.3f".format(java.util.Locale.ROOT, it.amount))
            if (it.saturation != 1.0 || it.blur != 1.0) append(' ').append("%.3f".format(java.util.Locale.ROOT, it.saturation))
            if (it.blur != 1.0) append(' ').append("%.3f".format(java.util.Locale.ROOT, it.blur))
        }
    }

    /** The spec a line keeps; null when it isn't one. A texture this version doesn't know is left out, and its colors kept. */
    fun read(text: String): Spec? = runCatching {
        val all = text.trim().split(Regex("\\s+"))
        val at = all.indexOf("wash")
        // The words before [key], and those after it where it is there.
        fun List<String>.cut(key: String) = indexOf(key).let { i -> if (i < 0) this to null else subList(0, i) to drop(i + 1) }
        val (bent, reflected) = (if (at < 0) all else all.subList(0, at)).cut("reflect")
        val (surfaced, curved) = bent.cut("curve")
        val (before, textured) = surfaced.cut("texture")
        val texture = textured?.let { parts ->
            if (parts.size != 3) return null
            val depth = parts[1].toDouble().coerceIn(0.0, 1.0); val size = parts[2].toDouble().coerceIn(WallpaperTexture.SIZE_MIN, WallpaperTexture.SIZE_MAX)
            WallpaperTexture.Kind.entries.firstOrNull { it.key == parts[0] }?.let { WallpaperTexture.Texture(it, depth, size) }
        }
        val curve = curved?.let { parts ->
            val axis = WallpaperCurve.Axis.entries.firstOrNull { it.key == parts.firstOrNull() }
            if (parts.size != 2 || axis == null) return null
            WallpaperCurve.Curve(axis, parts[1].toDouble().coerceIn(WallpaperCurve.AMOUNT_MIN, WallpaperCurve.AMOUNT_MAX))
        }
        val reflect = reflected?.let { if (it.size != 1) return null else it[0].toDouble().coerceIn(0.0, 1.0) }
        val midAt = before.indexOf("mid")
        val parts = if (midAt < 0) before else before.subList(0, midAt)
        val midNumbers = if (midAt < 0) null else before.drop(midAt + 1).map { it.toDouble() }.also { if (it.size != 4) return null }
        val wash = if (at < 0) null else {
            val blend = PhotoWash.Blend.entries.firstOrNull { it.key == all.getOrNull(at + 1) } ?: return null
            PhotoWash.Wash(
                blend,
                all.getOrNull(at + 2)?.toDouble()?.coerceIn(0.0, 1.0) ?: blend.amount,
                all.getOrNull(at + 3)?.toDouble()?.coerceIn(PhotoWash.SATURATION_MIN, PhotoWash.SATURATION_MAX) ?: 1.0,
                all.getOrNull(at + 4)?.toDouble()?.coerceIn(PhotoWash.BLUR_MIN, PhotoWash.BLUR_MAX) ?: 1.0,
            )
        }
        val gradient = when (parts[0]) { "gradient" -> true; "solid" -> false; else -> return null }
        val numbers = parts.drop(1).map { it.toDouble() }
        if (numbers.size != 3 && numbers.size != 6) return null
        Spec(
            Oklch(numbers[0], numbers[1], numbers[2]), gradient, if (numbers.size == 6) Oklch(numbers[3], numbers[4], numbers[5]) else null, wash,
            midNumbers?.let { Oklch(it[0], it[1], it[2]) }, midNumbers?.get(3)?.coerceIn(BIAS_MIN, BIAS_MAX) ?: 0.5, texture, curve, reflect,
        )
    }.getOrNull()

    private fun lch(c: Oklch) = "%.5f %.5f %.3f".format(java.util.Locale.ROOT, c.l, c.c, c.h)

    // endregion

    // region 3 by 3 matrices, row by row

    private fun apply(m: DoubleArray, x: Double, y: Double, z: Double) = doubleArrayOf(
        m[0] * x + m[1] * y + m[2] * z,
        m[3] * x + m[4] * y + m[5] * z,
        m[6] * x + m[7] * y + m[8] * z,
    )

    private fun multiply(a: DoubleArray, b: DoubleArray) = DoubleArray(9) { i ->
        val row = i / 3; val col = i % 3
        a[row * 3] * b[col] + a[row * 3 + 1] * b[3 + col] + a[row * 3 + 2] * b[6 + col]
    }

    private fun invert(m: DoubleArray): DoubleArray {
        val (a, b, c, d, e) = m
        val f = m[5]; val g = m[6]; val h = m[7]; val i = m[8]
        val det = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
        require(abs(det) > 1e-12)
        return doubleArrayOf(
            (e * i - f * h) / det, (c * h - b * i) / det, (b * f - c * e) / det,
            (f * g - d * i) / det, (a * i - c * g) / det, (c * d - a * f) / det,
            (d * h - e * g) / det, (b * g - a * h) / det, (a * e - b * d) / det,
        )
    }

    // endregion
}
