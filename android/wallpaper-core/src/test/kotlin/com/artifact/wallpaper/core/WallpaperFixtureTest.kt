package com.artifact.wallpaper.core

import java.io.File
import java.util.Base64
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.add
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.double
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

/**
 * `src/test/resources/golden.json`: what this code draws, which the Swift
 * `WallpaperFixtureTests` holds the Mac's port to. After a change to the
 * drawing, run this test with `WALLPAPER_FIXTURE_WRITE=1` to write it again.
 */
class WallpaperFixtureTest {
    private val file = File("src/test/resources/golden.json")
    private val w = 16
    private val h = 20

    private val lines = listOf(
        "solid 0.43000 0.12000 250.000",
        "gradient 0.70000 0.15000 60.000",
        "gradient 0.62796 0.25768 29.234 0.45201 0.31321 264.052",
        "gradient 0.80000 0.12000 90.000 0.30000 0.10000 280.000 mid 0.60000 0.20000 20.000 0.300",
    )

    /** Each texture's line and its pixels a dp: scaled down hard, near its own size, and up. */
    private val textured = WallpaperTexture.Kind.entries.flatMapIndexed { i, kind ->
        listOf(0.04 to "0.800 1.000", 1.0 to "0.600 0.700", 5.0 to "1.000 2.000").mapIndexed { j, (unit, rest) -> "${lines[(i + j) % lines.size]} texture ${kind.key} $rest" to unit }
    }

    /** The washed photo: red across, green down, blue a pattern of both. */
    private fun photo() = ByteArray(w * h * 4).also { px ->
        for (y in 0 until h) for (x in 0 until w) {
            val i = (y * w + x) * 4
            px[i] = (x * 255 / (w - 1)).toByte(); px[i + 1] = (y * 255 / (h - 1)).toByte(); px[i + 2] = ((x * 37 + y * 53) % 256).toByte(); px[i + 3] = -1
        }
    }

    private fun picture(line: String, unit: Double = 1.0): ByteArray = ColorWallpaper.read(line)!!.let {
        if (it.wash == null) ColorWallpaper.render(it, w, h, seed = 7, unit = unit) else PhotoWash.apply(photo(), w, h, it, seed = 7)
    }

    private fun golden(): JsonObject = buildJsonObject {
        put("width", w); put("height", h); put("seed", 7)
        putJsonArray("pictures") {
            val washed = PhotoWash.Blend.entries.flatMap { blend -> listOf(lines[1], lines[3]).map { "$it wash ${blend.key} 0.800 1.250" } }
            for (line in lines + washed) add(buildJsonObject { put("line", line); put("rgba", Base64.getEncoder().encodeToString(picture(line))) })
            for ((line, unit) in textured) add(buildJsonObject { put("line", line); put("unit", unit); put("rgba", Base64.getEncoder().encodeToString(picture(line, unit))) })
        }
        putJsonArray("field") {
            for (hue in listOf(0.0, 86.0, 145.0, 264.0)) for ((s, v) in listOf(0.0 to 1.0, 0.3 to 0.7, 1.0 to 1.0, 0.8 to 0.2)) {
                val c = ColorWallpaper.okhsv(hue, s, v); val dark = ColorWallpaper.darker(c, 0.2); val auto = ColorWallpaper.Spec(c, gradient = true)
                add(buildJsonObject {
                    put("hue", hue); put("s", s); put("v", v)
                    putJsonArray("color") { add(c.l); add(c.c); add(c.h) }
                    putJsonArray("darker") { add(dark.l); add(dark.c); add(dark.h) }
                    putJsonArray("around") { for (e in listOf(auto.top, auto.bottom)) { add(e.l); add(e.c); add(e.h) } }
                })
            }
        }
    }

    @Test
    fun theFixtureIsWhatThisCodeDraws() {
        val now = golden()
        if (System.getenv("WALLPAPER_FIXTURE_WRITE") == "1") {
            file.parentFile.mkdirs()
            file.writeText(Json { prettyPrint = true }.encodeToString(JsonObject.serializer(), now) + "\n")
        }
        val kept = Json.parseToJsonElement(file.readText()).jsonObject
        val pictures = now["pictures"]!!.jsonArray.zip(kept["pictures"]!!.jsonArray)
        assertEquals(now["pictures"]!!.jsonArray.size, kept["pictures"]!!.jsonArray.size)
        for ((a, b) in pictures) {
            assertEquals(a.jsonObject["line"], b.jsonObject["line"])
            val decode = { o: JsonObject -> Base64.getDecoder().decode((o["rgba"] as JsonPrimitive).content) }
            val x = decode(a.jsonObject); val y = decode(b.jsonObject)
            assertEquals(x.size, y.size)
            // One step: the last bit of a platform's cos or pow can round a channel the other way.
            for (i in x.indices) assertTrue(Math.abs((x[i].toInt() and 0xFF) - (y[i].toInt() and 0xFF)) <= 1, "${a.jsonObject["line"]} at $i")
        }
        for ((a, b) in now["field"]!!.jsonArray.zip(kept["field"]!!.jsonArray)) for (key in listOf("color", "darker", "around"))
            a.jsonObject[key]!!.jsonArray.zip(b.jsonObject[key]!!.jsonArray).forEach { (p, q) -> assertEquals(p.jsonPrimitive.double, q.jsonPrimitive.double, 1e-6) }
    }
}
