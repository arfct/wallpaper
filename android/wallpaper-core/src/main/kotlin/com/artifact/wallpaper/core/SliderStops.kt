package com.artifact.wallpaper.core

import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * A slider from [from] to [to], in whole percents, and its [stops], which
 * a finger near one goes to. A keyboard or a screen reader moves by whole
 * percents and isn't caught.
 */
data class SliderStops(val from: Int, val to: Int, val stops: List<Int>) {
    /** How far along the slider [percent] is, 0 to 1. */
    fun along(percent: Double): Double = ((percent - from) / (to - from)).coerceIn(0.0, 1.0)

    /** The percent a finger [along] the slider, 0 to 1, puts it at: a stop within [CATCH] of it, or the nearest whole one. */
    fun caught(along: Double): Int {
        val near = stops.minByOrNull { abs(along(it.toDouble()) - along) }
        // The last bit of a division must not leave out a finger right at the end of the catch.
        if (near != null && abs(along(near.toDouble()) - along) <= CATCH + 1e-9) return near
        return whole(from + along * (to - from))
    }

    /** The nearest whole percent on the slider. */
    fun whole(percent: Double): Int = percent.roundToInt().coerceIn(from, to)

    /** Whether going from [was] to [now] enters a stop. */
    fun enters(was: Int, now: Int): Boolean = now != was && now in stops

    companion object {
        /** How near a stop catches, as a share of the slider's length. */
        const val CATCH = 0.03

        /** Photo strength, texture depth and highlight strength. */
        val AMOUNT = SliderStops(0, 100, listOf(0, 25, 50, 75, 100))
        val SIZE = SliderStops(50, 200, listOf(50, 100, 150, 200))
        /** How much of its own blur a texture has over a photo. */
        val BLUR = SliderStops(0, 200, listOf(0, 50, 100, 150, 200))
        val CURVE = SliderStops(-100, 100, listOf(-100, -50, 0, 50, 100))
        val MIDDLE = SliderStops(25, 75, listOf(25, 50, 75))
    }
}
