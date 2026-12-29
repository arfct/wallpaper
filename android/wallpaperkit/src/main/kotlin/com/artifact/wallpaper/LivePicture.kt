package com.artifact.wallpaper

import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.State
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import com.artifact.wallpaper.core.ColorWallpaper
import com.artifact.wallpaper.core.LiveDrawing
import com.artifact.wallpaper.core.PhotoPlace
import java.util.concurrent.CancellationException
import java.util.concurrent.Executors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.conflate
import kotlinx.coroutines.withContext

/** What a preview shows, [w] by [h] pixels at [unit] pixels a dp of the screen it is a picture of: [spec], over the part of [photo] at [place] where there is one. */
internal data class Look(val spec: ColorWallpaper.Spec, val photo: Bitmap?, val place: PhotoPlace, val w: Int, val h: Int, val unit: Double) {
    fun draw(stopped: () -> Boolean = ColorWallpaper.NEVER): Bitmap =
        if (photo == null) OwnWallpaper.render(spec, w, h, unit, stopped) else OwnWallpaper.washed(photo, spec, w, h, unit = unit, place = place, stopped = stopped)

    /** The same with [times] fewer pixels each way. */
    fun rough(times: Int): Look = copy(w = (w / times).coerceAtLeast(1), h = (h / times).coerceAtLeast(1), unit = unit / times)
}

/** Draws [look] into [shown] as it changes ([LiveDrawing]), all of it off the main thread. A null look leaves the picture there is. */
@Composable
internal fun LivePicture(shown: MutableState<ImageBitmap?>, look: () -> Look?) {
    val now = rememberUpdatedState(look)
    val threads = remember { listOf("wallpaper-rough", "wallpaper-sharp").map { name -> Executors.newSingleThreadExecutor { Thread(it, name) } } }
    val drawing = remember {
        val main = Handler(Looper.getMainLooper())
        // In the graphics processor's memory, so the frame that shows it doesn't wait for a copy.
        fun picture(draw: () -> Bitmap): ImageBitmap? = try {
            draw().let { drawn -> OwnWallpaper.onGpu(drawn).also { if (it !== drawn) drawn.recycle() } }.asImageBitmap()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Log.w(OwnWallpaper.host.tag, "wallpaper preview not drawn: $e")
            null
        }
        LiveDrawing<Look, ImageBitmap>(
            main = { main.post(it) }, rough = threads[0], sharp = threads[1], later = { ms, run -> main.postDelayed(run, ms) },
            sketch = { it, times -> picture { it.rough(times).draw() } },
            finish = { it, stopped -> picture { it.draw(stopped) } },
            show = { shown.value = it },
        )
    }
    LaunchedEffect(Unit) { snapshotFlow { now.value() }.collect { if (it != null) drawing.ask(it) } }
    DisposableEffect(Unit) { onDispose { drawing.close(); threads.forEach { it.shutdown() } } }
}

/** What [draw] makes of the newest [key], off the main thread. One is made at a time, and the keys between it and the newest are passed over. */
@Composable
internal fun <Key, Made> madeOf(key: () -> Key, draw: (Key) -> Made): State<Made?> {
    val now = rememberUpdatedState(key)
    return produceState<Made?>(null) { snapshotFlow { now.value() }.conflate().collect { value = withContext(Dispatchers.Default) { draw(it) } } }
}
