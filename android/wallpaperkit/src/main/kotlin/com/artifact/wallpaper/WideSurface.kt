package com.artifact.wallpaper

import android.graphics.Canvas
import android.graphics.ColorSpace
import android.graphics.HardwareBufferRenderer
import android.graphics.RenderNode
import android.hardware.DataSpace
import android.hardware.HardwareBuffer
import android.media.Image
import android.media.ImageWriter
import android.os.Build
import android.view.Surface
import androidx.annotation.RequiresApi
import java.time.Duration

/**
 * Draws on [surface] in Display P3, 10 bits a channel. `lockHardwareCanvas`
 * gives a canvas that is always 8-bit sRGB, and its wide-gamut twin is hidden
 * from apps, so each frame is drawn into one of the surface's own buffers
 * ([HardwareBufferRenderer]) and queued with its color space ([ImageWriter]).
 *
 * A surface takes frames from one maker at a time: [close] this before
 * locking a canvas on it. [draw] and [close] are called on one thread;
 * frames finish on the render thread. [ready] is called there when a frame
 * [draw] turned down can be drawn, [failed] when one could not be shown.
 */
@RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
internal class WideSurface(surface: Surface, private val w: Int, private val h: Int, private val ready: () -> Unit, private val failed: (Throwable) -> Unit) : AutoCloseable {
    private class Target(val buffer: HardwareBuffer) : AutoCloseable {
        val node = RenderNode("wallpaper")
        val renderer = HardwareBufferRenderer(buffer).apply { setContentRoot(node) }
        override fun close() { renderer.close(); buffer.close() }
    }

    private val writer = ImageWriter.Builder(surface)
        .setWidthAndHeight(w, h)
        .setMaxImages(FRAMES)
        .setHardwareBufferFormat(HardwareBuffer.RGBA_1010102)
        .setDataSpace(DataSpace.DATASPACE_DISPLAY_P3)
        .setUsage(HardwareBuffer.USAGE_GPU_COLOR_OUTPUT or HardwareBuffer.USAGE_GPU_SAMPLED_IMAGE or HardwareBuffer.USAGE_COMPOSER_OVERLAY)
        .build()
    private val p3 = ColorSpace.get(ColorSpace.Named.DISPLAY_P3)

    // The surface hands the same few buffers round: each keeps its renderer.
    private val targets = HashMap<Long, Target>()

    // Guards what the render thread shares: the writer, and these.
    private val lock = Any()
    private var drawing = 0
    private var waiting = false
    private var closed = false

    /** Draws a frame with [paint]; with [FRAMES] - 1 unfinished it draws nothing, and [ready] is called when there is room. */
    fun draw(paint: (Canvas) -> Unit) {
        val image = synchronized(lock) {
            if (closed) return
            if (drawing >= FRAMES - 1) { waiting = true; return }
            writer.dequeueInputImage().also { drawing++ }
        }
        try {
            // The screen may still be reading the buffer's last frame.
            image.fence.use { if (it.isValid) it.await(FENCE_WAIT) }
            val target = target(image)
            val canvas = target.node.beginRecording(w, h)
            try { paint(canvas) } finally { target.node.endRecording() }
            target.renderer.obtainRenderRequest().setColorSpace(p3).draw(Runnable::run) { finish(image, it) }
        } catch (e: Throwable) {
            synchronized(lock) { drawing--; if (!closed) runCatching { image.close() } }
            throw e
        }
    }

    private fun target(image: Image): Target {
        val buffer = checkNotNull(image.hardwareBuffer) { "no buffer" }
        targets[buffer.id]?.let { buffer.close(); return it }
        // More than the surface has: it made new ones, and the old are gone.
        if (targets.size >= KEPT) { targets.values.forEach { it.close() }; targets.clear() }
        return Target(buffer).also {
            it.node.setPosition(0, 0, w, h)
            targets[buffer.id] = it
        }
    }

    private fun finish(image: Image, result: HardwareBufferRenderer.RenderResult) {
        var again = false
        val error = result.fence.use { fence ->
            synchronized(lock) {
                drawing--
                if (closed) return
                again = waiting
                waiting = false
                runCatching {
                    check(result.status == HardwareBufferRenderer.RenderResult.SUCCESS) { "frame not drawn: ${result.status}" }
                    image.setFence(fence)
                    writer.queueInputImage(image)
                }.onFailure { runCatching { image.close() } }.exceptionOrNull()
            }
        }
        if (error != null) failed(error) else if (again) ready()
    }

    override fun close() {
        synchronized(lock) {
            if (closed) return
            closed = true
            runCatching { writer.close() }
        }
        targets.values.forEach { it.close() }
        targets.clear()
    }

    private companion object {
        const val FRAMES = 3
        const val KEPT = 8
        val FENCE_WAIT: Duration = Duration.ofMillis(100)
    }
}
