package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.ColorWallpaper.Oklch
import com.artifact.wallpaper.core.ColorWallpaper.Spec
import com.artifact.wallpaper.core.WallpaperCurve.Axis
import com.artifact.wallpaper.core.WallpaperCurve.Curve
import com.artifact.wallpaper.core.WallpaperTexture.Kind
import com.artifact.wallpaper.core.WallpaperTexture.Texture
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sin
import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class WallpaperCurveTest {
    private val light = Oklch(0.8, 0.0, 0.0)
    private val dark = Oklch(0.4, 0.0, 0.0)
    private val gray = Spec(light, true, dark)
    private val w = 60
    private val h = 90

    private fun flat(v: Int, w: Int = this.w, h: Int = this.h) = ByteArray(w * h * 4) { v.toByte() }
    private fun reds(px: ByteArray) = (px.indices step 4).map { px[it].toInt() and 0xFF }

    @Test
    fun aCurveAndAHighlightAreKeptOnTheLine() {
        val line = "gradient 0.80000 0.00000 0.000 0.40000 0.00000 0.000 mid 0.60000 0.10000 20.000 0.400 texture seeded 0.700 1.000 curve horizontal -0.400 reflect 0.500 wash duotone 0.800 1.250"
        val spec = ColorWallpaper.read(line)!!
        assertEquals(Curve(Axis.Horizontal, -0.4), spec.curve)
        assertEquals(0.5, spec.reflect)
        assertEquals(line, ColorWallpaper.write(spec))
        assertEquals(1.0, ColorWallpaper.read("solid 0.5 0.1 20 curve pillow 3")!!.curve!!.amount)
        // A Highlight of nothing is none.
        assertEquals("solid 0.50000 0.10000 20.000", ColorWallpaper.write(ColorWallpaper.read("solid 0.5 0.1 20 reflect 0")!!))
        for (bad in listOf("curve up 0.5", "curve vertical", "curve vertical x", "reflect", "reflect x")) assertNull(ColorWallpaper.read("solid 0.5 0.1 20 $bad"), bad)
        // A texture this version doesn't know leaves the rest.
        assertEquals(Curve(Axis.Vertical, 0.5), ColorWallpaper.read("solid 0.5 0.1 20 texture tweed 0.5 1 curve vertical 0.5")!!.curve)
    }

    @Test
    fun noCurveAndNoHighlightIsThePlainPicture() {
        for (texture in listOf(null, Texture(Kind.Seeded, 0.7))) {
            val plain = gray.copy(texture = texture)
            val none = plain.copy(curve = Curve(Axis.Vertical, 0.0), reflect = 0.0)
            assertArrayEquals(ColorWallpaper.render(plain, w, h), ColorWallpaper.render(none, w, h))
            assertArrayEquals(ColorWallpaper.renderDeep(plain, w, h), ColorWallpaper.renderDeep(none, w, h))
        }
    }

    @Test
    fun theDeepPictureIsTheSamePicture() {
        val spec = gray.copy(texture = Texture(Kind.Hammered, 0.8), curve = Curve(Axis.Pillow, 0.6), reflect = 0.7)
        val px = ColorWallpaper.render(spec, w, h); val deep = ColorWallpaper.renderDeep(spec, w, h)
        // Apart by the noise of both, and no more.
        for (i in deep.indices) assertEquals((px[i * 4].toInt() and 0xFF) / 255.0, (deep[i] and 1023) / 1023.0, 0.02)
    }

    @Test
    fun theSheetBendsEvenlyAndEndsAtItsTurn() {
        val met = DoubleArray(3)
        for (axis in Axis.entries) for (amount in listOf(-1.0, -0.4, 0.4, 1.0)) {
            val bend = WallpaperCurve.bend(Curve(axis, amount))!!
            bend.meets(0.0, met)
            assertEquals(0.0, met[0], 1e-9); assertEquals(0.0, met[2], 1e-9)
            bend.meets(-1.0, met)
            val before = met[0]
            bend.meets(1.0, met)
            assertEquals(-before, met[0], 1e-9)
            assertEquals(sin(amount * PI / 2), met[2], 1e-6, "$axis $amount")
            assertTrue(bend.zoom >= met[0] - 1e-9)
        }
        assertNull(WallpaperCurve.bend(Curve(Axis.Vertical, 0.004)))
        assertNotNull(WallpaperCurve.bend(Curve(Axis.Vertical, -0.01)))
    }

    @Test
    fun aHighlightOnlyLightensAPhotoAndLightsNothingOnAFlatOne() {
        fun lit(spec: Spec) = flat(100).also { WallpaperTexture.shine(it, spec, w, h, 1.0) }
        assertArrayEquals(flat(100), lit(gray.copy(reflect = 1.0)))
        for (slope in listOf(gray.copy(texture = Texture(Kind.Reeded, 1.0)), gray.copy(curve = Curve(Axis.Vertical, 0.8)))) {
            val plain = reds(lit(slope)); val shone = reds(lit(slope.copy(reflect = 1.0)))
            assertTrue(plain.indices.all { shone[it] >= plain[it] })
            assertTrue(plain.indices.any { shone[it] > plain[it] + 20 })
        }
    }

    @Test
    fun aFlatPaneLeavesThePhotoAlone() {
        val photo = ByteArray(w * h * 4) { (it * 31 % 251).toByte() }
        for (kind in Kind.entries) assertArrayEquals(photo, WallpaperTexture.behind(photo, w, h, gray.copy(texture = Texture(kind, 0.0)), w, h, 1.0))
    }

    @Test
    fun aPhotoWithLessDetailThanTheCurveNeedsReachesTheSameEdges() {
        // Its own column as red, at the size the curve needs and at half of it.
        val spec = gray.copy(curve = Curve(Axis.Pillow, 0.8))
        val (pw, ph) = WallpaperCurve.needs(spec.curve, w, h)
        fun columns(w: Int, h: Int) = ByteArray(w * h * 4) { if (it % 4 == 0) (it / 4 % w * 255 / (w - 1)).toByte() else -1 }
        val whole = reds(WallpaperTexture.behind(columns(pw, ph), pw, ph, spec, w, h, 1.0))
        val half = reds(WallpaperTexture.behind(columns(pw / 2, ph / 2), pw / 2, ph / 2, spec, w, h, 1.0))
        assertTrue(whole.indices.maxOf { abs(whole[it] - half[it]) } <= 6)
    }

    @Test
    fun aGradientTurnedOverRunsTheOtherWay() {
        val custom = Spec(light, true, dark, mid = Oklch(0.6, 0.1, 20.0), bias = 0.3, texture = Texture(Kind.Linen))
        val over = custom.swapped
        assertEquals(dark, over.first); assertEquals(light, over.second); assertEquals(custom.mid, over.mid); assertEquals(0.7, over.bias, 1e-9)
        assertEquals(custom.texture, over.texture)
        val auto = Spec(Oklch(0.6, 0.1, 200.0), gradient = true)
        assertEquals(auto.bottom, auto.swapped.first); assertEquals(auto.top, auto.swapped.second); assertEquals(auto.first, auto.swapped.mid)
        assertEquals(Spec(light), Spec(light).swapped)
        for (spec in listOf(custom, over)) assertTrue(spec.lightTop.top.l >= spec.lightTop.bottom.l)
        for (spec in listOf(auto, Spec(light))) assertEquals(spec, spec.lightTop)
    }
}
