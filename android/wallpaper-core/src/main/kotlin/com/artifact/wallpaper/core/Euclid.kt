package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.ColorWallpaper.Oklch
import kotlin.math.abs
import kotlin.math.cbrt
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sin

/**
 * Euclid's ramps (arfct/quantum, `palette/euclid-palette.json`), for any
 * hue: the nineteen steps from the 50 to the 950 that Quicksilver
 * Wallpaper's color picker offers beside its strip of hues.
 *
 * A step's lightness is the ladder's, moved to the lightness at which the
 * color has the luminance of the gray at that step. Its hue is the ramp's
 * at the 500, bent toward red or blue as it darkens. Its chroma is a share
 * of the most Display P3 holds at that lightness and hue: one bell over
 * the ladder, a quadratic in the step, times a light and a dark number of
 * the family's own, and never more near white than [cap] allows.
 *
 * Euclid has twenty families with a hue; a hue between two of them takes
 * numbers between theirs. Amber's and yellow's own pivots and bends and
 * cyan's bend are Euclid's hand adjustments and are left out, so those
 * three ramps are near Euclid's rather than on it.
 */
object Euclid {
    /** The steps of a ramp, lightest first. */
    val STEPS: List<Int> = (1..19).map { it * 50 }

    /** `ladder`: the lightness of the gray at each step. */
    val LADDER = doubleArrayOf(
        0.982, 0.9543, 0.926, 0.8971, 0.8673, 0.8368, 0.8053, 0.7728, 0.7393, 0.7045,
        0.6683, 0.6305, 0.5909, 0.549, 0.5044, 0.4566, 0.4044, 0.3486, 0.2631,
    )

    /** `bell.c`: the share of P3's chroma over the ladder, as a quadratic in a step's place from 0 at the 50 to 1 at the 950. */
    val BELL = doubleArrayOf(0.8264, 0.6673, -0.6412)

    /** `chromaCap`: the most chroma near white, [CAP_A] · (1 − L)^[CAP_P]. */
    const val CAP_A = 0.915
    const val CAP_P = 0.871

    /**
     * `bend.tint.coef`: the degrees a hue turns between a ramp's 500 and
     * its 50, a series like [ColorWallpaper.SHADE_BEND]. Euclid holds its
     * tints at the 500's hue (`hueBend.tint` 0 in `palette/spec.json`), so
     * [TINT] is 0 and this turns nothing until that changes.
     */
    val TINT_BEND = doubleArrayOf(3.629, 6.862, -5.112, 3.599, -9.756, 1.269, -2.087, -6.879)
    const val TINT = 0.0

    /**
     * One of Euclid's families: its [hue] at the 500, its [light] and
     * [dark] shares against the bell (`envelope`, times `chromaScale`), and
     * [shade], the chroma multiplier its 950 reaches (`shadeChroma`).
     */
    data class Family(val name: String, val hue: Double, val light: Double, val dark: Double, val shade: Double = 1.0)

    /** The families with a hue, in the order of their hues. */
    val FAMILIES = listOf(
        Family("rose", 16.44, 0.842, 0.933),
        Family("red", 29.53, 0.829 * 0.9593, 0.883 * 0.9593),
        Family("orange", 47.6, 0.904, 0.956),
        Family("amber", 77.81, 0.962 * 0.8838, 0.976 * 0.8838, 1.3),
        Family("yellow", 98.32, 0.98, 0.96),
        Family("chartreuse", 120.0, 0.942, 1.135),
        Family("lime", 130.85, 0.889, 0.931),
        Family("green", 143.58, 0.71, 0.78, 1.3),
        Family("emerald", 162.48, 0.707, 0.836, 1.3),
        Family("teal", 182.5, 0.753, 0.822, 1.3),
        Family("cyan", 210.22, 0.92, 0.832, 1.3),
        Family("sky", 233.02, 0.979 * 0.8475, 0.869 * 0.8475),
        Family("blue", 246.0, 1.009, 0.916),
        Family("cobalt", 259.82, 0.997, 0.851),
        Family("indigo", 268.0, 1.002, 0.896),
        Family("iris", 281.02, 1.009, 0.922),
        Family("violet", 292.72, 0.994, 0.985),
        Family("purple", 303.9, 1.015, 0.991),
        Family("fuchsia", 322.15, 0.976, 0.961),
        Family("pink", 354.31, 0.734, 0.898),
    )

    /** The family a ramp of hue [h] at its 500 is: Euclid's own at its hue, and between two of them their numbers mixed by hue. */
    fun family(h: Double): Family {
        val hue = norm(h)
        val next = FAMILIES.firstOrNull { it.hue > hue } ?: FAMILIES.first()
        val prev = FAMILIES.lastOrNull { it.hue <= hue } ?: FAMILIES.last()
        val span = norm(next.hue - prev.hue).takeIf { it > 0 } ?: 360.0
        val u = norm(hue - prev.hue) / span
        fun mix(a: Double, b: Double) = a + (b - a) * u
        return Family(if (u < 0.5) prev.name else next.name, hue, mix(prev.light, next.light), mix(prev.dark, next.dark), mix(prev.shade, next.shade))
    }

    private fun index(step: Int): Int = (step / 50 - 1).coerceIn(0, STEPS.size - 1)

    /** How far [step] is from the 500 by the ladder's lightness: 0 at the 500, 1 at the 950, -1 at the 50. */
    fun position(step: Int): Double = position(LADDER[index(step)])

    /** [position] of a gray of lightness [l], between steps too. Past either end of the ladder it stays at that end. */
    fun position(l: Double): Double {
        val pivot = ColorWallpaper.PIVOT_L
        return (if (l < pivot) (pivot - l) / (pivot - LADDER.last()) else -(l - pivot) / (LADDER.first() - pivot)).coerceIn(-1.0, 1.0)
    }

    /** The bell at [step]: 1 at its peak, near the 600. */
    fun bell(step: Int): Double = bell(LADDER[index(step)])

    /** [bell] at a gray of lightness [l], its place in line between the two steps it is between. */
    fun bell(l: Double): Double {
        val below = LADDER.indexOfFirst { it <= l }
        val i = when (below) { -1 -> LADDER.size - 1.0; 0 -> 0.0; else -> below - (l - LADDER[below]) / (LADDER[below - 1] - LADDER[below]) }
        val t = i / (STEPS.size - 1.0)
        return BELL[0] + BELL[1] * t + BELL[2] * t * t
    }

    /** The share of P3's chroma [family] has at [step]: the bell times its light number, turning to its dark one below the 500. */
    fun share(family: Family, step: Int): Double = share(family, LADDER[index(step)])

    private fun share(family: Family, l: Double): Double {
        val shade = position(l).coerceAtLeast(0.0)
        return bell(l) * (family.light + (family.dark - family.light) * shade) * (1 + (family.shade - 1) * shade)
    }

    /** The most chroma Euclid gives a color of lightness [l]: it binds near white. */
    fun cap(l: Double): Double = CAP_A * (1 - l).coerceAtLeast(0.0).pow(CAP_P)

    /** The degrees the hue of a ramp of [hue] at its 500 has turned by [step]. */
    fun bend(hue: Double, step: Int): Double = bend(hue, LADDER[index(step)])

    private fun bend(hue: Double, l: Double): Double {
        val pos = position(l)
        val amount = abs(pos).pow(ColorWallpaper.BEND_EASE)
        return if (pos >= 0) ColorWallpaper.shadeBend(hue) * amount else series(TINT_BEND, hue) * TINT * amount
    }

    /**
     * The hue at its 500 of the ramp that has hue [h] at a gray of lightness
     * [l]: [bend] undone. A hue and its bend together always rise with the
     * hue, and no bend is as much as [MOST_BEND], so halving finds it.
     */
    private fun unbend(h: Double, l: Double): Double {
        var low = h - MOST_BEND
        var high = h + MOST_BEND
        repeat(40) { val mid = (low + high) / 2; if (mid + bend(mid, l) < h) low = mid else high = mid }
        return norm((low + high) / 2)
    }

    private const val MOST_BEND = 40.0

    /** A color's luminance (CIE Y), white's being 1. */
    fun luminance(color: Oklch): Double {
        val p3 = ColorWallpaper.linearP3(color)
        return 0.2289745641 * p3[0] + 0.6917385218 * p3[1] + 0.0792869141 * p3[2]
    }

    /** The color at [step] of the ramp whose 500 has hue [hue]. */
    fun step(hue: Double, step: Int): Oklch {
        val family = family(hue)
        val h = norm(family.hue + bend(family.hue, step))
        val share = share(family, step)
        fun chroma(l: Double): Double { val most = ColorWallpaper.maxChroma(l, h); return minOf(share * most, most, cap(l)) }
        // The lightness at which the color is as luminous as the gray at this step. Luminance rises with lightness.
        val target = luminance(Oklch(LADDER[index(step)], 0.0, 0.0))
        var low = 0.0
        var high = 1.0
        repeat(24) {
            val mid = (low + high) / 2
            if (luminance(Oklch(mid, chroma(mid), h)) < target) low = mid else high = mid
        }
        val l = (low + high) / 2
        return Oklch(l, chroma(l), h)
    }

    /** How far [around] reaches each way, in the lightness of the gray as luminous: about four steps. */
    const val AROUND = 0.15

    /** The colors [around] gives each side of the one in the middle. */
    const val SIDE = 16

    /**
     * The piece of a ramp that [color] is the middle of, lightest first:
     * from [AROUND] lighter to [AROUND] darker, measured as the ladder is,
     * by the gray as luminous. Lightness, hue and chroma go as Euclid's do
     * between its steps. A color that is on no ramp is taken as a share of
     * the one through its hue, more or less vivid than Euclid all along. Near
     * white or black that side is shorter, and [color] is still the middle.
     */
    fun around(color: Oklch): List<Oklch> {
        val middle = ColorWallpaper.fit(color)
        val gray = cbrt(luminance(middle).coerceIn(0.0, 1.0))
        val hue = unbend(middle.h, gray)
        val family = family(hue)
        fun chroma(at: Double, l: Double, h: Double): Double = minOf(share(family, at) * ColorWallpaper.maxChroma(l, h), cap(l))
        val own = chroma(gray, middle.l, middle.h)
        val scale = if (own > 1e-6) middle.c / own else 0.0
        fun at(g: Double): Oklch {
            val h = norm(hue + bend(hue, g))
            fun made(l: Double) = Oklch(l, minOf(scale * chroma(g, l, h), ColorWallpaper.maxChroma(l, h)), h)
            val target = g * g * g
            var low = 0.0
            var high = 1.0
            repeat(24) { val mid = (low + high) / 2; if (luminance(made(mid)) < target) low = mid else high = mid }
            return made((low + high) / 2)
        }
        val top = minOf(gray + AROUND, 1.0); val bottom = maxOf(gray - AROUND, 0.0)
        return List(2 * SIDE + 1) { i ->
            val u = i / SIDE.toDouble()
            if (i == SIDE) middle else if (i < SIDE) at(top + (gray - top) * u) else at(gray + (bottom - gray) * (u - 1))
        }
    }

    /** The ramp whose 500 has hue [hue], from its 50 to its 950. */
    fun ramp(hue: Double): List<Oklch> = STEPS.map { step(hue, it) }

    /** A step of a ramp: the ramp's hue at its 500, and the step. */
    data class Place(val hue: Double, val step: Int)

    /**
     * The ramp and step [color] is, or null when it is on none: the step
     * whose gray is as luminous, on the ramp whose bend brings its hue to
     * [color]'s there, when that step has [color]'s chroma too.
     */
    fun locate(color: Oklch): Place? {
        if (color.c < 0.004) return null
        val y = luminance(color)
        val step = STEPS.minBy { abs(luminance(Oklch(LADDER[index(it)], 0.0, 0.0)) - y) }
        val hue = unbend(color.h, LADDER[index(step)])
        val there = step(hue, step)
        val turn = abs(((there.h - color.h + 540.0) % 360.0) - 180.0)
        return if (abs(there.l - color.l) < 0.003 && abs(there.c - color.c) < 0.003 && turn < 0.5) Place(hue, step) else null
    }

    private fun series(coef: DoubleArray, h: Double): Double {
        val th = Math.toRadians(h)
        var sum = 0.0
        for (n in 1..coef.size / 2) sum += coef[2 * n - 2] * cos(n * th) + coef[2 * n - 1] * sin(n * th)
        return sum
    }

    private fun norm(h: Double): Double = (h % 360.0 + 360.0) % 360.0
}
