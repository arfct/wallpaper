package com.artifact.wallpaper.core

import java.io.File
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.double
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Assumptions.assumeTrue
import org.junit.jupiter.api.Test

class PhotoPlaceTest {
    // A photo wider than the screen it covers.
    private val w = 400.0
    private val h = 200.0
    private val across = 100.0
    private val down = 200.0

    @Test
    fun aPhotoStillCovers() {
        assertEquals(PhotoPlace(0.125, 0.5, 1.0), PhotoPlace(0.0, 0.0, 0.5).fitted(w, h, across, down))
        assertEquals(PhotoPlace(0.875, 0.5, 1.0), PhotoPlace(1.0, 1.0, 1.0).fitted(w, h, across, down))
        val near = PhotoPlace(1.0, 1.0, 9.0).fitted(w, h, across, down)
        assertEquals(PhotoPlace.ZOOM_MAX, near.zoom)
        assertEquals(1 - 0.5 / 3, near.y, 1e-9)
    }

    @Test
    fun aDragMovesThePhotoWithTheFinger() {
        val at = PhotoPlace(zoom = 2.0)
        val moved = at.moved(20.0, -10.0, w, h, across, down)
        // What was at the middle is now 20 to the right and 10 up.
        assertEquals(20.0, (at.x - moved.x) * w * 2, 1e-9)
        assertEquals(-10.0, (at.y - moved.y) * h * 2, 1e-9)
    }

    @Test
    fun aPinchKeepsWhatIsUnderTheFingers() {
        val at = PhotoPlace(0.4, 0.5, 1.5)
        fun under(p: PhotoPlace) = p.x + 10 / (w * p.zoom) to p.y + 30 / (h * p.zoom)
        val was = under(at); val now = under(at.pinched(1.4, 0.0, 10.0, 30.0, w, h, across, down))
        assertEquals(was.first, now.first, 1e-9)
        assertEquals(was.second, now.second, 1e-9)
    }

    /** `web/test/place.json`, where this module is beside it. */
    @Test
    fun itMovesAndPinchesAsTheWebDoes() {
        val file = File("../../web/test/place.json")
        assumeTrue(file.isFile, "no web/test/place.json")
        val cases = Json.parseToJsonElement(file.readText()).jsonArray.map { it.jsonObject }
        assertTrue(cases.isNotEmpty())
        for (case in cases) {
            fun number(key: String) = case[key]!!.jsonPrimitive.double
            fun pair(key: String) = case[key]!!.jsonArray.map { it.jsonPrimitive.double }
            fun place(key: String) = case[key]!!.jsonObject.let { p -> listOf("x", "y", "zoom", "turn").map { p[it]!!.jsonPrimitive.double } }
            val start = place("start").let { PhotoPlace(it[0], it[1], it[2], it[3]) }
            val (w, h) = pair("image"); val (across, down) = pair("canvas"); val (px, py) = pair("at"); val (dx, dy) = pair("drag")
            fun near(key: String, got: PhotoPlace) = place(key).zip(listOf(got.x, got.y, got.zoom, got.turn)).forEach { (a, b) -> assertEquals(a, b, 1e-9, "$key $case") }
            near("pinched", start.pinched(number("times"), number("by"), px, py, w, h, across, down))
            near("moved", start.moved(dx, dy, w, h, across, down))
        }
    }

    /** The live wallpaper's strip of a turned photo is on the photo at every corner. */
    @Test
    fun aTurnedPhotoFillsTheStripItSlidesIn() {
        for (turn in -180..180 step 15) for (zoom in listOf(1.0, 2.0)) for (x in listOf(0.0, 0.5, 0.8)) for (turning in listOf(false, true)) for (tilting in listOf(false, true)) {
            val at = PhotoPlace(x, 0.4, zoom, turn.toDouble())
            val fit = WallpaperMotion.fit(turning, tilting, across, down, w, h, at)
            val fw = fit.width.toDouble(); val fh = fit.height.toDouble()
            val own = fit.scale / at.copy(zoom = 1.0).scale(w, h, fw, fh)
            assertTrue(own > 0.98, "$at $turning $tilting $own")
            if (turning) assertTrue(fw >= across * (1 + 2 * WallpaperMotion.TURN_LEAST) - 1)
            val put = at.copy(zoom = own).fitted(w, h, fw, fh)
            val scale = put.scale(w, h, fw, fh); val (cos, sin) = put.bearing
            for (cx in listOf(-fw / 2, fw / 2)) for (cy in listOf(-fh / 2, fh / 2)) {
                val u = put.x + (cos * cx + sin * cy) / (w * scale); val v = put.y + (cos * cy - sin * cx) / (h * scale)
                assertTrue(u > -1e-9 && u < 1 + 1e-9 && v > -1e-9 && v < 1 + 1e-9, "$at $u $v")
            }
        }
    }

    @Test
    fun itIsKept() {
        val place = PhotoPlace(0.25, 0.75, 1.5)
        assertEquals(place, PhotoPlace.read(place.write()))
        assertEquals(3, place.write().split(" ").size)
        val turned = place.copy(turn = -32.5)
        assertEquals(turned, PhotoPlace.read(turned.write()))
        for (text in listOf("", "0.5 0.5", "a b c", "0.5 0.5 NaN")) assertNull(PhotoPlace.read(text), text)
    }

    /** The live wallpaper's picture: cut wide enough to turn, with the place at its middle. */
    @Test
    fun aSlidingPictureKeepsItsPlace() {
        for (zoom in listOf(1.0, 1.7, 3.0)) for (x in listOf(0.0, 0.3, 0.5, 1.0)) for (turning in listOf(false, true)) for (tilting in listOf(false, true)) {
            val still = if (tilting) 1 + WallpaperMotion.TILT_ROOM else 1.0
            val at = PhotoPlace(x, 0.5, zoom)
            val fit = WallpaperMotion.fit(turning, tilting, across, down, w, h, at)
            val own = fit.scale / maxOf(fit.width / w, fit.height / h)
            assertTrue(own > 0.99 && own < PhotoPlace.ZOOM_MAX + 0.01, "$zoom $x $own")
            assertEquals(zoom * still, fit.scale, 1e-9)
            assertTrue(fit.width >= across * (still + if (turning) 2 * WallpaperMotion.TURN_LEAST else 0.0) - 1e-6)
            val wanted = at.fitted(w, h, across * still, down * still)
            val put = wanted.copy(zoom = own.coerceIn(1.0, 3.0)).fitted(w, h, fit.width.toDouble(), fit.height.toDouble())
            // No further off than the least a turn needs, and only at the photo's own sides.
            val off = kotlin.math.abs(put.x - wanted.x) * w * fit.scale / across
            assertTrue(off <= (if (turning) WallpaperMotion.TURN_LEAST else 0.0) + 0.02, "$zoom $x $turning $off")
            if (x == 0.3) assertEquals(0.0, off, 0.02)
        }
    }
}
