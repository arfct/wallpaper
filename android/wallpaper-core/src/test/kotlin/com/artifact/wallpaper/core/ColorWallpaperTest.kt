package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.ColorWallpaper.Oklch
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class ColorWallpaperTest {
    @Test
    fun srgbRedAndWhiteHaveOklchsPublishedValues() {
        // Björn Ottosson's and CSS Color 4's figures for #ff0000: oklch(0.62796 0.25768 29.23).
        val red = ColorWallpaper.parse("#ff0000")!!
        assertEquals(0.62796, red.l, 1e-4)
        assertEquals(0.25768, red.c, 1e-4)
        assertEquals(29.23, red.h, 0.02)
        val white = ColorWallpaper.parse("#ffffff")!!
        assertEquals(1.0, white.l, 1e-4)
        assertEquals(0.0, white.c, 1e-4)
    }

    @Test
    fun p3RoundTripsAndHoldsMoreThanSrgb() {
        val color = Oklch(0.6, 0.15, 250.0)
        val p3 = ColorWallpaper.p3(color)
        val back = ColorWallpaper.fromP3(p3[0], p3[1], p3[2])
        assertEquals(color.l, back.l, 1e-6); assertEquals(color.c, back.c, 1e-6); assertEquals(color.h, back.h, 1e-4)
        // P3's pure green is outside sRGB: chroma above sRGB green's 0.2948.
        assertTrue(ColorWallpaper.fromP3(0.0, 1.0, 0.0).c > 0.32)
    }

    @Test
    fun fitKeepsLightnessAndHueAndCutsChroma() {
        val wild = Oklch(0.5, 0.4, 140.0)
        assertFalse(ColorWallpaper.inGamut(wild))
        val fitted = ColorWallpaper.fit(wild)
        assertTrue(ColorWallpaper.inGamut(fitted))
        assertEquals(0.5, fitted.l, 1e-12); assertEquals(140.0, fitted.h, 1e-12)
        assertTrue(fitted.c < 0.4 && fitted.c > 0.1)
    }

    @Test
    fun aDarkerShadeIsBentAsEuclidBendsIt() {
        val blue = ColorWallpaper.parse("#005493")!!
        val second = ColorWallpaper.darker(blue, 0.2)
        assertEquals(blue.l - 0.2, second.l, 1e-9)
        val position = 0.2 / (ColorWallpaper.PIVOT_L - ColorWallpaper.SHADE_END_L)
        assertEquals(blue.h + ColorWallpaper.shadeBend(blue.h) * Math.pow(position, 1.5), second.h, 1e-9)
        assertTrue(ColorWallpaper.inGamut(second))
        // The same share of P3's chroma at its own lightness and hue.
        assertEquals(blue.c / ColorWallpaper.maxChroma(blue.l, blue.h), second.c / ColorWallpaper.maxChroma(second.l, second.h), 1e-4)
    }

    @Test
    fun anAutomaticGradientHasItsColorInTheMiddleAndAsAChosenOneLooksTheSame() {
        for (hex in ColorWallpaper.SWATCHES) {
            val color = ColorWallpaper.parse(hex)!!
            val auto = ColorWallpaper.Spec(color, gradient = true)
            val middle = ColorWallpaper.color(auto, 0.5)
            assertEquals(color.l, middle.l, 1e-9, hex); assertEquals(color.c, middle.c, 1e-9, hex)
            assertEquals(auto.top.l, ColorWallpaper.color(auto, 0.0).l, 1e-6); assertEquals(auto.bottom.l, ColorWallpaper.color(auto, 1.0).l, 1e-6)
            val chosen = auto.chosen
            assertFalse(chosen.auto); assertEquals(chosen, chosen.chosen)
            for (i in 0..20) {
                val a = ColorWallpaper.p3(ColorWallpaper.color(auto, i / 20.0)); val b = ColorWallpaper.p3(ColorWallpaper.color(chosen, i / 20.0))
                for (k in 0..2) assertEquals(a[k], b[k], 0.04, "$hex $i")
            }
        }
    }

    @Test
    fun euclidsBendTurnsShadesTowardRedOrBlue() {
        // Tailwind's 500s, as Euclid measures them: yellow (~86) shades toward red, cyan (~215) toward blue.
        assertTrue(ColorWallpaper.shadeBend(86.0) < -5)
        assertTrue(ColorWallpaper.shadeBend(215.0) > 5)
        // The series' value at sky blue, from arfct/quantum's coefficients.
        val th = Math.toRadians(240.0)
        val c = ColorWallpaper.SHADE_BEND
        assertEquals((1..4).sumOf { n -> c[2 * n - 2] * Math.cos(n * th) + c[2 * n - 1] * Math.sin(n * th) }, ColorWallpaper.shadeBend(240.0), 1e-12)
    }

    @Test
    fun aGradientGoesThroughTheHuesBetweenItsColors() {
        // Red to blue passes through magenta and purple, not through gray.
        val red = ColorWallpaper.parse("#ff0000")!!
        val blue = ColorWallpaper.parse("#0000ff")!!
        val spec = ColorWallpaper.Spec(red, gradient = true, second = blue)
        val w = 8; val h = 400
        val px = ColorWallpaper.render(spec, w, h, seed = 7)
        fun hueAt(y: Int): Pair<Double, Double> {
            var r = 0.0; var g = 0.0; var b = 0.0
            for (x in 0 until w) { val i = (y * w + x) * 4; r += px[i].toInt() and 0xFF; g += px[i + 1].toInt() and 0xFF; b += px[i + 2].toInt() and 0xFF }
            val c = ColorWallpaper.fromP3(r / w / 255, g / w / 255, b / w / 255)
            return c.h to c.c
        }
        var last = hueAt(2).first
        val ends = listOf(red.h, blue.h)
        for (y in listOf(100, 200, 300, 397)) {
            val (hue, chroma) = hueAt(y)
            // The hue falls from red's ~29 down through 0 to blue's ~264, the short way round.
            val unwrapped = if (hue > 180) hue - 360 else hue
            assertTrue(unwrapped <= (if (last > 180) last - 360 else last) + 1.0, "hue at row $y: $hue after $last")
            assertTrue(chroma > 0.2, "chroma at row $y: $chroma")
            last = hue
        }
        assertEquals(ends[1], last, 3.0)
    }

    @Test
    fun mixGoesTheShortWayRoundTheHue() {
        val m = ColorWallpaper.mix(Oklch(0.5, 0.1, 350.0), Oklch(0.5, 0.1, 10.0), 0.5)
        assertEquals(0.0, minOf(m.h, 360 - m.h), 1e-9)
        // A gray takes the other color's hue rather than sweeping through red.
        val g = ColorWallpaper.mix(Oklch(0.9, 0.0, 0.0), Oklch(0.4, 0.1, 250.0), 0.5)
        assertEquals(250.0, g.h, 1e-9)
    }

    @Test
    fun theRakeRunsTopToBottomAndSagsAtTheSides() {
        val w = 100; val h = 200
        assertEquals(0.0, ColorWallpaper.rake(50.0, 0.0, w, h), 1e-9)
        assertEquals(1.0, ColorWallpaper.rake(50.0, 200.0, w, h), 1e-9)
        assertEquals(0.5, ColorWallpaper.rake(50.0, 100.0, w, h), 1e-9)
        // At the sides the same row is further toward the bottom color.
        assertTrue(ColorWallpaper.rake(0.0, 100.0, w, h) > 0.5)
    }

    @Test
    fun aGradientIsDitheredAndASolidIsFlat() {
        val spec = ColorWallpaper.Spec(ColorWallpaper.parse("#1e1e1e")!!, gradient = true)
        val w = 64; val h = 256
        val px = ColorWallpaper.render(spec, w, h)
        // Rainbow noise: within one row the channels differ from each other and from pixel to pixel.
        val row = 128 * w * 4
        val reds = (0 until w).map { px[row + it * 4].toInt() and 0xFF }.toSet()
        assertTrue(reds.size > 1)
        assertTrue((0 until w).any { (px[row + it * 4].toInt() and 0xFF) != (px[row + it * 4 + 1].toInt() and 0xFF) })
        // Darker at the bottom than at the top, row by row on average.
        fun mean(y: Int) = (0 until w).sumOf { (px[(y * w + it) * 4 + 1].toInt() and 0xFF) } / w.toDouble()
        assertTrue(mean(4) > mean(h - 4))
        val flat = ColorWallpaper.render(spec.copy(gradient = false), 8, 8)
        assertEquals(1, (0 until 64).map { Triple(flat[it * 4], flat[it * 4 + 1], flat[it * 4 + 2]) }.toSet().size)
    }

    @Test
    fun aSpecReadsBackAsWritten() {
        val spec = ColorWallpaper.Spec(Oklch(0.4, 0.1, 250.0), true, Oklch(0.2, 0.05, 260.0))
        val back = ColorWallpaper.read(ColorWallpaper.write(spec))!!
        assertEquals(spec.gradient, back.gradient)
        assertEquals(0.2, back.second!!.l, 1e-5)
        assertEquals(null, ColorWallpaper.read(ColorWallpaper.write(spec.copy(second = null)))!!.second)
    }

    @Test
    fun aPickIsAlwaysAColorP3ShowsAndReadsBackAsTheColor() {
        // Every corner of the picker is a color Display P3 shows.
        for (l in listOf(0.0, 0.3, 0.74, 1.0)) for (v in listOf(0.0, 0.5, 1.0)) for (h in listOf(0.0, 86.0, 145.0, 264.0)) {
            assertTrue(ColorWallpaper.inGamut(ColorWallpaper.Pick(l, v, h).color), "$l $v $h")
        }
        val blue = ColorWallpaper.parse("#005493")!!
        val pick = ColorWallpaper.pick(blue)
        assertTrue(pick.vivid > 0.3 && pick.vivid < 1.0)
        assertEquals(blue.l, pick.color.l, 1e-12); assertEquals(blue.c, pick.color.c, 1e-6); assertEquals(blue.h, pick.color.h, 1e-12)
        // A color outside P3 is as vivid as P3 goes.
        assertEquals(1.0, ColorWallpaper.vivid(Oklch(0.5, 0.4, 140.0)), 1e-12)
        // A gray keeps the hue the picker was on; a color brings its own.
        val gray = ColorWallpaper.parse("#928a82")!!.copy(c = 0.0)
        assertEquals(200.0, ColorWallpaper.pick(gray, hue = 200.0).h, 1e-12)
        assertEquals(blue.h, ColorWallpaper.pick(blue, hue = 200.0).h, 1e-12)
        assertEquals(0.0, ColorWallpaper.pick(ColorWallpaper.parse("#ffffff")!!).vivid, 1e-12)
    }

    @Test
    fun thePickersFieldIsOkhsvFromWhiteToTheCuspAndDownToBlack() {
        val cols = 9; val rows = 7; val h = 264.0
        val px = ColorWallpaper.field(h, cols, rows)
        assertEquals(cols * rows * 4, px.size)
        fun at(x: Int, y: Int): Oklch { val i = (y * cols + x) * 4; return ColorWallpaper.fromP3((px[i].toInt() and 0xFF) / 255.0, (px[i + 1].toInt() and 0xFF) / 255.0, (px[i + 2].toInt() and 0xFF) / 255.0) }
        // White at the top left, black along the bottom, grays down the left, darker down every column.
        assertEquals(1.0, at(0, 0).l, 0.01)
        for (x in 0 until cols) assertEquals(0.0, at(x, rows - 1).l, 0.01)
        for (y in 0 until rows) assertTrue(at(0, y).c < 0.01)
        for (x in 0 until cols) for (y in 1 until rows) assertTrue(at(x, y).l < at(x, y - 1).l, "$x $y")
        // The top row: more chroma to the right, the hue asked for, and the hue's purest P3 color at the right.
        for (x in 1 until cols) assertTrue(at(x, 0).c > at(x - 1, 0).c)
        val cusp = ColorWallpaper.cusp(h)
        assertEquals(h, at(cols - 1, 0).h, 1.5)
        assertEquals(cusp[0], at(cols - 1, 0).l, 0.01); assertEquals(cusp[1], at(cols - 1, 0).c, 0.01)
        // The cusp is the most chroma the hue holds at any lightness.
        for (l in 1 until 100) assertTrue(ColorWallpaper.maxChroma(l / 100.0, h) <= cusp[1] + 1e-4, "$l")
        for (i in 3 until px.size step 4) assertEquals(-1, px[i].toInt())
        // The strip of hues is drawn at a chroma P3 holds all the way round.
        for (hue in 0 until 360 step 5) assertTrue(ColorWallpaper.inGamut(Oklch(ColorWallpaper.STRIP_L, ColorWallpaper.STRIP_C, hue.toDouble())), "$hue")
    }

    @Test
    fun okhsvIsInP3AndReadsBackToWhereItWas() {
        for (h in listOf(0.0, 30.0, 86.0, 145.0, 200.0, 264.0, 330.0)) for (s in listOf(0.0, 0.25, 0.5, 0.75, 1.0)) for (v in listOf(0.1, 0.4, 0.7, 1.0)) {
            val color = ColorWallpaper.okhsv(h, s, v)
            // Within rounding of P3: a channel a hair past 0 or 1 at most.
            assertTrue(ColorWallpaper.linearP3(color).all { it > -1e-3 && it < 1 + 1e-3 }, "$h $s $v")
            val back = ColorWallpaper.hsv(color, h)
            assertEquals(v, back.v, 1e-6, "$h $s $v")
            assertEquals(s, back.s, 1e-6, "$h $s $v")
        }
        // A gray is at saturation 0 on the hue the picker is on; black is at the bottom.
        val gray = ColorWallpaper.okhsv(200.0, 0.0, 0.6)
        assertEquals(0.0, gray.c, 1e-9)
        assertEquals(0.6, ColorWallpaper.hsv(gray.copy(h = 0.0), 200.0).v, 1e-6)
        assertEquals(0.0, ColorWallpaper.hsv(Oklch(0.0, 0.0, 0.0)).v, 1e-12)
        // A pick from the field reads back where it was taken.
        val picked = ColorWallpaper.pick(ColorWallpaper.okhsv(30.0, 0.8, 0.9), 30.0)
        val there = ColorWallpaper.hsv(picked.color, picked.h)
        assertEquals(0.8, there.s, 1e-4); assertEquals(0.9, there.v, 1e-4)
    }

    @Test
    fun deepPictureIsTenBitsFineAndDithered() {
        val spec = ColorWallpaper.Spec(ColorWallpaper.parse("#005493")!!, gradient = true)
        val w = 60; val h = 400
        val deep = ColorWallpaper.renderDeep(spec, w, h)
        fun ch(p: Int, k: Int) = (p ushr (10 * k)) and 1023
        assertTrue(deep.all { it ushr 30 == 3 })
        // Each row's mean blue follows the 8-bit picture's, in 10-bit steps.
        val shallow = ColorWallpaper.render(spec, w, h)
        for (y in listOf(10, 200, 390)) {
            val deepMean = (0 until w).map { ch(deep[y * w + it], 2) }.average() / 1023
            val shallowMean = (0 until w).map { shallow[(y * w + it) * 4 + 2].toInt() and 0xFF }.average() / 255
            assertEquals(shallowMean, deepMean, 0.01)
        }
        // Noise: neighbours in a row differ, and by at most two 8-bit steps' worth.
        val row = (0 until w).map { ch(deep[200 * w + it], 2) }
        assertTrue(row.toSet().size > 3)
        assertTrue(row.max() - row.min() <= 16)
        // A solid color has no noise.
        val solid = ColorWallpaper.renderDeep(spec.copy(gradient = false), 8, 8)
        assertEquals(1, solid.toSet().size)
    }

    @Test
    fun theMiddleColorIsReachedAtItsBiasAndTheEndsStay() {
        val top = Oklch(0.85, 0.1, 80.0); val mid = Oklch(0.55, 0.2, 20.0); val bottom = Oklch(0.3, 0.12, 270.0)
        for (bias in listOf(0.25, 0.4, 0.5, 0.6, 0.75)) {
            val spec = ColorWallpaper.Spec(top, gradient = true, second = bottom, mid = mid, bias = bias)
            assertEquals(0.5, ColorWallpaper.ease(bias, bias), 1e-9)
            assertEquals(0.0, ColorWallpaper.ease(0.0, bias), 1e-9); assertEquals(1.0, ColorWallpaper.ease(1.0, bias), 1e-9)
            // The easing never turns back.
            var last = -1.0
            for (i in 0..100) {
                val u = ColorWallpaper.ease(i / 100.0, bias)
                assertTrue(u >= last)
                // Nowhere steeper than 3 times a straight line, at the ends included.
                if (i > 0) assertTrue((u - last) * 100 <= 3.0, "steep at $i for $bias")
                last = u
            }
            if (bias == 0.5) for (i in 0..10) assertEquals(i / 10.0, ColorWallpaper.ease(i / 10.0, bias), 1e-12)
            val at = ColorWallpaper.color(spec, bias)
            assertEquals(mid.l, at.l, 1e-6); assertEquals(mid.c, at.c, 1e-6); assertEquals(mid.h, at.h, 1e-4)
            assertEquals(top.l, ColorWallpaper.color(spec, 0.0).l, 1e-6)
            assertEquals(bottom.l, ColorWallpaper.color(spec, 1.0).l, 1e-6)
        }
        // A lower middle keeps the top's side longer.
        val high = ColorWallpaper.Spec(top, gradient = true, second = bottom, mid = mid, bias = 0.3)
        val low = high.copy(bias = 0.7)
        assertTrue(ColorWallpaper.color(low, 0.3).l > ColorWallpaper.color(high, 0.3).l)
    }

    @Test
    fun theMiddleColorIsDrawnOnlyWithAChosenBottomAndIsKept() {
        val top = Oklch(0.8, 0.1, 200.0); val mid = Oklch(0.5, 0.15, 330.0); val bottom = Oklch(0.3, 0.1, 250.0)
        val spec = ColorWallpaper.Spec(top, gradient = true, second = bottom, mid = mid, bias = 0.35)
        val back = ColorWallpaper.read(ColorWallpaper.write(spec))!!
        assertEquals(0.35, back.bias, 1e-9); assertEquals(mid.l, back.mid!!.l, 1e-5); assertEquals(bottom.l, back.second!!.l, 1e-5)
        val washed = spec.copy(wash = PhotoWash.Wash(PhotoWash.Blend.Overlay, 0.5, 1.4))
        assertEquals(1.4, ColorWallpaper.read(ColorWallpaper.write(washed))!!.wash!!.saturation, 1e-9)
        assertEquals(0.35, ColorWallpaper.read(ColorWallpaper.write(washed))!!.bias, 1e-9)
        // Auto and Solid leave it out, as drawn and as kept.
        val auto = spec.copy(second = null)
        assertEquals(null, auto.middle)
        assertFalse(ColorWallpaper.write(auto).contains("mid"))
        val plain = ColorWallpaper.Spec(top, gradient = true, second = bottom)
        assertEquals(ColorWallpaper.mix(ColorWallpaper.fit(top), ColorWallpaper.fit(bottom), 0.4), ColorWallpaper.color(plain, 0.4))
        assertEquals(null, ColorWallpaper.read("gradient 0.8 0.1 200 0.3 0.1 250 mid 0.5 0.15"))
    }
}
