package com.artifact.wallpaper.core

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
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
        val was = under(at); val now = under(at.zoomed(1.4, 10.0, 30.0, w, h, across, down))
        assertEquals(was.first, now.first, 1e-9)
        assertEquals(was.second, now.second, 1e-9)
    }

    @Test
    fun itIsKept() {
        val place = PhotoPlace(0.25, 0.75, 1.5)
        assertEquals(place, PhotoPlace.read(place.write()))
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
