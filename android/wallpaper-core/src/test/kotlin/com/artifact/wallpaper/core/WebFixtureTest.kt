package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.ColorWallpaper.Spec
import java.io.File
import java.util.Base64
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.double
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Assumptions.assumeTrue
import org.junit.jupiter.api.Test

/**
 * Holds the curve, the Highlight and a photo behind a texture to the web's
 * pictures, `web/test/curve.json` and `glass.json`. This module is also
 * copied into a repo with no `web/`, where there is nothing to hold it to.
 */
class WebFixtureTest {
    private fun fixture(name: String): JsonObject {
        val file = File("../../web/test/$name")
        assumeTrue(file.isFile, "no web/test/$name")
        return Json.parseToJsonElement(file.readText()).jsonObject
    }

    /** Red across, green down, blue a pattern of both, as the web's tests draw it. */
    private fun photo(w: Int, h: Int) = ByteArray(w * h * 4).also { px ->
        for (y in 0 until h) for (x in 0 until w) {
            val i = (y * w + x) * 4
            px[i] = (x * 255 / (w - 1)).toByte(); px[i + 1] = (y * 255 / (h - 1)).toByte(); px[i + 2] = ((x * 7 + y * 5) % 256).toByte(); px[i + 3] = -1
        }
    }

    private fun draw(spec: Spec, w: Int, h: Int, seed: Long, unit: Double): ByteArray {
        if (spec.wash == null) return ColorWallpaper.render(spec, w, h, seed, unit)
        val (pw, ph) = WallpaperCurve.needs(spec.curve, w, h)
        return PhotoWash.draw(photo(pw, ph), pw, ph, spec, w, h, seed, unit)
    }

    private fun holds(golden: JsonObject) {
        fun number(key: String) = golden[key]!!.jsonPrimitive
        val pictures = golden["pictures"]!!.jsonArray
        assertTrue(pictures.isNotEmpty())
        for (picture in pictures) {
            val line = picture.jsonObject["line"]!!.jsonPrimitive.content
            val spec = ColorWallpaper.read(line)!!
            assertEquals(line, ColorWallpaper.write(spec))
            val kept = Base64.getDecoder().decode(picture.jsonObject["rgba"]!!.jsonPrimitive.content)
            val drawn = draw(spec, number("width").int, number("height").int, number("seed").int.toLong(), number("unit").double)
            assertEquals(kept.size, drawn.size)
            val worst = kept.indices.maxOf { Math.abs((kept[it].toInt() and 0xFF) - (drawn[it].toInt() and 0xFF)) }
            // One step: a platform's cos can round a channel the other way.
            assertTrue(worst <= 1, "$line is $worst off")
        }
    }

    @Test
    fun aCurveAndAHighlightAreTheWebs() = holds(fixture("curve.json"))

    @Test
    fun aPhotoBehindATextureIsTheWebs() = holds(fixture("glass.json"))

    @Test
    fun theStripOfHuesIsTheWebs() {
        val kept = fixture("glass.json")["hues"]!!.jsonArray
        val drawn = ColorWallpaper.hues(0.15)
        assertEquals(kept.size, drawn.size)
        for ((a, b) in kept.zip(drawn)) for ((p, q) in a.jsonArray.zip(listOf(b.l, b.c, b.h))) assertEquals(p.jsonPrimitive.double, q, 1e-6)
    }
}
