package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.ColorWallpaper.Oklch
import com.artifact.wallpaper.core.ColorWallpaper.Point
import com.artifact.wallpaper.core.ColorWallpaper.Spec
import com.artifact.wallpaper.core.WallpaperTexture.Kind
import com.artifact.wallpaper.core.WallpaperTexture.Texture
import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

/** A light that was put somewhere. The Swift `WallpaperLightTests` is the same. */
class WallpaperLightTest {
    private val w = 80
    private val h = 160

    private fun spec(light: Point?) = Spec(Oklch(0.5, 0.1, 280.0), texture = Texture(Kind.Hammered), reflect = 0.6, light = light)

    /** The mean value of the quarter of a picture at [right] and [low]. */
    private fun mean(px: ByteArray, right: Boolean, low: Boolean): Double {
        var sum = 0L
        for (y in (if (low) h / 2 else 0) until (if (low) h else h / 2)) for (x in (if (right) w / 2 else 0) until (if (right) w else w / 2))
            for (k in 0..2) sum += px[(y * w + x) * 4 + k].toInt() and 0xFF
        return sum / (w * h / 4 * 3.0)
    }

    /** Whether each quarter of what [draw] makes is lightest with the light in it. */
    private fun follows(draw: (Spec) -> ByteArray) {
        val sides = listOf(false, true)
        val quarters = sides.flatMap { r -> sides.map { r to it } }
        val drawn = quarters.associateWith { (r, l) -> draw(spec(Point(if (r) 0.75 else 0.25, if (l) 0.75 else 0.25))) }
        for (own in quarters) for (other in quarters - own) assertTrue(mean(drawn[own]!!, own.first, own.second) > mean(drawn[other]!!, own.first, own.second) + 2, "$own over $other")
    }

    @Test
    fun aQuarterIsLightestWithTheLightInIt() = follows { ColorWallpaper.render(it, w, h, unit = 0.4) }

    @Test
    fun aPhotoIsLitThereToo() {
        val gray = ByteArray(w * h * 4) { if (it % 4 == 3) -1 else 120 }
        follows { PhotoWash.draw(gray, w, h, it, w, h, unit = 0.4) }
    }

    /** A picture wider than its screen, made to slide, has the light where the screen in its middle does. */
    @Test
    fun theLightIsPlacedOnTheScreen() {
        val gray = ByteArray(w * h * 4) { if (it % 4 == 3) -1 else 120 }
        val wide = ByteArray(2 * w * h * 4) { if (it % 4 == 3) -1 else 120 }
        val spec = spec(Point(0.25, 0.4)).copy(texture = null, curve = WallpaperCurve.Curve(WallpaperCurve.Axis.Vertical))
        val own = PhotoWash.draw(gray, w, h, spec, w, h, unit = 0.4)
        val cut = PhotoWash.draw(wide, 2 * w, h, spec, 2 * w, h, unit = 0.4, across = w.toDouble())
        for (y in 0 until h) for (x in 0 until w) assertEquals(own[(y * w + x) * 4].toDouble(), cut[(y * 2 * w + x + w / 2) * 4].toDouble(), 1.0, "$x $y")
    }

    @Test
    fun itGoesWithTheSurfaceAndNotTheLine() {
        val spec = spec(Point(0.2, 0.3))
        assertEquals(ColorWallpaper.write(spec(null)), ColorWallpaper.write(spec))
        assertNull(ColorWallpaper.read(ColorWallpaper.write(spec))!!.light)
        assertEquals(spec.light, WallpaperPalettes.apply(listOf(Oklch(0.8, 0.1, 20.0), Oklch(0.3, 0.1, 20.0)), spec).light)
        assertEquals(spec.light, spec.copy(gradient = true).swapped.light)
    }

    @Test
    fun aLightWithNoSurfaceDrawsAsBefore() {
        val spec = Spec(Oklch(0.7, 0.1, 60.0), gradient = true)
        assertArrayEquals(ColorWallpaper.render(spec, w, h), ColorWallpaper.render(spec.copy(light = Point(0.2, 0.3)), w, h))
    }

    @Test
    fun aPlaceIsKept() {
        assertEquals(Point(0.25, 0.75), Point.read(Point(0.25, 0.75).write()))
        assertEquals(Point(1.0, 0.0), Point.read("1.5 -2"))
        for (text in listOf("", "0.5", "0.5 x", "0.5 0.5 0.5", "NaN 0.5")) assertNull(Point.read(text), text)
    }
}
