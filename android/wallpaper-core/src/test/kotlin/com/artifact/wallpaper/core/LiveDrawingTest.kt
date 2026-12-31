package com.artifact.wallpaper.core

import java.util.concurrent.CancellationException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class LiveDrawingTest {
    // Each thread's work waits here until the test runs it, so nothing depends on time.
    private val rough = ArrayDeque<() -> Unit>()
    private val sharp = ArrayDeque<() -> Unit>()
    private val pauses = ArrayDeque<() -> Unit>()
    private val sketched = ArrayList<Pair<Int, Int>>()
    private val shown = ArrayList<String>()
    private var stoppedAt = ArrayList<Int>()
    private var now = 0L
    private var takes = 10L

    private val drawing = LiveDrawing<Int, String>(
        main = { it.run() }, rough = { rough += it::run }, sharp = { sharp += it::run }, later = { ms, run -> assertEquals(150L, ms); pauses += run },
        sketch = { look, coarse -> sketched += look to coarse; now += takes; "rough $look" },
        finish = { look, stopped -> if (stopped()) { stoppedAt += look; throw CancellationException() }; "full $look" },
        clock = { now }, show = { shown += it },
    )

    @Test
    fun onlyTheNewestLookWaits() {
        for (look in 1..5) drawing.ask(look)
        assertEquals(1, rough.size)
        rough.removeFirst()()
        // The one under way finished and is shown, and those between it and the newest never are.
        assertEquals(listOf("rough 1"), shown)
        assertEquals(1, rough.size)
        rough.removeFirst()()
        assertEquals(listOf("rough 1", "rough 5"), shown)
        assertTrue(rough.isEmpty())
    }

    @Test
    fun theFullDrawingWaitsForAPause() {
        drawing.ask(1); drawing.ask(2)
        while (rough.isNotEmpty()) rough.removeFirst()()
        pauses.removeFirst()()
        assertTrue(sharp.isEmpty())
        pauses.removeFirst()()
        sharp.removeFirst()()
        assertEquals("full 2", shown.last())
    }

    @Test
    fun theNextLookStopsTheFullDrawing() {
        val began = CountDownLatch(1); val ended = CountDownLatch(1)
        val rows = AtomicInteger()
        val draws = Executors.newSingleThreadExecutor()
        var full = 0
        val drawing = LiveDrawing<Int, String>(
            main = { it.run() }, rough = {}, sharp = draws, later = { _, run -> pauses += run }, sketch = { _, _ -> null },
            finish = { _, stopped ->
                try {
                    while (!stopped()) { rows.incrementAndGet(); began.countDown(); Thread.sleep(1) }
                    throw CancellationException()
                } finally { ended.countDown() }
            }, show = { full++ },
        )
        drawing.ask(1)
        pauses.removeFirst()()
        assertTrue(began.await(5, TimeUnit.SECONDS))
        drawing.ask(2)
        assertTrue(ended.await(5, TimeUnit.SECONDS))
        draws.shutdown()
        assertTrue(draws.awaitTermination(5, TimeUnit.SECONDS))
        assertEquals(0, full)
    }

    @Test
    fun aDrawingAfterANewerOneIsDropped() {
        drawing.ask(1)
        pauses.removeFirst()()
        sharp.removeFirst()()
        rough.removeFirst()()
        assertEquals(listOf("full 1"), shown)
        // A full one that finished as the next look came is as late.
        drawing.ask(2)
        pauses.removeFirst()()
        val late = sharp.removeFirst()
        drawing.ask(3)
        late()
        assertEquals(listOf("full 1"), shown)
    }

    @Test
    fun aSlowRoughDrawingHasFewerPixels() {
        takes = 50
        for (look in 1..6) { drawing.ask(look); rough.removeFirst()() }
        assertEquals(listOf(2, 3, 4, 4, 4, 4), sketched.map { it.second })
        takes = 2
        for (look in 7..11) { drawing.ask(look); rough.removeFirst()() }
        assertEquals(listOf(4, 3, 2, 1, 1), sketched.drop(6).map { it.second })
    }

    @Test
    fun nothingIsShownOnceClosed() {
        drawing.ask(1)
        drawing.close()
        rough.removeFirst()()
        pauses.removeFirst()()
        assertTrue(shown.isEmpty() && sharp.isEmpty())
    }

    /** Every drawing that can be stopped: the gradient alone, on a surface, and a photo. */
    private val drawings: List<(() -> Boolean) -> ByteArray> = run {
        val w = 120; val h = 400
        val color = ColorWallpaper.read("gradient 0.80000 0.12000 90.000 0.30000 0.10000 280.000")!!
        val bent = color.copy(texture = WallpaperTexture.Texture(WallpaperTexture.Kind.Reeded), curve = WallpaperCurve.Curve(WallpaperCurve.Axis.Pillow), reflect = 0.7, light = ColorWallpaper.Point(0.3, 0.4))
        val photo = ByteArray(w * h * 4) { (it * 7).toByte() }
        listOf(
            { ColorWallpaper.render(color, w, h, stopped = it) },
            { ColorWallpaper.render(bent, w, h, stopped = it) },
            { PhotoWash.draw(photo, w, h, bent.copy(wash = PhotoWash.Wash(PhotoWash.Blend.Duotone)), w, h, stopped = it) },
        )
    }

    @Test
    fun aDrawingStopsPartWay() {
        for (draw in drawings) {
            val asked = AtomicInteger()
            draw { asked.incrementAndGet(); false }
            val whole = asked.get()
            assertTrue(whole > 5, "asked $whole times")
            asked.set(0)
            assertThrows(CancellationException::class.java) { draw { asked.incrementAndGet() > 3 } }
        }
    }

    @Test
    fun askingChangesNoPixel() {
        for (draw in drawings) assertArrayEquals(draw(ColorWallpaper.NEVER), draw { false })
    }

    @Test
    fun aStoppedTileIsNotKept() {
        val texture = WallpaperTexture.Texture(WallpaperTexture.Kind.Hammered, size = 1.37)
        assertThrows(CancellationException::class.java) { WallpaperTexture.tile(texture, 0.83, 90, 200) { true } }
        val tile = WallpaperTexture.tile(texture, 0.83, 90, 200)
        assertTrue(tile.values.any { it != 0f })
    }
}
