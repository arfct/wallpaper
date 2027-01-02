package com.artifact.wallpaper

import android.app.WallpaperManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ColorSpace
import android.graphics.ImageDecoder
import android.net.Uri
import android.provider.MediaStore
import android.util.Log
import androidx.compose.runtime.Composable
import java.io.File
import com.artifact.wallpaper.core.ColorWallpaper
import com.artifact.wallpaper.core.PhotoPlace
import com.artifact.wallpaper.core.PhotoWash
import com.artifact.wallpaper.core.WallpaperCurve
import com.artifact.wallpaper.core.WallpaperMotion
import java.util.concurrent.CopyOnWriteArraySet
import kotlin.math.roundToInt

/**
 * The app's own wallpaper: a picture the person chose, kept in the app's
 * files, and drawn by its [OwnWallpaperService]. While it is the wallpaper,
 * the app has its pixels ([load]) without any permission.
 *
 * The app that embeds this names itself once, in `Application.onCreate`
 * ([install]), before Android can start the service.
 *
 * Android lets an app set a live wallpaper only through its own preview
 * ([applyIntent]): Set wallpaper there is the person's.
 *
 * In place of a picture it can be a color, or two as a gradient
 * ([ColorWallpaper]), kept as one line in `wallpaper/color.txt` and drawn
 * at the size asked for: keeping a picture or a color drops the other.
 * A color with a wash ([PhotoWash]) is kept beside the picture instead,
 * and the picture is drawn washed with it, on its curve and behind its
 * texture ([load]). Such a line always has a wash, one of nothing for a
 * photo with only a texture, since a line without one is a color.
 *
 * Where the light was put and what part of the photo shows are beside the
 * line, in `wallpaper/placed.txt` ([placedFile]): an app that reads a word it
 * doesn't know refuses the whole line.
 */
object OwnWallpaper {
    /**
     * What the embedding app decides.
     *
     * [service] is its own subclass of [OwnWallpaperService], declared in its
     * manifest. Android remembers a set wallpaper by that class's name, so
     * renaming it in an update takes the wallpaper off people's phones.
     * [prefs] is the preferences file the motion switches are kept in, and
     * [files] the authority of a FileProvider with a `camera/` cache path, or
     * null to leave Camera out of the sheet. [still] is true where nothing
     * should move, such as an e-ink screen. [about] is what the More menu's
     * About shows until it calls what it is given, or null to leave About
     * out. [links] has More share the wallpaper as a wallpaper.fyi link;
     * opening one is the app's to do ([WallpaperEditor.open]), and its image
     * needs the app to have INTERNET. [debug] turns on the log.
     */
    class Host(
        val service: Class<out OwnWallpaperService>,
        val prefs: String = "wallpaper",
        val files: String? = null,
        val tag: String = "Wallpaper",
        val debug: Boolean = false,
        val links: Boolean = false,
        val about: (@Composable (onDismiss: () -> Unit) -> Unit)? = null,
        val still: (Context) -> Boolean = { false },
    )

    private var installed: Host? = null
    val host: Host get() = checkNotNull(installed) { "OwnWallpaper.install was not called in Application.onCreate" }

    fun install(host: Host) { installed = host }

    /** The picture is kept this long on its longer side at most: a phone or a tablet's screen, sharp. */
    const val LONG_SIDE = 3200

    private val listeners = CopyOnWriteArraySet<() -> Unit>()

    fun file(context: Context): File = File(context.filesDir, "wallpaper/picture.png")

    fun component(context: Context): ComponentName = ComponentName(context, host.service)

    /** Whether the app's wallpaper is the home screen's now. */
    fun inUse(context: Context): Boolean =
        runCatching { WallpaperManager.getInstance(context).wallpaperInfo?.component == component(context) }.getOrDefault(false)

    fun colorFile(context: Context): File = File(context.filesDir, "wallpaper/color.txt")

    /** Where the light and the photo were put, a line for each that was: `light <x> <y>` and `photo <x> <y> <zoom>`, with its turn after them if it has one. A photo from the web has its address there too, `source <url>`. A wallpaper with none of them has no such file. */
    fun placedFile(context: Context): File = File(context.filesDir, "wallpaper/placed.txt")

    private fun placed(context: Context, name: String): String? =
        placedFile(context).takeIf { it.isFile }?.let { file -> runCatching { file.readLines() }.getOrNull() }?.firstOrNull { it.startsWith("$name ") }?.removePrefix("$name ")

    /** What part of the kept picture shows, the middle of it unless it was moved. */
    fun place(context: Context): PhotoPlace = placed(context, "photo")?.let(PhotoPlace::read) ?: PhotoPlace()

    /** The kept picture's address, if it came from the web. */
    fun source(context: Context): String? = placed(context, "source")

    /** Keeps where the light and the photo are, or that neither was put anywhere, and where the photo is from. */
    private fun writePlaced(context: Context, light: ColorWallpaper.Point?, place: PhotoPlace, source: String?) {
        val lines = listOfNotNull(light?.let { "light ${it.write()}" }, place.takeIf { it != PhotoPlace() }?.let { "photo ${it.write()}" }, source?.let { "source $it" })
        val target = placedFile(context)
        if (lines.isEmpty()) target.delete() else { target.parentFile?.mkdirs(); target.writeText(lines.joinToString("\n")) }
    }

    /** The line in `color.txt`, a color or a wash, with its light where that was put, or null. */
    fun look(context: Context): ColorWallpaper.Spec? =
        colorFile(context).takeIf { it.isFile }?.let { runCatching { ColorWallpaper.read(it.readText()) }.getOrNull() }
            ?.let { it.copy(light = placed(context, "light")?.let(ColorWallpaper.Point::read)) }

    /** The color kept in place of a picture, or null. */
    fun color(context: Context): ColorWallpaper.Spec? = look(context)?.takeIf { it.wash == null }

    /** The color washed over the kept picture, or null. */
    fun wash(context: Context): ColorWallpaper.Spec? = look(context)?.takeIf { it.wash != null && file(context).isFile }

    /** Whether the kept wallpaper is a picture, washed or not. */
    fun hasPicture(context: Context): Boolean = file(context).isFile && color(context) == null

    /** Whether there is a picture or a color kept. */
    fun has(context: Context): Boolean = file(context).isFile || color(context) != null

    /**
     * Keeps a picture's look from the Wallpaper sheet: [photo] as the
     * picture where it is a new one, and [spec]'s wash and effects on it, or none,
     * with the part of it at [place], and its address if it is from the web. Tells the listeners once. Off the main thread.
     */
    fun savePicture(context: Context, photo: Bitmap?, spec: ColorWallpaper.Spec?, place: PhotoPlace = if (photo == null) place(context) else PhotoPlace(), source: String? = if (photo == null) source(context) else null): Boolean {
        if (photo != null && !writePicture(context, photo, null)) return false
        if (!file(context).isFile) return false
        val look = if (spec != null && spec.wash == null && spec.lit) spec.copy(wash = PhotoWash.Wash(PhotoWash.Blend.None)) else spec
        val ok = runCatching {
            if (look?.wash != null) { colorFile(context).writeText(ColorWallpaper.write(look)) } else colorFile(context).delete()
            writePlaced(context, look?.light, place, source)
            true
        }.onFailure { Log.e(host.tag, "home own wallpaper wash not kept: $it") }.getOrDefault(false)
        listeners.forEach { it() }
        return ok
    }

    /** Keeps [spec] in place of the picture, or with a wash over it. Off the main thread. */
    fun saveColor(context: Context, spec: ColorWallpaper.Spec): Boolean {
        val target = colorFile(context)
        target.parentFile?.mkdirs()
        val ok = runCatching { target.writeText(ColorWallpaper.write(spec)); writePlaced(context, spec.light, if (spec.wash != null) place(context) else PhotoPlace(), if (spec.wash != null) source(context) else null); true }
            .onFailure { Log.e(host.tag, "home own wallpaper color not kept: $it") }.getOrDefault(false)
        if (ok) listeners.forEach { it() }
        return ok
    }

    /**
     * [spec] drawn [w] by [h] in Display P3: the bytes go into the bitmap's
     * memory as they are, so nothing converts them to sRGB on the way.
     * [unit] is its pixels to a dp of the screen it is a picture of
     * ([OwnWallpaper.unit]), which sizes a texture. It ends as
     * [ColorWallpaper.render] does where it is [stopped].
     */
    fun render(spec: ColorWallpaper.Spec, w: Int, h: Int, unit: Double = ColorWallpaper.unit(w, h), stopped: () -> Boolean = ColorWallpaper.NEVER): Bitmap = p3Bitmap(ColorWallpaper.render(spec, w, h, unit = unit, stopped = stopped), w, h)

    /** The pixels to a dp of a picture of this screen drawn [w] wide. */
    fun unit(context: Context, w: Int): Double = context.resources.displayMetrics.let { w * it.density.toDouble() / it.widthPixels.coerceAtLeast(1) }

    /**
     * [spec] drawn [w] by [h] in Display P3, 10 bits a channel where the
     * phone has such bitmaps (Android 13), else as [render] draws it.
     * [ColorWallpaper.renderDeep]'s ints are `RGBA_1010102`'s own layout.
     */
    fun renderDeep(spec: ColorWallpaper.Spec, w: Int, h: Int, unit: Double = ColorWallpaper.unit(w, h)): Bitmap {
        if (android.os.Build.VERSION.SDK_INT < android.os.Build.VERSION_CODES.TIRAMISU) return render(spec, w, h, unit)
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.RGBA_1010102, false, ColorSpace.get(ColorSpace.Named.DISPLAY_P3))
        val bytes = java.nio.ByteBuffer.allocate(w * h * 4).order(java.nio.ByteOrder.LITTLE_ENDIAN)
        bytes.asIntBuffer().put(ColorWallpaper.renderDeep(spec, w, h, unit = unit))
        bitmap.copyPixelsFromBuffer(bytes)
        return bitmap
    }

    /**
     * [photo] drawn [w] by [h] in Display P3, scaled to cover with the part
     * at [place] in the middle, as the wallpaper draws it, then on [spec]'s curve, behind its texture,
     * washed and lit ([PhotoWash.draw]).
     * Drawing it converts its colors from its own space to P3. The wash's
     * gradient is a screen [across] wide's, and [unit] is the picture's
     * pixels to a dp of that screen, which sizes the texture.
     */
    fun washed(photo: Bitmap, spec: ColorWallpaper.Spec?, w: Int, h: Int, across: Double = w.toDouble(), unit: Double = ColorWallpaper.unit(w, h), place: PhotoPlace = PhotoPlace(), stopped: () -> Boolean = ColorWallpaper.NEVER): Bitmap {
        if (spec == null || spec.wash == null && !spec.lit) return cover(photo, w, h, place)
        val (pw, ph) = WallpaperCurve.needs(spec.curve, w, h).let { (most, tall) ->
            // A bend shows more of the photo than the screen's pixels, but no more than the photo has.
            val has = minOf(photo.width.toDouble() / most, photo.height.toDouble() / tall).coerceIn(w.toDouble() / most, 1.0)
            (most * has).roundToInt() to (tall * has).roundToInt()
        }
        val bytes = java.nio.ByteBuffer.allocate(pw * ph * 4)
        cover(photo, pw, ph, place).also { it.copyPixelsToBuffer(bytes) }.recycle()
        return p3Bitmap(PhotoWash.draw(bytes.array(), pw, ph, spec, w, h, unit = unit, across = across, stopped = stopped), w, h)
    }

    /** [photo] [w] by [h] in Display P3, scaled to cover, with the part at [place] in the middle. */
    fun cover(photo: Bitmap, w: Int, h: Int, place: PhotoPlace = PhotoPlace()): Bitmap {
        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888, false, ColorSpace.get(ColorSpace.Named.DISPLAY_P3))
        if (place != PhotoPlace()) {
            // Between the photo's pixels, or a slow drag would go in steps.
            val own = photo.width.toDouble() to photo.height.toDouble()
            val at = place.fitted(own.first, own.second, w.toDouble(), h.toDouble())
            val scale = at.scale(own.first, own.second, w.toDouble(), h.toDouble())
            val matrix = android.graphics.Matrix().apply { setScale(scale.toFloat(), scale.toFloat()); postTranslate((-at.x * own.first * scale).toFloat(), (-at.y * own.second * scale).toFloat()); postRotate(at.turn.toFloat()); postTranslate(w / 2f, h / 2f) }
            android.graphics.Canvas(out).drawBitmap(photo, matrix, android.graphics.Paint(android.graphics.Paint.FILTER_BITMAP_FLAG))
            return out
        }
        val scale = maxOf(w.toFloat() / photo.width, h.toFloat() / photo.height)
        val sw = w / scale; val sh = h / scale
        val left = (photo.width - sw) / 2f; val top = (photo.height - sh) / 2f
        android.graphics.Canvas(out).drawBitmap(photo, android.graphics.Rect(left.toInt(), top.toInt(), (left + sw).toInt(), (top + sh).toInt()), android.graphics.Rect(0, 0, w, h), android.graphics.Paint(android.graphics.Paint.FILTER_BITMAP_FLAG))
        return out
    }

    /**
     * [photo] made ready for the wallpaper on a screen [w] by [h]: scaled,
     * cut and washed once, with the width a swipe can show
     * ([WallpaperMotion.fit]), so a frame of a swipe draws it moved and
     * nothing else. A wash's gradient lies as on the screen, and its curve
     * and texture are part of the picture and slide with it. [unit] is the
     * screen's pixels to a dp, and [place] the part of the photo in the
     * middle of it. Off the main thread.
     */
    fun ready(photo: Bitmap, spec: ColorWallpaper.Spec?, w: Int, h: Int, turning: Boolean, tilting: Boolean, unit: Double = ColorWallpaper.unit(w, h), place: PhotoPlace = PhotoPlace()): Bitmap {
        val fit = WallpaperMotion.fit(turning, tilting, w.toDouble(), h.toDouble(), photo.width.toDouble(), photo.height.toDouble(), place)
        // As large as before on a picture that is wider than the screen.
        val at = if (place == PhotoPlace()) place else place.copy(zoom = fit.scale / place.copy(zoom = 1.0).scale(photo.width.toDouble(), photo.height.toDouble(), fit.width.toDouble(), fit.height.toDouble()))
        return washed(photo, spec, fit.width, fit.height, w * WallpaperMotion.pose(1.0, 0.0, 0.0, 0.0, tilting).scale, unit, at)
    }

    /** [bitmap] in the graphics processor's own memory, or as it is where the phone cannot. */
    fun onGpu(bitmap: Bitmap): Bitmap = runCatching { bitmap.copy(Bitmap.Config.HARDWARE, false) }.getOrNull() ?: bitmap

    /** [pixels], [ColorWallpaper]'s four bytes each, as a Display P3 bitmap [w] by [h]. */
    fun p3Bitmap(pixels: ByteArray, w: Int, h: Int): Bitmap {
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888, false, ColorSpace.get(ColorSpace.Named.DISPLAY_P3))
        bitmap.copyPixelsFromBuffer(java.nio.ByteBuffer.wrap(pixels))
        return bitmap
    }

    /** Android's preview of the app's wallpaper, with its Set wallpaper. */
    fun applyIntent(context: Context): Intent = Intent(WallpaperManager.ACTION_CHANGE_LIVE_WALLPAPER)
        .putExtra(WallpaperManager.EXTRA_LIVE_WALLPAPER_COMPONENT, component(context))
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    /**
     * Tilt-lighting: whether the wallpaper follows the phone's tilt and
     * catches a highlight
     * ([com.artifact.wallpaper.core.WallpaperMotion]). This phone's own,
     * not synced: a tablet on a stand and a phone in the hand differ. On
     * unless turned off by the Color sheet's checkbox.
     */
    fun motion(context: Context): Boolean = prefs(context).getBoolean(MOTION, true)

    fun setMotion(context: Context, on: Boolean) {
        if (motion(context) == on) return
        prefs(context).edit().putBoolean(MOTION, on).apply()
        listeners.forEach { it() }
    }

    /** Parallax: whether the wallpaper moves with a swipe between the launcher's pages. This phone's own, as [motion] is, and on unless turned off. */
    fun parallax(context: Context): Boolean = prefs(context).getBoolean(PARALLAX, true)

    fun setParallax(context: Context, on: Boolean) {
        if (parallax(context) == on) return
        prefs(context).edit().putBoolean(PARALLAX, on).apply()
        listeners.forEach { it() }
    }

    /** Whether [WallpaperEditorScreen]'s Apply saves a picture of the wallpaper to the phone's photos too. Off unless turned on. */
    fun savesToPhotos(context: Context): Boolean = prefs(context).getBoolean(SAVES, false)

    fun setSavesToPhotos(context: Context, on: Boolean) = prefs(context).edit().putBoolean(SAVES, on).apply()

    /** Saves the kept wallpaper to the phone's photos as the display shows it standing still. It needs no permission from Android 10. Off the main thread. */
    fun saveToPhotos(context: Context): Boolean {
        val size = context.getSystemService(android.view.WindowManager::class.java).maximumWindowMetrics.bounds
        val (w, h) = size.width() to size.height()
        val photos = context.contentResolver
        var entry: Uri? = null
        return runCatching {
            // A photo with nothing on it is loaded whole.
            val picture = checkNotNull(load(context, w, h)).let { if (it.width == w && it.height == h) it else cover(it, w, h) }
            val about = android.content.ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, "Wallpaper ${java.text.SimpleDateFormat("yyyy-MM-dd HH.mm.ss", java.util.Locale.ROOT).format(java.util.Date())}.png")
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                put(MediaStore.Images.Media.RELATIVE_PATH, "${android.os.Environment.DIRECTORY_PICTURES}/Wallpapers")
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            val into = checkNotNull(photos.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, about)).also { entry = it }
            check(checkNotNull(photos.openOutputStream(into)).use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) })
            photos.update(into, android.content.ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }, null, null)
            true
        }.onFailure { error ->
            Log.e(host.tag, "home own wallpaper not saved to photos: $error")
            entry?.let { runCatching { photos.delete(it, null, null) } }
        }.getOrDefault(false)
    }

    private fun prefs(context: Context) = context.applicationContext.getSharedPreferences(host.prefs, Context.MODE_PRIVATE)
    private const val MOTION = "home.wallpaperMotion"
    private const val PARALLAX = "home.wallpaperParallax"
    private const val SAVES = "wallpaper.savesToPhotos"

    /** [listener] is called on any thread when the kept wallpaper or its motion changes. */
    fun listen(listener: () -> Unit) { listeners += listener }
    fun unlisten(listener: () -> Unit) { listeners -= listener }

    /**
     * The color the Color sheet shows while a person drags its picker, or
     * null: the wallpaper draws it in place of the kept one until
     * it is set or the sheet closes. Held in memory only, on the main thread.
     */
    var trying: ColorWallpaper.Spec? = null
        private set

    /** The photo the Wallpaper sheet shows, washed with [trying]'s wash or not, or null while it shows a color. */
    var tryingPhoto: Bitmap? = null
        private set

    /** What part of [tryingPhoto] shows. */
    var tryingPlace: PhotoPlace = PhotoPlace()
        private set
    private val tryListeners = CopyOnWriteArraySet<() -> Unit>()

    fun tryColor(spec: ColorWallpaper.Spec?) = tryLook(spec, null)

    /** Shows [spec] on the wallpaper, over [photo] when there is one, until the sheet closes (both null). */
    fun tryLook(spec: ColorWallpaper.Spec?, photo: Bitmap?, place: PhotoPlace = PhotoPlace()) {
        if (trying == spec && tryingPhoto === photo && tryingPlace == place) return
        trying = spec; tryingPhoto = photo; tryingPlace = place
        tryListeners.forEach { it() }
    }

    fun listenTrying(listener: () -> Unit) { tryListeners += listener }
    fun unlistenTrying(listener: () -> Unit) { tryListeners -= listener }

    /**
     * The wallpaper's name for syncing it between phones. A picture's is the
     * first sixteen hex digits of its file's SHA-256, kept beside it, or
     * the name of the picture another phone sent; null without a picture
     * or until [ensureKey] has named a picture kept before sync carried
     * them. A color's is the color itself, [COLOR_KEY] and its line in
     * `color.txt` ([colorKey]), so it travels in the file with no picture
     * in Drive.
     */
    fun key(context: Context): String? = color(context)?.let(::colorKey) ?:
        pictureKey(context)?.let { picture -> wash(context)?.let { picture + WASH + colorKey(it) } ?: picture }

    /** The picture's own name, washed or not. */
    private fun pictureKey(context: Context): String? =
        File(file(context).parentFile, "picture.key").takeIf { it.isFile && file(context).isFile }?.readText()?.trim()?.takeIf { it.isNotEmpty() }

    /** A synced wallpaper key that is a color, not a picture's name. */
    const val COLOR_KEY = "color:"

    /** Between a washed picture's name and its color in its key: `<name>|color:<line>`. */
    const val WASH = "|"

    fun colorKey(spec: ColorWallpaper.Spec): String = COLOR_KEY + ColorWallpaper.write(spec)

    /** The color a synced [key] names, or null when it names a picture. */
    fun colorOf(key: String): ColorWallpaper.Spec? = key.takeIf { it.startsWith(COLOR_KEY) }?.let { ColorWallpaper.read(it.removePrefix(COLOR_KEY)) }

    /** Names a picture with no name yet. Off the main thread; true when it named one. */
    fun ensureKey(context: Context): Boolean {
        if (!file(context).isFile || pictureKey(context) != null) return false
        val digest = java.security.MessageDigest.getInstance("SHA-256")
        file(context).inputStream().use { input -> val buffer = ByteArray(64 * 1024); while (true) { val n = input.read(buffer); if (n < 0) break; digest.update(buffer, 0, n) } }
        File(file(context).parentFile, "picture.key").writeText(digest.digest().take(8).joinToString("") { "%02x".format(it) })
        return true
    }

    /** The picture as a JPEG for Drive, at most [LONG_SIDE] on its long side; null without one. Off the main thread. */
    fun jpeg(context: Context): ByteArray? {
        // The kept picture whole: it is no more than LONG_SIDE already.
        val bitmap = file(context).takeIf { it.isFile }?.let { BitmapFactory.decodeFile(it.path) } ?: return null
        return java.io.ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.JPEG, JPEG_QUALITY, it) }.toByteArray()
    }

    const val JPEG_QUALITY = 92

    /** Keeps [bitmap] as the picture, named [key] when another phone sent it. Off the main thread. */
    fun save(context: Context, bitmap: Bitmap, key: String? = null): Boolean {
        val ok = writePicture(context, bitmap, key)
        if (ok) listeners.forEach { it() }
        return ok
    }

    /** Keeps [bitmap] as the picture with no wash, telling no one. */
    private fun writePicture(context: Context, bitmap: Bitmap, key: String?): Boolean {
        val scale = minOf(1f, LONG_SIDE.toFloat() / maxOf(bitmap.width, bitmap.height))
        val kept = if (scale < 1f) Bitmap.createScaledBitmap(bitmap, (bitmap.width * scale).toInt().coerceAtLeast(1), (bitmap.height * scale).toInt().coerceAtLeast(1), true) else bitmap
        val target = file(context)
        target.parentFile?.mkdirs()
        val written = File(target.parentFile, "picture.tmp")
        val ok = runCatching {
            written.outputStream().use { kept.compress(Bitmap.CompressFormat.PNG, 100, it) } && written.renameTo(target)
        }.onFailure { Log.e(host.tag, "home own wallpaper not kept: $it") }.getOrDefault(false)
        if (ok) {
            colorFile(context).delete()
            placedFile(context).delete()
            File(target.parentFile, "picture.key").let { if (key != null) it.writeText(key) else it.delete() }
            if (key == null) runCatching { ensureKey(context) }
        }
        return ok
    }

    /** Keeps the picture at [uri], from the photo picker. Off the main thread. */
    fun save(context: Context, uri: Uri): Boolean = read(context, uri)?.let { save(context, it) } ?: false

    /** The picture at [uri], no more than [LONG_SIDE] on its long side, or null. Off the main thread. */
    fun read(context: Context, uri: Uri): Bitmap? = read(ImageDecoder.createSource(context.contentResolver, uri))

    /** The picture [source] has, as [read] gives one. */
    internal fun read(source: ImageDecoder.Source): Bitmap? = runCatching {
        val bitmap = ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            val long = maxOf(info.size.width, info.size.height)
            if (long > LONG_SIDE) {
                val scale = LONG_SIDE.toFloat() / long
                decoder.setTargetSize((info.size.width * scale).toInt().coerceAtLeast(1), (info.size.height * scale).toInt().coerceAtLeast(1))
            }
        }
        bitmap
    }.onFailure { Log.e(host.tag, "home own wallpaper not read: $it") }.getOrNull()

    /**
     * The kept picture, decoded no smaller than [atLeastW] by [atLeastH]
     * where it is larger (a power of two down), or null without one. A
     * kept color is drawn [atLeastW] by [atLeastH], or [atLeastW] wide in
     * the screen's shape when [atLeastH] is 1. So is a washed picture,
     * cut to that shape first, so its gradient lies as it does on the screen,
     * and one whose photo was moved, so it shows that part.
     */
    fun load(context: Context, atLeastW: Int, atLeastH: Int, deep: Boolean = false): Bitmap? {
        val h = (if (atLeastH > 1) atLeastH else context.resources.displayMetrics.let { (atLeastW.toLong() * it.heightPixels / it.widthPixels.coerceAtLeast(1)).toInt() }).coerceAtLeast(1)
        val w = atLeastW.coerceAtLeast(1)
        color(context)?.let { spec ->
            return runCatching { if (deep) renderDeep(spec, w, h, unit(context, w)) else render(spec, w, h, unit(context, w)) }
                .onFailure { Log.e(host.tag, "home own wallpaper color not drawn: $it") }.getOrNull()
        }
        wash(context)?.let { spec ->
            val (pw, ph) = WallpaperCurve.needs(spec.curve, w, h)
            val place = place(context)
            val photo = place.needs(pw, ph).let { (across, down) -> decode(context, across, down) } ?: return null
            return runCatching { washed(photo, spec, w, h, unit = unit(context, w), place = place) }.onFailure { Log.e(host.tag, "home own wallpaper wash not drawn: $it") }.getOrNull()
        }
        val place = place(context)
        if (place == PhotoPlace()) return decode(context, atLeastW, atLeastH)
        return place.needs(w, h).let { (across, down) -> decode(context, across, down) }?.let { cover(it, w, h, place) }
    }

    /** The kept picture unwashed, decoded no smaller than [atLeastW] by [atLeastH] where it is larger, or null. Off the main thread. */
    fun photo(context: Context, atLeastW: Int, atLeastH: Int): Bitmap? = decode(context, atLeastW, atLeastH)

    /** The kept picture, decoded no smaller than [atLeastW] by [atLeastH] where it is larger, or null. */
    private fun decode(context: Context, atLeastW: Int, atLeastH: Int): Bitmap? {
        val target = file(context)
        if (!target.isFile) return null
        return runCatching {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(target.path, bounds)
            var sample = 1
            while (bounds.outWidth / (sample * 2) >= atLeastW && bounds.outHeight / (sample * 2) >= atLeastH) sample *= 2
            BitmapFactory.decodeFile(target.path, BitmapFactory.Options().apply { inSampleSize = sample })
        }.onFailure { Log.e(host.tag, "home own wallpaper not loaded: $it") }.getOrNull()
    }
}
