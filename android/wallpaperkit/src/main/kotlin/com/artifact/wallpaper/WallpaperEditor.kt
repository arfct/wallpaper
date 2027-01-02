package com.artifact.wallpaper

import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.widget.Toast
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import com.artifact.wallpaper.core.ColorWallpaper
import com.artifact.wallpaper.core.PhotoPlace
import com.artifact.wallpaper.core.WallpaperLink

/**
 * Where a photo for the wallpaper can come from, in the order the sheet's
 * photo menu lists them. The pickers need no permission: each hands back the
 * one picture picked. The camera needs Camera only in an app that declares it.
 */
enum class WallpaperSource(val title: String) {
    /** Android's photo picker: the phone's photos, and Google Photos or another cloud app where one is set up. */
    Photos("Choose Photo"),

    /**
     * Android's file picker: Downloads, the phone's storage, and under
     * Browse files in other apps, every app that hands back a picture
     * (Drive, Google Photos, a gallery). Android 14 and later sends a
     * request for any app's picture (`ACTION_GET_CONTENT`) to the photo
     * picker, so that is no third way in.
     */
    Files("Choose File"),

    /** The phone's camera app, for one photo it saves into the app's cache. */
    Camera("Camera"),
}

/** What [WallpaperSheet] or [WallpaperEditorScreen] edits, and what it does when it is applied. On the main thread. */
class WallpaperEditor(private val context: Context) {
    private val main = Handler(Looper.getMainLooper())
    private val host get() = OwnWallpaper.host

    private companion object {
        val FIRST = ColorWallpaper.Spec(ColorWallpaper.parse(ColorWallpaper.SWATCHES[0])!!, gradient = true)
    }

    /** The look the sheet opens on, or null while it is down. */
    var start by mutableStateOf<ColorWallpaper.Spec?>(null)

    /** Whether the sheet is on a photo, washed or not, rather than a color. */
    var photoMode by mutableStateOf(false)
        private set

    /** The photo on the sheet: the kept one, or one just picked there; null for none yet. */
    var photo by mutableStateOf<Bitmap?>(null)
        private set

    /** What part of [photo] shows. */
    var place by mutableStateOf(PhotoPlace())
        internal set

    /**
     * What the app shows on the wallpaper, such as a launcher's home screen,
     * for [WallpaperEditorScreen] to draw over its preview: the whole display,
     * clear where the wallpaper shows. Set after [open], and again when the
     * display's shape changes: one of another shape isn't shown. Closing lets
     * it go. Without one, the editor has no button for it.
     */
    var overlay by mutableStateOf<ImageBitmap?>(null)

    /** What [WallpaperEditorScreen] has chosen, while it is up. */
    internal var model by mutableStateOf<EditorModel?>(null)
        private set

    /** Whether Apply is still keeping the look: a photo's file takes seconds. */
    var keeping by mutableStateOf(false)
        private set

    /** Only [WallpaperEditorScreen] has the setting, so only its Apply saves. */
    private val saves get() = model != null && OwnWallpaper.savesToPhotos(context)

    /** Counts the photos picked on the sheet. */
    var picks by mutableStateOf(0)
        private set

    /** Whether [photo] was picked on the sheet, so Apply keeps it. */
    private var photoNew = false

    /** [photo]'s address, if it came from the web. A link can have only that. */
    internal var source by mutableStateOf<String?>(null)
        private set

    /** Opens a place to pick a photo from; [WallpaperPhotoPicker] sets it while its activity is there. */
    var picker: ((WallpaperSource) -> Unit)? = null

    /** Puts up the sheet: on [spec], or the look kept, or a first gradient. It is on the kept photo where the wallpaper is one, unless [spec] is a color's, with no wash. */
    fun open(spec: ColorWallpaper.Spec? = null) {
        val kept = (spec == null || spec.wash != null) && OwnWallpaper.hasPicture(context)
        photoMode = kept
        photo = null; photoNew = false
        place = if (kept) OwnWallpaper.place(context) else PhotoPlace()
        source = if (kept) OwnWallpaper.source(context) else null
        start = spec ?: OwnWallpaper.look(context) ?: FIRST
        model = EditorModel(this, start!!)
        if (kept) {
            val metrics = context.resources.displayMetrics
            Thread {
                val read = OwnWallpaper.photo(context, metrics.widthPixels, metrics.heightPixels)
                main.post { if (start != null && !photoNew) photo = read }
            }.start()
        }
        log { "sheet photo=$kept" }
    }

    /** Opens the editor on a link's wallpaper. Its image comes after its colors; as with any other look, Apply keeps it. */
    fun open(link: WallpaperLink) {
        open(link.spec.copy(wash = null))
        val (address, wash) = (link.image ?: return) to (link.spec.wash ?: return)
        val opened = model
        val before = picks
        Thread {
            val read = WebImage.read(address)
            main.post {
                // Closed, or another was chosen since.
                if (model !== opened || picks != before) return@post
                if (read == null) { Toast.makeText(context, "The image couldn't be loaded from its address.", Toast.LENGTH_LONG).show(); return@post }
                photo = read; photoNew = true; photoMode = true; place = link.place; source = address; picks++
                opened?.photoLinked(wash)
            }
        }.start()
    }

    /** Opens [source] for a photo for the sheet. */
    fun pick(source: WallpaperSource) { picker?.invoke(source) }

    /** Takes the photo off the sheet: it is back on a color, with the texture and curve it has, and Apply keeps that in the photo's place. */
    fun removePhoto() { photo = null; photoNew = false; photoMode = false; place = PhotoPlace(); source = null }

    /** A photo turned off, for when it is turned on again. */
    internal class Taken(val photo: Bitmap?, val new: Boolean, val place: PhotoPlace, val source: String?)

    internal fun takePhoto(): Taken = Taken(photo, photoNew, place, source).also { removePhoto() }

    /** Puts back a photo turned off. One kept may have been read since. */
    internal fun putPhoto(taken: Taken) { photo = taken.photo ?: photo; photoNew = taken.new; photoMode = true; place = taken.place; source = taken.source }

    /** Puts the editor on the wallpaper a new install starts with. As with any other look, Apply keeps it. */
    internal fun reset() {
        val was = model ?: return
        removePhoto()
        start = FIRST
        model = EditorModel(this, FIRST).also { it.full = was.full; it.overlaid = was.overlaid; it.picture.value = was.picture.value }
    }

    /** Closes the sheet and lets its photo go. */
    fun close() { start = null; photo = null; overlay = null; photoNew = false; source = null; model = null }

    /**
     * Keeps the sheet's look: [spec] as the color, or with [onPhoto] the
     * sheet's photo at [place] and [spec]'s wash and effects on it, if any; then,
     * where it is not the wallpaper yet, opens Android's preview of it.
     */
    fun keep(spec: ColorWallpaper.Spec, onPhoto: Boolean) {
        if (keeping) return
        if (!onPhoto) { keepColor(spec.copy(wash = null)); return }
        val picked = photo.takeIf { photoNew }
        val place = place
        val source = source
        val saving = saves
        keeping = true
        Thread {
            val kept = OwnWallpaper.savePicture(context, picked, spec, place, source)
            main.post { keeping = false; close() }
            finish(kept, "photo new=${picked != null} wash=${spec.wash?.let { ColorWallpaper.write(spec) } ?: "none"}", saving)
        }.start()
    }

    /** Keeps [spec], then, where it is not the wallpaper yet, opens Android's preview of it, as a picked photo does. */
    fun keepColor(spec: ColorWallpaper.Spec) {
        if (keeping) return
        val saving = saves
        keeping = true
        Thread {
            val kept = OwnWallpaper.saveColor(context, spec)
            // Closed once kept, so the wallpaper goes from the tried color to the kept one with no step back to the old.
            main.post { keeping = false; close() }
            finish(kept, "color ${ColorWallpaper.write(spec)}", saving)
        }.start()
    }

    /** A picture came back from a [WallpaperSource]: shown on the sheet, and kept only by its Apply; with the sheet down, kept at once. */
    fun picked(uri: Uri?) {
        if (uri == null) return
        if (start != null) {
            Thread {
                val read = OwnWallpaper.read(context, uri)
                log { "sheet photo ${read?.let { "${it.width}x${it.height}" } ?: "not read"}" }
                if (read != null) main.post { if (start != null) { photo = read; photoNew = true; photoMode = true; place = PhotoPlace(); source = null; picks++; model?.photoPicked() } }
            }.start()
            return
        }
        Thread { finish(OwnWallpaper.save(context, uri), "picked") }.start()
    }

    /** Android's preview of the wallpaper, with its Set wallpaper: that is the person's. */
    fun preview() {
        val started = runCatching { context.startActivity(OwnWallpaper.applyIntent(context)) }.onFailure { Log.e(host.tag, "wallpaper preview not opened: $it") }.isSuccess
        log { "preview${if (started) "" else " (refused)"}" }
    }

    /** [saving] also saves a picture of it to the phone's photos. */
    private fun finish(kept: Boolean, what: String, saving: Boolean = false) {
        val inUse = OwnWallpaper.inUse(context)
        log { "$what kept=$kept inUse=$inUse" }
        if (kept && saving) OwnWallpaper.saveToPhotos(context).let { saved ->
            main.post { Toast.makeText(context, if (saved) "Saved to Photos" else "The wallpaper couldn't be saved to Photos.", Toast.LENGTH_SHORT).show() }
        }
        if (kept && !inUse) main.post { preview() }
    }

    private inline fun log(message: () -> String) { if (host.debug) Log.i(host.tag, "home own wallpaper ${message()}") }
}
