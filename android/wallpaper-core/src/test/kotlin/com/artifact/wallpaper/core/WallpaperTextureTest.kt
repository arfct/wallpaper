package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.ColorWallpaper.Oklch
import com.artifact.wallpaper.core.ColorWallpaper.Spec
import com.artifact.wallpaper.core.WallpaperTexture.Kind
import com.artifact.wallpaper.core.WallpaperTexture.Light
import com.artifact.wallpaper.core.WallpaperTexture.Texture
import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class WallpaperTextureTest {
    private val light = Oklch(0.85, 0.1, 90.0)
    private val dark = Oklch(0.35, 0.1, 280.0)

    @Test
    fun everyTextureReadsAndLeansNoWayOverall() {
        for (kind in Kind.entries) {
            val tile = WallpaperTexture.tile(Texture(kind), 2.0, 600, 600)
            for (k in 0..1) {
                val mean = (k until tile.values.size step 3).sumOf { tile.values[it].toDouble() } / (tile.w * tile.h)
                assertEquals(0.0, mean, 0.02, "$kind $k")
            }
        }
    }

    @Test
    fun noPixelLeansFurtherThanAllTheWay() {
        for (kind in Kind.entries) {
            val tile = WallpaperTexture.tile(Texture(kind), 3.0, 400, 600)
            for (i in tile.values.indices step 3) assertTrue(Math.hypot(tile.values[i].toDouble(), tile.values[i + 1].toDouble()) <= 1 + 1e-5, "$kind at $i")
        }
    }

    @Test
    fun theLightIsWhereTheGradientIsLightest() {
        assertEquals(-WallpaperTexture.RAKE, Light(Spec(light)).place, 1e-9)
        assertEquals(-WallpaperTexture.RAKE, Light(Spec(light, true, dark)).place, 1e-9)
        assertEquals(1 + WallpaperTexture.RAKE, Light(Spec(dark, true, light)).place, 1e-9)
        assertEquals(0.5, Light(Spec(dark, true, dark, mid = light)).place, 0.01)
    }

    @Test
    fun aSlopeTurnsWithTheLight() {
        val up = floatArrayOf(0f, -1f, 0f)
        fun face(spec: Spec, t: Double) = WallpaperTexture.face(up, 0, t, 0.0, Light(spec).place, 1.0)
        assertTrue(face(Spec(light, true, dark), 0.5) > 0.9f)
        assertTrue(face(Spec(dark, true, light), 0.5) < -0.9f)
        val middle = Spec(dark, true, dark, mid = light)
        assertTrue(face(middle, 0.9) > 0.9f && face(middle, 0.1) < -0.9f)
    }

    @Test
    fun litIsLighterAndShadeDarkerDownEveryGradient() {
        for (spec in listOf(Spec(light, true, dark), Spec(Oklch(0.0, 0.0, 0.0)), Spec(Oklch(1.0, 0.0, 0.0)), Spec(dark, true, dark, mid = light))) {
            val from = Light(spec)
            for (i in 0..WallpaperTexture.STEPS) {
                val l = ColorWallpaper.color(spec, i / WallpaperTexture.STEPS.toDouble()).l
                assertTrue(from.lit(i).l >= l - 1e-9 || l > 0.99, "lit $i")
                assertTrue(from.shade(i).l <= l + 1e-9, "shade $i")
            }
        }
    }

    @Test
    fun aFlatTextureIsTheGradient() {
        val spec = Spec(light, true, dark)
        assertArrayEquals(ColorWallpaper.render(spec, 40, 60), ColorWallpaper.render(spec.copy(texture = Texture(Kind.Damask, 0.0)), 40, 60))
        assertArrayEquals(ColorWallpaper.renderDeep(spec, 40, 60), ColorWallpaper.renderDeep(spec.copy(texture = Texture(Kind.Damask, 0.0)), 40, 60))
    }

    @Test
    fun aTexturesMiddleStaysAtTheScreens() {
        for (kind in Kind.entries) for (size in listOf(0.5, 0.77, 1.0, 1.31, 2.0)) for ((w, h) in listOf(1080 to 2400, 1081 to 2399, 60 to 80)) {
            val tile = WallpaperTexture.tile(Texture(kind, size = size), 1.0, w, h)
            val (x, y) = WallpaperTexture.start(kind, tile, w, h)
            assertTrue(x in 0 until tile.w && y in 0 until tile.h)
            // How far the picture's middle is from the tile's, the short way round: under a pixel, since the start is whole.
            fun off(at: Double, middle: Double, n: Int) = Math.abs(Math.IEEEremainder(at - middle, n.toDouble()))
            assertTrue(off(x + w / 2.0, tile.w / 2.0, tile.w) < 1, "$kind $size across")
            assertTrue(off(y + h / 2.0, tile.h * kind.middle, tile.h) < 1, "$kind $size down")
        }
    }

    /** Bent, more of the sheet shows, and an irregular texture is drawn that far, so it repeats nowhere. */
    @Test
    fun anIrregularTextureReachesPastAllThatShows() {
        val (w, h) = 91 to 160
        for (axis in WallpaperCurve.Axis.entries) for (amount in listOf(-1.0, -0.4, 0.0, 0.5, 1.0)) {
            val curve = WallpaperCurve.Curve(axis, amount)
            val tile = WallpaperTexture.tile(Texture(Kind.Hammered), 0.5, w, h, curve)
            val on = WallpaperCurve.sheet(curve, w, h)?.finder()
            val spot = DoubleArray(4)
            for (y in 0..h) for (x in 0..w) {
                if (on != null) on.spot(x.toDouble(), y.toDouble(), spot) else { spot[0] = x - w / 2.0; spot[1] = y - h / 2.0 }
                assertTrue(Math.abs(spot[0]) + 1 <= tile.w / 2.0 && Math.abs(spot[1]) + 1 <= tile.h / 2.0, "$axis $amount at $x $y")
            }
        }
    }

    @Test
    fun aTextureIsKeptOnTheLine() {
        val spec = Spec(light, true, dark, mid = light, bias = 0.4, texture = Texture(Kind.Linen, 0.35, 1.5))
        assertEquals(spec, ColorWallpaper.read(ColorWallpaper.write(spec)))
        val line = "gradient 0.70000 0.15000 60.000"
        assertEquals(ColorWallpaper.read(line), ColorWallpaper.read("$line texture tweed 0.500 1.000"))
        assertNull(ColorWallpaper.read("$line texture linen"))
        assertNull(ColorWallpaper.read("$line texture linen 0.5 x"))
    }
}
