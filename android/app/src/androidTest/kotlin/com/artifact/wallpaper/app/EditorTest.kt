package com.artifact.wallpaper.app

import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.view.WindowManager
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.test.platform.app.InstrumentationRegistry
import com.artifact.wallpaper.OwnWallpaper
import com.artifact.wallpaper.core.ColorWallpaper
import com.artifact.wallpaper.core.PhotoPlace
import java.io.File
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test

/** The editor by touch, on a phone or an emulator. It replaces the wallpaper kept there. */
class EditorTest {
    // Without a rule for the activity, whose launcher refuses a device with Don't keep activities on.
    @get:Rule val rule = createEmptyComposeRule()
    private lateinit var activity: MainActivity
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val app get() = instrumentation.targetContext.applicationContext as WallpaperApp
    private val editor get() = app.editor
    private val line = "gradient 0.80000 0.12000 90.000 0.30000 0.10000 280.000"

    private fun node(tag: String) = rule.onNodeWithTag(tag, useUnmergedTree = true)
    private fun tap(tag: String) { node(tag).performClick(); rule.waitForIdle() }
    private fun SemanticsNodeInteraction.says(): String = fetchSemanticsNode().config[SemanticsProperties.StateDescription]

    /** Opens the editor on [line] and nothing beside it, as an app from before light and place left it. */
    @Before
    fun kept() {
        rule.runOnUiThread { editor.close() }
        File(app.filesDir, "wallpaper").apply { deleteRecursively(); mkdirs() }
        OwnWallpaper.colorFile(app).writeText(line)
        rule.runOnUiThread { editor.open() }
        activity = instrumentation.startActivitySync(Intent(app, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)) as MainActivity
        rule.waitForIdle()
    }

    @After
    fun closed() = rule.runOnUiThread { activity.finish(); editor.close() }

    /** Drags a slider's thumb from where it is until it is [share] along. */
    private fun drag(tag: String, from: Float, share: Float) {
        node(tag).performTouchInput {
            val inset = 11 * density
            fun at(s: Float) = Offset(inset + s * (width - 2 * inset), centerY)
            down(at(from))
            for (i in 1..12) moveTo(at(from + (share - from) * i / 12))
            up()
        }
        rule.waitForIdle()
    }

    /** A finger near a stop goes to it, and one farther off doesn't; a screen reader goes where it says. */
    private fun slides(tag: String, start: Float, stop: Float, at: String, off: Float, past: String, says: Int, said: String) {
        drag(tag, start, stop + 0.022f)
        assertEquals(at, node(tag).says())
        drag(tag, stop, off)
        assertEquals(past, node(tag).says())
        node(tag).performSemanticsAction(SemanticsActions.SetProgress) { it(says.toFloat()) }
        assertEquals(said, node(tag).says())
    }

    @Test
    fun eachSliderStopsUnderAFingerOnly() {
        tap("effect-texture")
        slides("texture-depth", 1f, 0.25f, "25%", 0.4f, "40%", 51, "51%")
        slides("texture-size", 1 / 3f, 2 / 3f, "150%", 0.8f, "170%", 101, "101%")
        tap("effect-bend")
        slides("curve-amount", 0.75f, 0.25f, "50% concave", 0.4f, "20% concave", -51, "51% concave")
        tap("effect-lighting")
        slides("highlight-amount", 0.2f, 0.75f, "75%", 0.6f, "60%", 99, "99%")
        photo()
        node("photo-files").assertExists(); node("photo-photos").assertExists(); node("wash-amount").assertDoesNotExist()
        slides("photo-blur", 0.5f, 0.25f, "50%", 0.4f, "80%", 101, "101%")
        tap("effect-color")
        slides("wash-amount", 1f, 0.5f, "50%", 0.4f, "40%", 24, "24%")
    }

    @Test
    fun effectsAreAddedAndTakenOff() {
        node("effect-lighting").assertIsNotEnabled()
        for (effect in listOf("effect-texture", "effect-bend")) {
            assertEquals("Off", node(effect).says())
            tap(effect)
            assertEquals("On", node(effect).says())
            node("effect-lighting").assertIsEnabled()
            tap("effect-lighting")
            assertEquals("On", node("effect-lighting").says())
            tap("effect-remove")
            assertEquals("Off", node("effect-lighting").says())
            tap(effect); tap("effect-remove")
            assertEquals("Off", node(effect).says())
        }
        photo()
        assertEquals("On", node("effect-image").says())
        tap("effect-remove")
        assertEquals("Off", node("effect-image").says())
        assertFalse(editor.photoMode)
    }

    /** Only a texture blurs the photo, so without one there is nothing for Blur to change. */
    @Test
    fun blurNeedsATexture() {
        photo()
        node("photo-blur").assertIsNotEnabled()
        tap("effect-texture"); tap("effect-image")
        node("photo-blur").assertIsEnabled()
        assertEquals("100%", node("photo-blur").says())
    }

    /** Puts a photo twice as wide as it is tall in the editor, as the picker would. */
    private fun photo() {
        val file = File(app.cacheDir, "test.png")
        val photo = Bitmap.createBitmap(1600, 800, Bitmap.Config.ARGB_8888)
        for (x in 0 until 1600 step 100) for (y in 0 until 800 step 100) android.graphics.Canvas(photo).drawRect(x.toFloat(), y.toFloat(), x + 100f, y + 100f, android.graphics.Paint().apply { color = android.graphics.Color.rgb(x / 7, y / 4, if ((x + y) / 100 % 2 == 0) 200 else 60) })
        file.outputStream().use { photo.compress(Bitmap.CompressFormat.PNG, 100, it) }
        val was = editor.picks
        rule.runOnUiThread { editor.picked(Uri.fromFile(file)) }
        rule.waitUntil(5000) { editor.picks > was }
        rule.waitForIdle()
    }

    private fun swipe(from: Offset, to: Offset) {
        node("editor-touch").performTouchInput {
            fun at(p: Offset) = Offset(p.x * width, p.y * height)
            down(at(from))
            for (i in 1..12) moveTo(at(from + (to - from) * (i / 12f)))
            up()
        }
        rule.waitForIdle()
    }

    @Test
    fun aDragOnThePreviewChangesTheEffect() {
        tap("effect-texture")
        swipe(Offset(0.5f, 0.6f), Offset(0.5f, 0.7f))
        val size = node("texture-size").says().removeSuffix("%").toInt()
        assertTrue("$size", size in 150..200)
        tap("effect-bend")
        swipe(Offset(0.5f, 0.3f), Offset(0.5f, 0.6f))
        assertTrue(node("curve-amount").says(), node("curve-amount").says().endsWith("concave"))
        tap("effect-lighting")
        swipe(Offset(0.3f, 0.3f), Offset(0.75f, 0.25f))
        assertEquals("75% across, 25% down", node("editor-touch").says())
        photo()
        swipe(Offset(0.6f, 0.5f), Offset(0.2f, 0.5f))
        assertTrue(editor.place.x > 0.55)
        node("editor-touch").performTouchInput {
            down(0, Offset(width * 0.4f, centerY)); down(1, Offset(width * 0.6f, centerY))
            for (i in 1..10) { updatePointerTo(0, Offset(width * (0.4f - 0.02f * i), centerY)); updatePointerTo(1, Offset(width * (0.6f + 0.02f * i), centerY)); move() }
            up(0); up(1)
        }
        assertEquals(3.0, editor.place.zoom, 0.05)
    }

    @Test
    fun anotherActivityGoesOnFromTheSameEdit() {
        tap("effect-bend")
        drag("curve-amount", 0.75f, 0f)
        val next = instrumentation.addMonitor(MainActivity::class.java.name, null, false)
        rule.runOnUiThread { activity.recreate() }
        activity = instrumentation.waitForMonitorWithTimeout(next, 10_000) as MainActivity
        rule.waitForIdle()
        assertEquals("100% concave", node("curve-amount").says())
    }

    /** An app's own screen is over the wallpaper, alone once the picker is put away, and goes with the editor. */
    @Test
    fun theOverlayIsShownAndHidden() {
        node("editor-overlay").assertDoesNotExist()
        val display = activity.getSystemService(WindowManager::class.java).maximumWindowMetrics.bounds
        fun overlay(w: Int, h: Int) { rule.runOnUiThread { editor.overlay = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888).asImageBitmap() }; rule.waitForIdle() }
        overlay(display.width() / 2, display.height() / 2)
        node("editor-overlaid").assertExists(); node("color-top").assertExists()
        node("editor-picking").performTouchInput { click(Offset(width * 0.95f, height * 0.98f)) }
        rule.waitForIdle()
        node("editor-overlaid").assertExists(); node("color-top").assertDoesNotExist()
        tap("editor-overlay")
        node("editor-overlaid").assertDoesNotExist(); node("color-top").assertExists()
        tap("editor-overlay")
        node("editor-overlaid").assertExists()
        // One of the display before it was turned.
        overlay(display.height() / 2, display.width() / 3)
        node("editor-overlaid").assertDoesNotExist(); node("editor-overlay").assertDoesNotExist()
        rule.runOnUiThread { editor.close() }
        assertNull(editor.overlay)
    }

    @Test
    fun cancelKeepsTheWallpaper() {
        tap("effect-texture")
        tap("editor-cancel")
        assertNull(editor.start)
        assertEquals(line, OwnWallpaper.colorFile(app).readText())
        assertNull(OwnWallpaper.trying)
    }

    /** Apply keeps the light and the photo's place beside the line, and the editor opens on them again. */
    @Test
    fun applyKeepsTheLightAndThePlace() {
        assertNull(OwnWallpaper.look(app)!!.light)
        assertEquals(PhotoPlace(), OwnWallpaper.place(app))
        tap("effect-texture"); tap("effect-lighting")
        swipe(Offset(0.3f, 0.3f), Offset(0.75f, 0.25f))
        photo()
        swipe(Offset(0.6f, 0.5f), Offset(0.3f, 0.5f))
        val place = editor.place
        tap("editor-apply")
        rule.waitUntil(20_000) { editor.start == null }
        val text = OwnWallpaper.colorFile(app).readText()
        assertNotNull(ColorWallpaper.read(text))
        assertFalse(text, "light" in text)
        assertEquals(0.75, OwnWallpaper.look(app)!!.light!!.x, 0.01)
        assertEquals(place.x, OwnWallpaper.place(app).x, 1e-4)
        // Android's preview may be over the app by now, so what it opens on is read from the editor.
        rule.runOnUiThread { editor.open() }
        assertEquals(place.x, editor.place.x, 1e-4)
        assertEquals(0.25, editor.start!!.light!!.y, 0.01)
        // A color put in its place later has neither.
        assertTrue(OwnWallpaper.saveColor(app, ColorWallpaper.read(line)!!))
        assertFalse(OwnWallpaper.placedFile(app).exists())
    }
}
