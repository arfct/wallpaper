package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.WallpaperScatter.Area
import java.io.File
import kotlin.math.abs
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.double
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assumptions.assumeTrue
import org.junit.jupiter.api.Test

/** Holds the surfaces that never repeat to the web's, `web/test/scatter.json`. A copy of this module with no `web/` has nothing to hold them to. */
class WallpaperScatterTest {
    @Test
    fun drawsWhatTheWebDraws() {
        val file = File("../../web/test/scatter.json")
        assumeTrue(file.isFile, "no web/test/scatter.json")
        val places = Json.parseToJsonElement(file.readText()).jsonObject["places"]!!.jsonArray
        assertEquals(15, places.size)
        for (place in places) {
            val kind = place.jsonObject["kind"]!!.jsonPrimitive.content
            val at = place.jsonObject["area"]!!.jsonObject
            fun whole(key: String) = at[key]!!.jsonPrimitive.int
            val area = Area(whole("left"), whole("top"), whole("w"), whole("h"), at["scale"]!!.jsonPrimitive.double)
            val sheet = when (kind) {
                "seeded" -> WallpaperScatter.seeded(area)
                "plaster" -> WallpaperScatter.plaster(area)
                "hammered" -> WallpaperScatter.hammered(area)
                "mosaic" -> WallpaperScatter.mosaic(area)
                "linen" -> WallpaperScatter.linen(area)
                else -> error("no $kind")
            }
            for (row in place.jsonObject["rows"]!!.jsonArray) {
                val y = row.jsonObject["y"]!!.jsonPrimitive.int
                val drawn = sheet(y)
                val columns = listOfNotNull(drawn.height, drawn.sheen, drawn.aim?.x, drawn.aim?.y)
                val kept = row.jsonObject["values"]!!.jsonArray
                assertEquals(kept.size, columns.size)
                for ((a, b) in kept.zip(columns)) {
                    assertEquals(a.jsonArray.size, b.size)
                    val worst = b.indices.maxOf { abs(a.jsonArray[it].jsonPrimitive.double - b[it]) }
                    assertEquals(0.0, worst, 1e-6, "$kind at $y")
                }
            }
        }
    }
}
