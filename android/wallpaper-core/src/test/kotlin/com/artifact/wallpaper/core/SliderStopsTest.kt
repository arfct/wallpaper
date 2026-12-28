package com.artifact.wallpaper.core

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class SliderStopsTest {
    @Test
    fun theStopsAreThePlans() {
        assertEquals(SliderStops(0, 100, listOf(0, 25, 50, 75, 100)), SliderStops.AMOUNT)
        assertEquals(SliderStops(50, 200, listOf(50, 100, 150, 200)), SliderStops.SIZE)
        assertEquals(SliderStops(-100, 100, listOf(-100, -50, 0, 50, 100)), SliderStops.CURVE)
        assertEquals(SliderStops(25, 75, listOf(25, 50, 75)), SliderStops.MIDDLE)
        // The sliders end where the drawing's own numbers do.
        assertEquals(WallpaperTexture.SIZE_MIN * 100, SliderStops.SIZE.from.toDouble())
        assertEquals(WallpaperTexture.SIZE_MAX * 100, SliderStops.SIZE.to.toDouble())
        assertEquals(ColorWallpaper.BIAS_MIN * 100, SliderStops.MIDDLE.from.toDouble())
        assertEquals(ColorWallpaper.BIAS_MAX * 100, SliderStops.MIDDLE.to.toDouble())
        assertEquals(WallpaperCurve.AMOUNT_MIN * 100, SliderStops.CURVE.from.toDouble())
    }

    @Test
    fun aStopCatchesWithinThreeHundredthsOfTheLength() {
        for (slider in listOf(SliderStops.AMOUNT, SliderStops.SIZE, SliderStops.CURVE, SliderStops.MIDDLE)) for (stop in slider.stops) {
            val at = slider.along(stop.toDouble())
            for (off in listOf(-0.03, -0.015, 0.0, 0.015, 0.03)) if (at + off in 0.0..1.0) assertEquals(stop, slider.caught(at + off), "$stop at $off")
        }
        assertEquals(46, SliderStops.AMOUNT.caught(0.46))
        assertEquals(54, SliderStops.AMOUNT.caught(0.54))
        // 3% of the size's length is 4.5%, and of the curve's 6%.
        assertEquals(105, SliderStops.SIZE.caught(SliderStops.SIZE.along(105.0)))
        assertEquals(100, SliderStops.SIZE.caught(SliderStops.SIZE.along(104.0)))
        assertEquals(-7, SliderStops.CURVE.caught(SliderStops.CURVE.along(-7.0)))
        assertEquals(0, SliderStops.CURVE.caught(SliderStops.CURVE.along(-6.0)))
    }

    @Test
    fun betweenStopsItIsAWholePercent() {
        assertEquals(37, SliderStops.AMOUNT.caught(0.3683))
        assertEquals(37, SliderStops.AMOUNT.whole(36.83))
        assertEquals(49, SliderStops.AMOUNT.whole(49.2))
        assertEquals(200, SliderStops.SIZE.whole(260.0))
    }

    @Test
    fun aTickIsForEnteringAStop() {
        val slider = SliderStops.AMOUNT
        assertTrue(slider.enters(46, 50))
        assertTrue(slider.enters(25, 50))
        assertFalse(slider.enters(50, 50))
        assertFalse(slider.enters(50, 54))
    }
}
