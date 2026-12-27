package com.artifact.wallpaper.core

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class WallpaperMotionTest {
    @Test
    fun settledAndStillIsTheWallpaperAsSet() {
        val p = WallpaperMotion.pose(1.0, 0.0, 0.0, 0.0, tilting = false)
        // Compared by value: -0.0 and 0.0 are the same place.
        for ((a, b) in listOf(0.5 to p.center, 0.0 to p.shift, 1.0 to p.bright, 1.0 to p.scale, 0.0 to p.dx, 0.0 to p.dy)) assertEquals(a, b, 1e-12)
    }

    @Test
    fun aWakeSlidesUpAndBrightensWithoutGoingBack() {
        var last = WallpaperMotion.pose(0.0, 0.0, 0.0, 0.0, false)
        assertTrue(last.shift < 0.0 && last.bright < 1.0 && last.dy > 0.0)
        for (i in 1..20) {
            val p = WallpaperMotion.pose(i / 20.0, 0.0, 0.0, 0.0, false)
            assertTrue(p.shift >= last.shift && p.bright >= last.bright && p.dy <= last.dy && p.scale <= last.scale)
            last = p
        }
    }

    @Test
    fun zoomDimsAndTiltMovesOnlyWhenTilting() {
        assertTrue(WallpaperMotion.pose(1.0, 1.0, 0.0, 0.0, false).bright < 1.0)
        assertEquals(0.5, WallpaperMotion.pose(1.0, 0.0, 1.0, 1.0, false).center)
        val tipped = WallpaperMotion.pose(1.0, 0.0, 1.0, 1.0, true)
        assertTrue(tipped.center > 0.5 && tipped.bright > 1.0 && tipped.dx < 0.0)
        // A picture's shift stays inside the room its scale makes on each side.
        assertTrue(kotlin.math.abs(tipped.dx) <= WallpaperMotion.TILT_ROOM / 2 && kotlin.math.abs(tipped.dy) <= WallpaperMotion.TILT_ROOM / 2)
    }

    @Test
    fun theGlintShowsOnlyTippedTowardTheLight() {
        val caught = WallpaperMotion.pose(1.0, 0.0, WallpaperMotion.GLINT_X, WallpaperMotion.GLINT_Y, tilting = true)
        assertEquals(1.0, caught.glint, 1e-9)
        assertEquals(0.0, WallpaperMotion.pose(1.0, 0.0, 0.0, 0.0, tilting = true).glint, 0.0)
        assertEquals(0.0, WallpaperMotion.pose(1.0, 0.0, 0.6, -0.5, tilting = true).glint, 0.0)
        assertEquals(0.0, WallpaperMotion.pose(1.0, 0.0, WallpaperMotion.GLINT_X, WallpaperMotion.GLINT_Y, tilting = false).glint, 0.0)
        assertEquals(0.0, WallpaperMotion.pose(1.0, 1.0, WallpaperMotion.GLINT_X, WallpaperMotion.GLINT_Y, tilting = true).glint, 1e-9)
        // It travels across the screen as the tilt passes the light.
        val before = WallpaperMotion.pose(1.0, 0.0, WallpaperMotion.GLINT_X + 0.2, WallpaperMotion.GLINT_Y, tilting = true)
        val after = WallpaperMotion.pose(1.0, 0.0, WallpaperMotion.GLINT_X - 0.2, WallpaperMotion.GLINT_Y, tilting = true)
        assertTrue(before.glintX < caught.glintX && caught.glintX < after.glintX)
    }

    @Test
    fun aSwipeMovesItTheWayThePagesGoAndHomeIsWhereItWasSet() {
        assertEquals(0.5, WallpaperMotion.offset(0.0))
        for (page in listOf(-1.0, 0.0, 0.4, 3.0)) assertEquals(page, WallpaperMotion.page(WallpaperMotion.offset(page), WallpaperMotion.PAGE_STEP), 1e-9)
        // A window that sets no offsets leaves it in the middle.
        assertEquals(0.0, WallpaperMotion.page(0.0, -1.0))
        assertEquals(0.0, WallpaperMotion.page(0.0, 0.0))
        var last = 1.0
        for (i in -10..30) {
            val center = WallpaperMotion.pose(1.0, 0.0, 0.0, 0.0, false, WallpaperMotion.turn(i / 10.0)).center
            assertTrue(center < last || i == -10)
            last = center
        }
        assertEquals(0.5, WallpaperMotion.pose(1.0, 0.0, 0.0, 0.0, false, WallpaperMotion.turn(0.0)).center, 1e-12)
    }

    @Test
    fun aPictureAlwaysCoversTheScreenAsItTurns() {
        val w = 1080.0; val h = 2424.0
        // The screen's shape, taller, landscape.
        for ((pw, ph) in listOf(1080.0 to 2424.0, 900.0 to 3200.0, 3200.0 to 2400.0)) for (turn in listOf(-1.0, -0.5, 0.0, 0.5, 1.0)) for (tilt in listOf(-1.0, 0.0, 1.0)) for (tilting in listOf(true, false)) {
            val p = WallpaperMotion.place(WallpaperMotion.pose(1.0, 0.0, tilt, tilt, tilting, turn), turn, w, h, pw, ph)
            assertTrue(p.x <= 1e-6 && p.x + pw * p.scale >= w - 1e-6, "$pw x $ph turn $turn tilt $tilt: $p")
            assertTrue(p.y <= 1e-6 && p.y + ph * p.scale >= h - 1e-6)
        }
        // Off, it is only covered and centered; a landscape one is no larger with it on, and moves left as the pages do.
        val still = WallpaperMotion.pose(1.0, 0.0, 0.0, 0.0, false)
        assertEquals(WallpaperMotion.Place(1.0, 0.0, 0.0), WallpaperMotion.place(still, null, w, h, w, h))
        assertEquals(WallpaperMotion.place(still, null, w, h, 3200.0, 2400.0), WallpaperMotion.place(still, 0.0, w, h, 3200.0, 2400.0))
        assertEquals(-WallpaperMotion.TURN_MOST / 2 * w, WallpaperMotion.place(still, 0.5, w, h, 3200.0, 2400.0).x - WallpaperMotion.place(still, 0.0, w, h, 3200.0, 2400.0).x, 1e-6)
    }

    @Test
    fun aPictureMadeReadyIsSlidAndNotScaled() {
        val w = 1080.0; val h = 2424.0
        // The screen's shape, small, taller, landscape, a panorama.
        for ((pw, ph) in listOf(1080.0 to 2424.0, 270.0 to 606.0, 900.0 to 3200.0, 3200.0 to 2400.0, 3200.0 to 800.0)) for (turning in listOf(true, false)) for (tilting in listOf(true, false)) {
            val fit = WallpaperMotion.fit(turning, tilting, w, h, pw, ph)
            for (turn in listOf(-1.0, -0.5, 0.0, 0.5, 1.0)) {
                val pose = WallpaperMotion.pose(1.0, 0.0, 0.7, -0.7, tilting)
                val whole = WallpaperMotion.place(pose, turn.takeIf { turning }, w, h, pw, ph)
                val ready = WallpaperMotion.place(pose, turn.takeIf { turning }, w, h, fit.width.toDouble(), fit.height.toDouble())
                assertEquals(1.0, ready.scale, 0.001, "$pw x $ph turning $turning tilting $tilting")
                // The same part of the picture is on the screen as if it were drawn whole.
                assertEquals(whole.x + pw * whole.scale / 2, ready.x + fit.width * ready.scale / 2, 1.5)
                assertTrue(ready.x <= 1e-6 && ready.x + fit.width * ready.scale >= w - 1e-6)
                assertTrue(ready.y <= 1e-6 && ready.y + fit.height * ready.scale >= h - 1e-6)
            }
        }
        // A panorama keeps only the width a swipe can show.
        assertEquals(1340, WallpaperMotion.fit(true, false, w, h, 3200.0, 800.0).width)
    }

    @Test
    fun theRampRunsFromTheTopColorToTheBottom() {
        val spec = ColorWallpaper.Spec(ColorWallpaper.parse("#b8336a")!!, gradient = true, second = ColorWallpaper.parse("#2a1b3d")!!)
        val ramp = ColorWallpaper.ramp(spec)
        val top = ColorWallpaper.p3(ColorWallpaper.fit(spec.first)); val bottom = ColorWallpaper.p3(ColorWallpaper.fit(spec.bottom))
        val last = ColorWallpaper.STEPS * 3
        for (k in 0..2) { assertEquals(top[k], ramp[k].toDouble(), 1e-6); assertEquals(bottom[k], ramp[last + k].toDouble(), 1e-6) }
    }
}
