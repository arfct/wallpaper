package com.artifact.wallpaper

import android.animation.ValueAnimator
import android.app.WallpaperColors
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorSpace
import android.graphics.LightingColorFilter
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.RuntimeShader
import android.graphics.Shader
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.service.wallpaper.WallpaperService
import android.util.Half
import android.util.Log
import android.view.Choreographer
import android.view.SurfaceHolder
import androidx.annotation.RequiresApi
import com.artifact.wallpaper.core.ColorWallpaper
import com.artifact.wallpaper.core.WallpaperCurve
import com.artifact.wallpaper.core.WallpaperMotion
import com.artifact.wallpaper.core.WallpaperTexture
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.roundToInt

/**
 * The live wallpaper: the picture [OwnWallpaper] keeps, or its color,
 * scaled to cover the screen and centered, as Android draws a picture
 * wallpaper behind a home that does not scroll it,
 * and with Parallax on scaled up where it has no width to spare.
 *
 * It moves ([WallpaperMotion]): it slides up and brightens as the screen
 * wakes, dims as Android zooms it (the shade, an app opening), and with
 * Tilt-lighting on follows the phone's tilt by its gravity sensor, read
 * only while the wallpaper shows, and shows a specular highlight when the
 * phone is tipped toward the light. With Parallax on it moves with the
 * launcher's pages, by the wallpaper offsets it sets. A color's gradient moves by its center
 * and brightness, drawn each frame on the graphics processor from its ramp
 * ([ColorWallpaper.ramp]) with the same triangular noise as
 * [ColorWallpaper.renderDeep]. A texture ([WallpaperTexture]) stays where
 * it is on the screen while the gradient moves under it, so its light
 * moves, and the highlight catches its slopes. A curve and a Highlight are
 * drawn each frame too ([SurfaceShader]). A picture is scaled, cut, bent,
 * textured and washed once, when it is loaded (`OwnWallpaper.ready`), so a
 * swipe or a tilt slides one bitmap; only a wake and Android's zoom scale it.
 * Nothing moves on an e-ink screen or with Android's animations off.
 *
 * From Android 13 the surface is 10 bits a channel and a color is drawn
 * 10 bits deep: on 8 bits a gradient's steps are four times as coarse, and
 * its noise alone has to hide them. Before 13, a color is its picture
 * (`OwnWallpaper.renderDeep`) and moves as one.
 *
 * On a screen with a wide gamut it is drawn in Display P3 from Android 14
 * ([WideSurface]). Elsewhere it goes through the surface's canvas, which
 * Android keeps to sRGB.
 *
 * While the Wallpaper sheet is open its color, or its photo and wash,
 * is drawn in place of the kept one ([OwnWallpaper.trying]), so a drag in
 * its picker shows on the wallpaper itself; closing the sheet without
 * setting it brings the kept one back. A photo being tried is washed at
 * half the screen's size ([TRY_SCALE]), the latest asked for only.
 *
 * Android shows it wherever it shows the wallpaper, Home or not, and asks
 * it for its colors ([onComputeColors]) for the system's theme and the bars'
 * symbols, measured on it standing still.
 *
 * An app subclasses it, declares the subclass in its manifest and names it
 * in [OwnWallpaper.Host].
 */
abstract class OwnWallpaperService : WallpaperService() {
    override fun onCreateEngine(): Engine = PictureEngine()

    private inner class PictureEngine : Engine(), SensorEventListener {
        private val context: Context get() = this@OwnWallpaperService
        private val density: Double get() = resources.displayMetrics.density.toDouble()
        private val main = Handler(Looper.getMainLooper())
        private val worker = Executors.newSingleThreadExecutor { Thread(it, "wallpaper-draw") }
        private val paint = Paint(Paint.FILTER_BITMAP_FLAG)
        private val gradientPaint = Paint()
        private val glintPaint = Paint().apply { blendMode = android.graphics.BlendMode.SCREEN }
        private var picture: Bitmap? = null
        /** The color's gradient as a shader, from Android 13; null for a picture. */
        private var gradient: Gradient? = null
        private var colors: WallpaperColors? = null
        private var surfaceW = 0
        private var surfaceH = 0
        private var visible = false
        /** The surface drawn in Display P3; null where its canvas draws it. */
        private var wide: WideSurface? = null
        /** Set when [wide] could not draw, for as long as the engine lasts. */
        private var narrow = false
        private val changed: () -> Unit = { main.post { load() } }
        // The Color sheet's color as it is dragged: drawn from its ramp at once, and the kept wallpaper loaded back when it ends.
        private val tried: () -> Unit = { main.post { tryColor() } }

        // The wake: progress from 0 at [wakeStart]; asleep holds it at 0 until the screen shows the wallpaper.
        private var asleep = false
        private var wakeStart = -1L
        private var zoom = 0f
        // Parallax: the pages from Home the launcher's offsets say.
        private var paging = false
        private var page = 0.0
        // Tilt: the gravity's direction as it is now, the hold it is measured from, and as drawn, eased toward it.
        private var tilting = false
        private var listening = false
        private var gravityX = 0.0; private var gravityY = 0.0
        private var restX = Double.NaN; private var restY = Double.NaN
        private var tiltX = 0.0; private var tiltY = 0.0
        private var frameAt = 0L
        private var framePosted = false

        private val screen = object : BroadcastReceiver() {
            override fun onReceive(c: Context, intent: Intent) {
                when (intent.action) {
                    Intent.ACTION_SCREEN_OFF -> { asleep = true; wakeStart = -1L; draw() }
                    Intent.ACTION_SCREEN_ON, Intent.ACTION_USER_PRESENT -> if (visible) wake()
                }
            }
        }

        override fun onCreate(surfaceHolder: SurfaceHolder) {
            super.onCreate(surfaceHolder)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) surfaceHolder.setFormat(PixelFormat.RGBA_1010102)
            OwnWallpaper.listen(changed)
            if (!isPreview) OwnWallpaper.listenTrying(tried)
            if (!isPreview) {
                val filter = IntentFilter().apply { addAction(Intent.ACTION_SCREEN_ON); addAction(Intent.ACTION_SCREEN_OFF); addAction(Intent.ACTION_USER_PRESENT) }
                runCatching { context.registerReceiver(screen, filter, Context.RECEIVER_EXPORTED) }
            }
        }

        override fun onDestroy() {
            OwnWallpaper.unlisten(changed)
            OwnWallpaper.unlistenTrying(tried)
            if (!isPreview) runCatching { context.unregisterReceiver(screen) }
            listen(false)
            worker.shutdown()
            closeWide()
            super.onDestroy()
        }

        override fun onSurfaceDestroyed(holder: SurfaceHolder) {
            closeWide()
            super.onSurfaceDestroyed(holder)
        }

        override fun onSurfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
            super.onSurfaceChanged(holder, format, width, height)
            val resized = width != surfaceW || height != surfaceH
            surfaceW = width; surfaceH = height
            // The surface may be another one, or on another screen.
            closeWide()
            // All of it is made for the screen's size: a picture to slide unscaled, and a color's or a wash's noise to stay sharp.
            if (picture == null || resized) load() else draw()
        }

        override fun onSurfaceRedrawNeeded(holder: SurfaceHolder) = draw()

        override fun onVisibilityChanged(visible: Boolean) {
            this.visible = visible
            tilting = moving() && OwnWallpaper.motion(context)
            paging = moving() && !isPreview && OwnWallpaper.parallax(context)
            listen(visible && tilting)
            if (!visible) return
            // The preview shows the wake each time it comes up; the wallpaper itself, after the screen was off.
            if (asleep || isPreview) wake() else draw()
        }

        override fun onZoomChanged(zoom: Float) {
            this.zoom = if (moving()) zoom else 0f
            draw()
        }

        override fun onOffsetsChanged(xOffset: Float, yOffset: Float, xOffsetStep: Float, yOffsetStep: Float, xPixelOffset: Int, yPixelOffset: Int) {
            val next = WallpaperMotion.page(xOffset.toDouble(), xOffsetStep.toDouble())
            if (next == page) return
            page = next
            // At once, not on the next frame: this is Home's main thread, and a drawing inside Home's own frame makes that frame late.
            if (paging && visible) draw()
        }

        override fun onComputeColors(): WallpaperColors? = colors

        /** Whether anything moves: not on e-ink, and not with Android's animations off. */
        private fun moving(): Boolean = !OwnWallpaper.host.still(context) && ValueAnimator.areAnimatorsEnabled()

        private fun wake() {
            asleep = false
            if (!moving()) { wakeStart = -1L; draw(); return }
            wakeStart = SystemClock.uptimeMillis()
            frame()
        }

        private fun wakeProgress(now: Long): Double = when {
            asleep -> 0.0
            wakeStart < 0 -> 1.0
            else -> ((now - wakeStart) / WallpaperMotion.WAKE_MS.toDouble()).coerceAtMost(1.0)
        }

        private fun listen(on: Boolean) {
            if (on == listening) return
            val sensors = context.getSystemService(SensorManager::class.java) ?: return
            val gravity = sensors.getDefaultSensor(Sensor.TYPE_GRAVITY) ?: sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) ?: return
            if (on) {
                restX = Double.NaN
                listening = sensors.registerListener(this, gravity, SensorManager.SENSOR_DELAY_GAME, main)
            } else {
                sensors.unregisterListener(this)
                listening = false
                tiltX = 0.0; tiltY = 0.0
            }
        }

        override fun onSensorChanged(event: SensorEvent) {
            gravityX = (event.values[0] / SensorManager.GRAVITY_EARTH).toDouble()
            gravityY = (event.values[1] / SensorManager.GRAVITY_EARTH).toDouble()
            if (restX.isNaN()) { restX = gravityX; restY = gravityY }
            // The hold the tilt is measured from follows how the phone is held, over seconds.
            restX += (gravityX - restX) * REST_FOLLOW; restY += (gravityY - restY) * REST_FOLLOW
            if (abs(targetX() - tiltX) > SETTLED || abs(targetY() - tiltY) > SETTLED) frame()
        }

        override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) = Unit

        // Right side down is +x gravity's fall to the left; top toward the person, less of gravity along the screen's up.
        private fun targetX() = if (restX.isNaN()) 0.0 else ((restX - gravityX) / TILT_FULL).coerceIn(-1.0, 1.0)
        private fun targetY() = if (restY.isNaN()) 0.0 else ((restY - gravityY) / TILT_FULL).coerceIn(-1.0, 1.0)

        private fun frame() {
            if (framePosted) return
            framePosted = true
            frameAt = frameAt.takeIf { it > 0 } ?: System.nanoTime()
            Choreographer.getInstance().postFrameCallback(onFrame)
        }

        private val onFrame = Choreographer.FrameCallback { nanos ->
            framePosted = false
            val dt = ((nanos - frameAt) / 1e9).coerceIn(0.0, 0.1)
            frameAt = nanos
            val k = 1.0 - exp(-dt / TILT_EASE)
            tiltX += (targetX() - tiltX) * k; tiltY += (targetY() - tiltY) * k
            draw()
            val waking = wakeStart >= 0 && wakeProgress(SystemClock.uptimeMillis()) < 1.0
            if (!waking && wakeStart >= 0) wakeStart = -1L
            if (visible && (waking || (listening && (abs(targetX() - tiltX) > SETTLED || abs(targetY() - tiltY) > SETTLED)))) frame() else frameAt = 0L
        }

        // Each photo tried is numbered: a wash finished after a newer one was asked for is dropped.
        private val tries = java.util.concurrent.atomic.AtomicInteger()

        private fun tryColor() {
            val spec = OwnWallpaper.trying
            val photo = OwnWallpaper.tryingPhoto
            val place = OwnWallpaper.tryingPlace
            if (photo != null) {
                val w = (surfaceW * TRY_SCALE).toInt().coerceAtLeast(1); val h = (surfaceH * TRY_SCALE).toInt().coerceAtLeast(1)
                val n = tries.incrementAndGet()
                if (worker.isShutdown) return
                worker.execute {
                    if (n != tries.get()) return@execute
                    val washed = runCatching { OwnWallpaper.onGpu(OwnWallpaper.ready(photo, spec, w, h, paging, tilting, density * TRY_SCALE, place)) }.onFailure { Log.w(OwnWallpaper.host.tag, "home own wallpaper try: $it") }.getOrNull() ?: return@execute
                    main.post { if (n == tries.get() && OwnWallpaper.tryingPhoto != null) { picture = washed; gradient = null; draw() } }
                }
                return
            }
            val n = tries.incrementAndGet()
            if (spec != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                // A gradient's ramp, a texture's tile and a curve's shader are each too long for a frame.
                if (worker.isShutdown) return
                val w = surfaceW.coerceAtLeast(1); val h = surfaceH.coerceAtLeast(1)
                worker.execute {
                    if (n != tries.get()) return@execute
                    val shader = runCatching { shaderFor(spec, w, h) }.onFailure { Log.w(OwnWallpaper.host.tag, "home own wallpaper try: $it") }.getOrNull() ?: return@execute
                    main.post { if (n == tries.get() && OwnWallpaper.trying == spec) { gradient = shader; draw() } }
                }
                return
            }
            if (loading == 0) load()
        }

        /** The loads asked for and not yet shown. Setting the sheet's look asks for one, and its closing right after waits for that one. */
        private var loading = 0

        /** Reads the picture or color at the surface's size, then draws it and tells Android its colors changed. */
        private fun load() {
            val w = surfaceW.coerceAtLeast(1); val h = surfaceH.coerceAtLeast(1)
            if (worker.isShutdown) return
            loading++
            worker.execute {
                val began = SystemClock.uptimeMillis()
                val spec = OwnWallpaper.color(context)
                val turns = moving() && !isPreview && OwnWallpaper.parallax(context)
                val tilts = moving() && OwnWallpaper.motion(context)
                val room = 1.0 + WallpaperMotion.TILT_ROOM + 2 * WallpaperMotion.TURN_LEAST
                val shader = if (spec != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) runCatching { shaderFor(spec, w, h) }.onFailure { Log.w(OwnWallpaper.host.tag, "home own wallpaper shader: $it") }.getOrNull() else null
                // A shader draws the color, and its picture is only measured, small: a textured one is seconds of work whole.
                val read = if (shader != null) OwnWallpaper.load(context, (w / MEASURED).coerceAtLeast(1), (h / MEASURED).coerceAtLeast(2))
                    else if (spec != null) OwnWallpaper.load(context, w, h, deep = true)
                    else {
                        val look = OwnWallpaper.wash(context)
                        val place = OwnWallpaper.place(context)
                        val (pw, ph) = WallpaperCurve.needs(look?.curve, (w * room).toInt(), (h * room).toInt()).let { (across, down) -> place.needs(across, down) }
                        OwnWallpaper.photo(context, pw, ph)?.let { photo ->
                            runCatching { OwnWallpaper.ready(photo, look, w, h, turns, tilts, density, place) }.onFailure { Log.w(OwnWallpaper.host.tag, "home own wallpaper not ready: $it") }.getOrDefault(photo)
                        }
                    }
                val measured = read?.let { runCatching { WallpaperColors.fromBitmap(it) }.getOrNull() }
                val shown = if (spec == null) read?.let(OwnWallpaper::onGpu) else read
                val took = SystemClock.uptimeMillis() - began
                main.post {
                    loading--
                    picture = shown
                    // A color being tried stays, and its own shader follows from the worker.
                    val trying = !isPreview && OwnWallpaper.trying != null && OwnWallpaper.tryingPhoto == null
                    if (!trying || gradient == null) gradient = shader
                    colors = measured
                    tilting = moving() && OwnWallpaper.motion(context)
                    paging = moving() && !isPreview && OwnWallpaper.parallax(context)
                    listen(visible && tilting)
                    draw()
                    notifyColorsChanged()
                    if (!isPreview && (OwnWallpaper.tryingPhoto != null || trying && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU)) tryColor()
                    if (OwnWallpaper.host.debug) Log.i(OwnWallpaper.host.tag, "home own wallpaper drawn ${read?.let { "${it.width}x${it.height}" } ?: "none"} on ${w}x$h in ${took}ms preview=$isPreview shader=${shader != null} motion=$tilting parallax=$paging")
                }
            }
        }

        /**
         * Tilt-lighting's specular highlight ([WallpaperMotion.glint]): a
         * wide soft halo and a small bright core, screened over the
         * wallpaper, where the tilt puts it. Nothing is drawn below 1%.
         */
        private fun glint(canvas: Canvas, pose: WallpaperMotion.Pose, w: Float, h: Float) {
            val g = pose.glint.toFloat()
            if (g < 0.01f) return
            val x = (pose.glintX * w).toFloat(); val y = (pose.glintY * h).toFloat()
            for ((radius, peak) in listOf(1.4f * w to 0.10f, 0.6f * w to 0.07f)) {
                val a = (peak * g * 255).toInt().coerceIn(0, 255)
                glintPaint.shader = RadialGradient(x, y, radius, intArrayOf(Color.argb(a, 255, 255, 255), Color.argb(a / 3, 255, 255, 255), Color.TRANSPARENT), floatArrayOf(0f, 0.35f, 1f), Shader.TileMode.CLAMP)
                canvas.drawCircle(x, y, radius, glintPaint)
            }
        }

        private fun closeWide() {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) wide?.close()
            wide = null
        }

        /** Draws in Display P3; false where the screen or Android cannot, and the canvas has to. */
        private fun drawWide(holder: SurfaceHolder): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE || narrow) return false
            if (surfaceW <= 0 || surfaceH <= 0 || displayContext?.resources?.configuration?.isScreenWideColorGamut != true) return false
            return runCatching {
                val surface = wide ?: WideSurface(holder.surface, surfaceW, surfaceH, ready = { main.post { draw() } }, failed = { main.post { giveUpWide(it) } }).also {
                    wide = it
                    if (OwnWallpaper.host.debug) Log.i(OwnWallpaper.host.tag, "home own wallpaper in Display P3 at ${surfaceW}x$surfaceH")
                }
                surface.draw(::paint)
            }.onFailure { narrowed(it) }.isSuccess
        }

        private fun narrowed(error: Throwable) {
            Log.w(OwnWallpaper.host.tag, "home own wallpaper not in Display P3: $error")
            narrow = true
            closeWide()
        }

        /** A frame failed after [draw] returned. One from a surface since closed says nothing of this one. */
        private fun giveUpWide(error: Throwable) {
            if (wide == null) return
            narrowed(error)
            draw()
        }

        private fun draw() {
            val holder = surfaceHolder ?: return
            if (!holder.surface.isValid || drawWide(holder)) return
            val canvas: Canvas = runCatching { holder.lockHardwareCanvas() }.getOrNull() ?: return
            try {
                paint(canvas)
            } finally {
                runCatching { holder.unlockCanvasAndPost(canvas) }
            }
        }

        private fun paint(canvas: Canvas) {
            canvas.drawColor(Color.BLACK)
            val w = canvas.width.toFloat(); val h = canvas.height.toFloat()
            val turn = if (paging) WallpaperMotion.turn(page) else null
            val pose = WallpaperMotion.pose(wakeProgress(SystemClock.uptimeMillis()), zoom.toDouble(), tiltX, tiltY, tilting, turn ?: 0.0)
            val shader = gradient?.shader
            val texture = gradient?.texture
            val lit = gradient?.lit == true
            if (shader != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                shader.setFloatUniform("size", w, h)
                shader.setFloatUniform("center", (pose.center * w).toFloat())
                shader.setFloatUniform("shift", pose.shift.toFloat())
                shader.setFloatUniform("bright", pose.bright.toFloat())
                if (texture != null) {
                    val (x, y) = WallpaperTexture.start(texture.first, texture.second, canvas.width, canvas.height)
                    shader.setFloatUniform("start", x.toFloat(), y.toFloat())
                }
                if (lit) {
                    shader.setFloatUniform("glint", (pose.glintX * w).toFloat(), (pose.glintY * h).toFloat(), pose.glint.toFloat())
                }
                gradientPaint.shader = shader
                canvas.drawRect(0f, 0f, w, h, gradientPaint)
                glint(canvas, pose, w, h)
                return
            }
            val bitmap = picture ?: return
            val b = (pose.bright.coerceAtMost(1.0) * 255).toInt()
            paint.colorFilter = if (b >= 255) null else LightingColorFilter(Color.rgb(b, b, b), 0)
            val place = WallpaperMotion.place(pose, turn, w.toDouble(), h.toDouble(), bitmap.width.toDouble(), bitmap.height.toDouble())
            val x = place.x.toFloat(); val y = place.y.toFloat()
            canvas.drawBitmap(bitmap, null, RectF(x, y, x + (bitmap.width * place.scale).toFloat(), y + (bitmap.height * place.scale).toFloat()), paint)
            glint(canvas, pose, w, h)
        }
    }

    /** A color's shader, whether it lights a surface, and its texture if it has one: the kind and its tile, which say where the tile starts. */
    private class Gradient(val shader: RuntimeShader, val lit: Boolean, val texture: Pair<WallpaperTexture.Kind, WallpaperTexture.Tile>?)

    /** [colors], Display P3's channels from 0 to 1 in rows of [n], as a half-float picture to look up. Its halves are written as their bits, which HalfFloat lint reads as widening. */
    @android.annotation.SuppressLint("HalfFloat")
    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    private fun lookup(colors: FloatArray, n: Int): BitmapShader {
        val lut = Bitmap.createBitmap(n, colors.size / 3 / n, Bitmap.Config.RGBA_F16, false, ColorSpace.get(ColorSpace.Named.DISPLAY_P3))
        val halves = java.nio.ByteBuffer.allocate(colors.size / 3 * 8).order(java.nio.ByteOrder.nativeOrder())
        for (i in 0 until colors.size / 3) {
            for (k in 0..2) halves.putShort(Half.toHalf(colors[i * 3 + k]))
            halves.putShort(Half.toHalf(1f))
        }
        halves.rewind()
        lut.copyPixelsFromBuffer(halves)
        return BitmapShader(lut, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply { filterMode = BitmapShader.FILTER_MODE_LINEAR }
    }

    /** The tile of [spec]'s texture for a screen [w] by [h], at its own pixels: its three values from -1 to 1 as red, green and blue from 1 to 255. */
    @Synchronized
    private fun tileFor(spec: ColorWallpaper.Spec, texture: WallpaperTexture.Texture, w: Int, h: Int): Pair<WallpaperTexture.Tile, Bitmap> {
        val tile = WallpaperTexture.tile(texture, resources.displayMetrics.density.toDouble(), w, h, spec.curve)
        lastTile?.let { if (it.first === tile) return it }
        val bytes = ByteArray(tile.w * tile.h * 4) { i -> if (i % 4 == 3) -1 else (128 + 127 * tile.values[i / 4 * 3 + i % 4]).roundToInt().toByte() }
        val bitmap = Bitmap.createBitmap(tile.w, tile.h, Bitmap.Config.ARGB_8888)
        bitmap.copyPixelsFromBuffer(java.nio.ByteBuffer.wrap(bytes))
        return (tile to bitmap).also { lastTile = it }
    }

    /** The last tile's picture: a drag of the colors asks for the same one each time. */
    private var lastTile: Pair<WallpaperTexture.Tile, Bitmap>? = null

    /** For a screen [w] by [h], [spec]'s gradient as [GRADIENT], its ramp looked up by the rake, with a texture as [TEXTURED], or with a curve, a Highlight or a light that was put somewhere as [SurfaceShader] has it. */
    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    private fun shaderFor(spec: ColorWallpaper.Spec, w: Int, h: Int): Gradient {
        val texture = spec.texture
        val tile = texture?.let { tileFor(spec, it, w, h) }
        val bend = WallpaperCurve.bend(spec.curve)
        // A flat sheet with no texture has nothing to light.
        val lit = texture != null || bend != null
        val put = spec.light != null
        val bent = bend != null || lit && ((spec.reflect ?: 0.0) > 0.0 || put)
        val source = when {
            bent -> SurfaceShader.before(bend?.axis, texture != null, put) + GRADIENT_START + SurfaceShader.inside(bend?.axis, texture != null, put) + GRADIENT_END
            texture != null -> TEXTURED
            else -> GRADIENT
        }
        val shader = RuntimeShader(source).apply {
            setInputShader("ramp", lookup(ColorWallpaper.ramp(spec), ColorWallpaper.STEPS + 1))
            setFloatUniform("steps", ColorWallpaper.STEPS.toFloat())
            setFloatUniform("noise", (ColorWallpaper.DEEP_NOISE / 1023.0).toFloat())
            setFloatUniform("size", 1f, 1f)
            setFloatUniform("center", 0.5f)
            setFloatUniform("shift", 0f)
            setFloatUniform("bright", 1f)
            if (!lit) return@apply
            val light = WallpaperTexture.Light(spec)
            setInputShader("light", lookup(light.table(), WallpaperTexture.STEPS + 1))
            setFloatUniform("lightSteps", WallpaperTexture.STEPS.toFloat())
            setFloatUniform("place", light.place.toFloat())
            setFloatUniform("swing", WallpaperTexture.SWING.toFloat())
            setFloatUniform("glint", 0f, 0f, 0f)
            if (tile != null) {
                // The tile holds slopes, not colors: a buffer, so nothing converts them. On a bent sheet it is read between its pixels.
                setInputBuffer("tile", BitmapShader(tile.second, Shader.TileMode.REPEAT, Shader.TileMode.REPEAT).apply { if (bend != null) filterMode = BitmapShader.FILTER_MODE_LINEAR })
                setFloatUniform("start", 0f, 0f)
                setFloatUniform("depth", texture.depth.toFloat())
            }
            if (!bent) {
                setFloatUniform("rake", WallpaperTexture.RAKE.toFloat())
                setFloatUniform("side", WallpaperTexture.SIDE.toFloat())
                return@apply
            }
            setFloatUniform("reflected", (spec.reflect ?: 0.0).toFloat())
            spec.light?.let { setFloatUniform("lamp", it.x.toFloat(), it.y.toFloat()) }
            if (bend == null) return@apply
            setFloatUniform("way", bend.way.toFloat())
            setFloatUniform("radius", bend.radius.toFloat())
            setFloatUniform("eye", bend.eye.toFloat())
            setFloatUniform("bow", bend.bow.toFloat())
            setFloatUniform("level", bend.level.toFloat())
        }
        return Gradient(shader, lit, if (texture == null || tile == null) null else texture.kind to tile.first)
    }

    private companion object {
        /** How fast the hold follows the phone, each reading (about 50 a second): a few seconds. */
        const val REST_FOLLOW = 0.006
        /** The tilt, in gravity's share, that moves the wallpaper all the way: about 20 degrees. */
        const val TILT_FULL = 0.35
        /** The drawn tilt's ease toward the sensor's, in seconds. */
        const val TILT_EASE = 0.12
        const val SETTLED = 0.002

        /** The share of the screen's size a photo being tried is washed at, so a drag keeps up. */
        const val TRY_SCALE = 0.5f

        /** How many times smaller than the screen the picture of a color is that Android's theme colors are measured on. */
        const val MEASURED = 4

        /**
         * [ColorWallpaper.renderDeep]'s gradient: the rake (`ColorWallpaper.rake`)
         * with its circle's middle at `center` and moved by `shift`, the ramp's
         * color times `bright`, and triangular noise `noise` wide each half,
         * a fresh draw for each channel, fixed to the screen.
         */
        const val GRADIENT_START = """
            uniform shader ramp;
            uniform float2 size;
            uniform float center;
            uniform float shift;
            uniform float bright;
            uniform float steps;
            uniform float noise;

            float hash(float2 p) {
                float3 q = fract(float3(p.xyx) * 0.1031);
                q += dot(q, q.yzx + 33.33);
                return fract((q.x + q.y) * q.z);
            }

            half4 main(float2 xy) {
                float w = size.x;
                float h = size.y;
                float r = 2.0 * w;
                float dx = xy.x - center;
                float sag = r - sqrt(max(r * r - dx * dx, 0.0));
                float t = clamp(1.0 - ((h - xy.y) - sag) / h + shift, 0.0, 1.0);
                float3 c = float3(ramp.eval(float2(t * steps + 0.5, 0.5)).rgb);
        """

        const val GRADIENT_END = """
                c *= bright;
                float3 n = float3(
                    hash(xy) + hash(xy + float2(37.1, 11.7)),
                    hash(xy + float2(71.3, 53.9)) + hash(xy + float2(13.7, 97.1)),
                    hash(xy + float2(29.3, 61.1)) + hash(xy + float2(83.9, 7.3))) - 1.0;
                return half4(half3(c + n * noise), 1.0);
            }
        """

        const val GRADIENT = GRADIENT_START + GRADIENT_END

        /**
         * [GRADIENT] with a texture, lit as `WallpaperTexture.face` has it:
         * `light` holds the lit colors over the shaded ones. As the
         * gradient's center moves, the light swings that way. The slopes
         * that face Tilt-lighting's highlight, `glint` (its place and
         * strength), are lit by it too, within a screen's width of it.
         */
        const val TEXTURED = """
            uniform shader tile;
            uniform float2 start;
            uniform shader light;
            uniform float lightSteps;
            uniform float place;
            uniform float rake;
            uniform float side;
            uniform float swing;
            uniform float depth;
            uniform float3 glint;
        """ + GRADIENT_START + """
                float3 m = (float3(tile.eval(xy + start).rgb) * 255.0 - 128.0) / 127.0;
                float q = clamp((t - place) / rake, -1.0, 1.0);
                float ux = -dx / r;
                float face = m.x * (ux * q + side + swing * (center / w - 0.5)) - m.y * sqrt(1.0 - ux * ux) * q + m.z;
                float2 to = glint.xy - xy;
                float far = length(to) / w;
                face += glint.z * max(1.0 - far, 0.0) * dot(m.xy, to / max(length(to), 1.0));
                face = clamp(face * depth, -1.0, 1.0);
                float3 turned = float3(light.eval(float2(t * lightSteps + 0.5, face < 0.0 ? 1.5 : 0.5)).rgb);
                c = mix(c, turned, abs(face));
        """ + GRADIENT_END
    }
}
