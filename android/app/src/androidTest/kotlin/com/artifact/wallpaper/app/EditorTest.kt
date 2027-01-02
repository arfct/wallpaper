package com.artifact.wallpaper.app

import android.content.ContentUris
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.provider.MediaStore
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
import kotlin.math.cos
import kotlin.math.sin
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

    /** An effect's switch turns it off, and on again as it was. */
    @Test
    fun effectsAreTurnedOffAndOn() {
        node("effect-lighting").assertIsNotEnabled()
        for ((effect, slider) in listOf("effect-texture" to "texture-depth", "effect-bend" to "curve-amount")) {
            assertEquals("Off", node(effect).says())
            tap(effect)
            assertEquals("On", node(effect).says())
            node(slider).performSemanticsAction(SemanticsActions.SetProgress) { it(31f) }
            val set = node(slider).says()
            node("effect-lighting").assertIsEnabled()
            tap("effect-lighting")
            assertEquals("On", node("effect-lighting").says())
            tap("effect-switch")
            assertEquals("Off", node("effect-lighting").says())
            tap(effect); tap("effect-switch")
            assertEquals("Off", node(effect).says())
            node(slider).assertIsNotEnabled()
            tap("effect-switch")
            assertEquals("On", node(effect).says())
            assertEquals(set, node(slider).says())
            tap("effect-switch")
        }
        photo()
        swipe(Offset(0.6f, 0.5f), Offset(0.3f, 0.5f))
        val place = editor.place
        tap("effect-switch")
        assertEquals("Off", node("effect-image").says())
        assertFalse(editor.photoMode)
        tap("effect-switch")
        assertEquals("On", node("effect-image").says())
        assertEquals(place, editor.place)
        assertNotNull(editor.photo)
    }

    /** Two fingers turn the photo, and it opens turned again. */
    @Test
    fun aPinchTurnsThePhoto() {
        photo()
        node("editor-touch").performTouchInput {
            val r = width * 0.3f
            fun at(degrees: Double, way: Int) = Offset(centerX + way * r * cos(Math.toRadians(degrees)).toFloat(), centerY + way * r * sin(Math.toRadians(degrees)).toFloat())
            down(0, at(0.0, -1)); down(1, at(0.0, 1))
            for (i in 1..10) { updatePointerTo(0, at(i * 3.0, -1)); updatePointerTo(1, at(i * 3.0, 1)); move() }
            up(0); up(1)
        }
        rule.waitForIdle()
        assertEquals(30.0, editor.place.turn, 0.5)
        assertTrue(node("editor-touch").says(), node("editor-touch").says().endsWith("turned 30°"))
        shoot("turned")
        tap("editor-apply")
        rule.waitUntil(20_000) { editor.start == null }
        assertEquals(30.0, OwnWallpaper.place(app).turn, 0.5)
        rule.runOnUiThread { editor.open() }
        assertEquals(30.0, editor.place.turn, 0.5)
    }

    /** Reset puts the editor on a new install's wallpaper, and only Apply keeps it. */
    @Test
    fun resetStartsOver() {
        tap("effect-texture")
        shoot("texture on")
        tap("effect-switch")
        shoot("texture off")
        tap("effect-switch")
        photo()
        tap("editor-more")
        shoot("menu")
        tap("editor-reset")
        rule.waitForIdle()
        assertFalse(editor.photoMode)
        for (effect in listOf("effect-image", "effect-texture")) assertEquals("Off", node(effect).says())
        assertEquals(line, OwnWallpaper.colorFile(app).readText())
        shoot("reset")
        tap("effect-bend")
        assertEquals("On", node("effect-bend").says())
    }

    /** With the setting on, Apply saves a picture of the display's size to the phone's photos. */
    @Test
    fun applySavesToPhotosWhenAsked() {
        val bounds = activity.getSystemService(WindowManager::class.java).maximumWindowMetrics.bounds
        fun saved(): List<Pair<Uri, Pair<Int, Int>>> = app.contentResolver.query(
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI, arrayOf(MediaStore.Images.Media._ID, MediaStore.Images.Media.WIDTH, MediaStore.Images.Media.HEIGHT), null, null, null,
        )!!.use { c -> buildList { while (c.moveToNext()) add(ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, c.getLong(0)) to (c.getInt(1) to c.getInt(2))) } }
        val before = saved().map { it.first }.toSet()
        try {
            tap("editor-more"); tap("editor-saves")
            assertTrue(OwnWallpaper.savesToPhotos(app))
            rule.runOnUiThread { editor.keepColor(ColorWallpaper.read(line)!!) }
            rule.waitUntil(30_000) { saved().any { it.first !in before && it.second.first > 0 } }
            val new = saved().filter { it.first !in before }
            assertEquals(listOf(bounds.width() to bounds.height()), new.map { it.second })
            new.forEach { app.contentResolver.delete(it.first, null, null) }
        } finally { OwnWallpaper.setSavesToPhotos(app, false) }
    }

    /** A picture of the screen, kept in the app's files for a person to look at. */
    private fun shoot(name: String) {
        Thread.sleep(1200)
        val picture = instrumentation.uiAutomation.takeScreenshot() ?: return
        File(app.getExternalFilesDir(null), "shots").apply { mkdirs() }.resolve("$name.png").outputStream().use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) }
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
