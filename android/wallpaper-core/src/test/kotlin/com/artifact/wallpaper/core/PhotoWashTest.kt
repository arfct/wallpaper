package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.ColorWallpaper.Oklch
import com.artifact.wallpaper.core.PhotoWash.Blend
import com.artifact.wallpaper.core.PhotoWash.Wash
import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class PhotoWashTest {
    private val blue = ColorWallpaper.parse("#005493")!!

    /** A photo [w] by [h] of one gray [v], or a left-to-right ramp of grays when [v] is null. */
    private fun gray(w: Int, h: Int, v: Int? = null) = ByteArray(w * h * 4).also { px ->
        for (y in 0 until h) for (x in 0 until w) {
            val g = (v ?: (x * 255 / (w - 1))).toByte(); val i = (y * w + x) * 4
            px[i] = g; px[i + 1] = g; px[i + 2] = g; px[i + 3] = -1
        }
    }

    private fun mean(px: ByteArray, k: Int, from: Int = 0, to: Int = px.size / 4): Double = (from until to).map { px[it * 4 + k].toInt() and 0xFF }.average()

    @Test
    fun aWashReadsBackAsWrittenAndALineWithoutOneHasNone() {
        val spec = ColorWallpaper.Spec(blue, true, Oklch(0.2, 0.05, 260.0), Wash(Blend.SoftLight, 0.42))
        val back = ColorWallpaper.read(ColorWallpaper.write(spec))!!
        assertEquals(Blend.SoftLight, back.wash!!.blend)
        assertEquals(0.42, back.wash!!.amount, 1e-9)
        assertEquals(0.2, back.second!!.l, 1e-5)
        assertEquals(null, ColorWallpaper.read(ColorWallpaper.write(spec.copy(wash = null)))!!.wash)
        assertEquals(null, ColorWallpaper.read("solid 0.5 0.1 250 wash sepia 0.5"))
        for (blend in Blend.entries) assertEquals(blend, ColorWallpaper.read(ColorWallpaper.write(spec.copy(wash = Wash(blend))))!!.wash!!.blend)
    }

    @Test
    fun noWashOrNoAmountLeavesThePhotoWithinItsNoise() {
        val photo = gray(32, 32, 128)
        assertArrayEquals(photo, PhotoWash.apply(photo, 32, 32, ColorWallpaper.Spec(blue)))
        val none = PhotoWash.apply(photo, 32, 32, ColorWallpaper.Spec(blue, wash = Wash(Blend.Multiply, 0.0)))
        for (i in none.indices step 4) for (k in 0..2) assertTrue(Math.abs((none[i + k].toInt() and 0xFF) - 128) <= 2)
    }

    @Test
    fun tintWholeIsTheGradientItself() {
        val spec = ColorWallpaper.Spec(blue, gradient = true, wash = Wash(Blend.Tint, 1.0))
        val w = 40; val h = 200
        val washed = PhotoWash.apply(gray(w, h, 200), w, h, spec)
        val drawn = ColorWallpaper.render(spec, w, h)
        for (k in 0..2) assertEquals(mean(drawn, k), mean(washed, k), 0.6)
    }

    @Test
    fun separableBlendsMeetCssAtTheirKnownPoints() {
        for (blend in listOf(Blend.Multiply, Blend.Screen, Blend.Overlay, Blend.SoftLight, Blend.PhotoSoftLight)) {
            // Black and white backdrops stay black and white under all but screen and multiply's own ends.
            assertEquals(0f, PhotoWash.separable(blend, 0f, 0f), 1e-6f)
            assertEquals(1f, PhotoWash.separable(blend, 1f, 1f), 1e-6f)
        }
        assertEquals(0.25f, PhotoWash.separable(Blend.Multiply, 0.5f, 0.5f), 1e-6f)
        assertEquals(0.75f, PhotoWash.separable(Blend.Screen, 0.5f, 0.5f), 1e-6f)
        assertEquals(0.5f, PhotoWash.separable(Blend.Overlay, 0.5f, 0.5f), 1e-6f)
        // Soft light at a middle source leaves the backdrop as it is.
        for (b in listOf(0.1f, 0.4f, 0.9f)) assertEquals(b, PhotoWash.separable(Blend.SoftLight, b, 0.5f), 1e-6f)
        // Multiply darkens and screen lightens, whatever the colors.
        for (b in listOf(0.2f, 0.7f)) for (s in listOf(0.3f, 0.8f)) {
            assertTrue(PhotoWash.separable(Blend.Multiply, b, s) <= b)
            assertTrue(PhotoWash.separable(Blend.Screen, b, s) >= b)
        }
    }

    @Test
    fun hardLightIsTheGradientOverlaidOnThePhotoAndSoftLightLaysThePhotoOnTheGradient() {
        for (b in listOf(0.1f, 0.4f, 0.6f, 0.9f)) for (s in listOf(0.2f, 0.5f, 0.8f)) {
            // Hard light of the photo (source) on the gradient (backdrop) is Overlay of the gradient on the photo.
            val photo = b; val color = s
            val hard = if (photo <= 0.5f) 2f * color * photo else 1f - 2f * (1f - color) * (1f - photo)
            assertEquals(hard, PhotoWash.separable(Blend.Overlay, photo, color), 1e-6f)
            assertEquals(hard, PhotoWash.hardLight(color, photo), 1e-6f)
        }
        // A middle gray photo leaves the gradient as it is under Soft light; white lightens it, black darkens it.
        for (c in listOf(0.2f, 0.5f, 0.8f)) {
            assertEquals(c, PhotoWash.separable(Blend.PhotoSoftLight, 0.5f, c), 1e-6f)
            assertTrue(PhotoWash.separable(Blend.PhotoSoftLight, 1f, c) > c)
            assertTrue(PhotoWash.separable(Blend.PhotoSoftLight, 0f, c) < c)
        }
        assertEquals("Bold", Blend.Overlay.label)
        assertEquals("Soft", Blend.PhotoSoftLight.label)
    }

    @Test
    fun aBlendStartsWholeAndFadeAtHalf() {
        for (blend in Blend.entries - Blend.None) assertEquals(if (blend == Blend.Tint) 0.5 else 1.0, blend.amount, 0.0)
    }

    @Test
    fun saturationRunsFromGrayThroughThePhotoToMoreVivid() {
        val w = 16; val h = 16
        val photo = ByteArray(w * h * 4).also { px -> for (i in 0 until w * h) { px[i * 4] = 200.toByte(); px[i * 4 + 1] = 120; px[i * 4 + 2] = 60; px[i * 4 + 3] = -1 } }
        fun chroma(sat: Double): Double {
            val out = PhotoWash.apply(photo, w, h, ColorWallpaper.Spec(blue, wash = Wash(Blend.None, 0.0, sat)))
            return (0 until w * h).map { i -> ColorWallpaper.fromP3((out[i * 4].toInt() and 0xFF) / 255.0, (out[i * 4 + 1].toInt() and 0xFF) / 255.0, (out[i * 4 + 2].toInt() and 0xFF) / 255.0).c }.average()
        }
        val original = ColorWallpaper.fromP3(200 / 255.0, 120 / 255.0, 60 / 255.0).c
        assertTrue(chroma(0.0) < 0.01, "gray at 0")
        assertEquals(original, chroma(1.0), 1e-9)
        assertTrue(chroma(1.6) > original * 1.3, "more vivid at 1.6")
        assertTrue(Wash(Blend.None).bare)
        assertTrue(!Wash(Blend.None, saturation = 0.5).bare)
        // Saturation is kept with the wash, and left out of the line at 1.
        val spec = ColorWallpaper.Spec(blue, wash = Wash(Blend.PhotoSoftLight, 0.7, 0.4))
        assertEquals(0.4, ColorWallpaper.read(ColorWallpaper.write(spec))!!.wash!!.saturation, 1e-9)
        assertTrue(!ColorWallpaper.write(spec.copy(wash = Wash(Blend.Tint))).contains(" 1.000 "))
        assertEquals(1.0, ColorWallpaper.read("solid 0.5 0.1 250 wash tint 0.450")!!.wash!!.saturation, 1e-9)
    }

    @Test
    fun colorKeepsThePhotosLightnessAndTakesTheHue() {
        val w = 64; val h = 8
        val spec = ColorWallpaper.Spec(blue, wash = Wash(Blend.Color, 1.0))
        val washed = PhotoWash.apply(gray(w, h), w, h, spec)
        for (x in listOf(16, 32, 48)) {
            val i = (4 * w + x) * 4
            val c = ColorWallpaper.fromP3((washed[i].toInt() and 0xFF) / 255.0, (washed[i + 1].toInt() and 0xFF) / 255.0, (washed[i + 2].toInt() and 0xFF) / 255.0)
            val g = (x * 255 / (w - 1)) / 255.0
            assertEquals(ColorWallpaper.fromP3(g, g, g).l, c.l, 0.03, "lightness at $x")
            assertEquals(blue.h, c.h, 6.0, "hue at $x")
            assertTrue(c.c > 0.03, "chroma at $x")
        }
    }

    @Test
    fun duotoneStretchesThePhotoOntoItsTones() {
        // A photo that only spans 25% to 75% gray still reaches both tones.
        val w = 101; val h = 4
        val photo = ByteArray(w * h * 4).also { px -> for (i in 0 until w * h) { val g = (64 + (i % w) * 128 / (w - 1)).toByte(); px[i * 4] = g; px[i * 4 + 1] = g; px[i * 4 + 2] = g; px[i * 4 + 3] = -1 } }
        val dark = Oklch(0.25, 0.1, 30.0); val light = Oklch(0.9, 0.08, 90.0)
        val spec = ColorWallpaper.Spec(light, gradient = true, second = dark, wash = Wash(Blend.Duotone, 1.0))
        val washed = PhotoWash.apply(photo, w, h, spec)
        fun at(x: Int) = (2 * w + x) * 4
        fun color(i: Int) = ColorWallpaper.fromP3((washed[i].toInt() and 0xFF) / 255.0, (washed[i + 1].toInt() and 0xFF) / 255.0, (washed[i + 2].toInt() and 0xFF) / 255.0)
        assertEquals(dark.l, color(at(0)).l, 0.02)
        assertEquals(light.l, color(at(w - 1)).l, 0.02)
        assertEquals(dark.h, color(at(0)).h, 6.0)
        // Lighter in the photo is lighter in the duotone, all the way across.
        val ls = (0 until w step 10).map { color(at(it)).l }
        assertTrue(ls.zipWithNext().all { (a, b) -> b >= a - 0.005 }, "$ls")
    }

    @Test
    fun aTritonesMiddleIsWhereItsDotIs() {
        val dark = Oklch(0.25, 0.1, 30.0); val light = Oklch(0.9, 0.08, 90.0)
        for (bias in listOf(0.25, 0.5, 0.7)) {
            // The dot is measured from the top color, which takes the highlights, whichever is the darker.
            val down = PhotoWash.tones(ColorWallpaper.Spec(dark, gradient = true, second = light, mid = blue, bias = bias))
            val up = PhotoWash.tones(ColorWallpaper.Spec(light, gradient = true, second = dark, mid = blue, bias = bias))
            assertEquals(dark.l, down[2].second.l, 1e-6)
            assertEquals(light.l, up[2].second.l, 1e-6)
            for (stops in listOf(down, up)) assertEquals(1 - bias, stops[1].first, 1e-9)
            for (stops in listOf(down, up)) assertEquals(blue.l, PhotoWash.along(stops, stops[1].first).l, 1e-6)
        }
    }

    @Test
    fun aMonotoneRunsFromAShadeThroughTheColorToATint() {
        val stops = PhotoWash.tones(ColorWallpaper.Spec(blue))
        assertEquals(3, stops.size)
        assertEquals(PhotoWash.SHADOW_L, stops[0].second.l, 1e-6)
        assertEquals(blue.l, stops[1].second.l, 1e-6)
        assertEquals(PhotoWash.HIGHLIGHT_L, stops[2].second.l, 1e-6)
        assertEquals(blue.l, PhotoWash.along(stops, stops[1].first).l, 1e-9)
        for ((_, c) in stops) assertTrue(ColorWallpaper.inGamut(c))
    }
}
