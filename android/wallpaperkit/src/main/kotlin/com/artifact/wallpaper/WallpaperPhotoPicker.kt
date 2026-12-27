package com.artifact.wallpaper

import android.Manifest
import android.content.pm.PackageManager
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.FileProvider
import java.io.File

/**
 * Opens the [WallpaperSource]s for [activity] and hands what comes back to
 * [editor]. Made as a field of the activity, since Android takes these
 * requests only before it starts; [attach] in `onCreate` and [detach] in
 * `onDestroy`.
 */
class WallpaperPhotoPicker(private val activity: ComponentActivity, private val editor: () -> WallpaperEditor) {
    private val photos = activity.registerForActivityResult(ActivityResultContracts.PickVisualMedia()) { editor().picked(it) }
    private val files = activity.registerForActivityResult(ActivityResultContracts.OpenDocument()) { editor().picked(it) }

    /** Where the camera app saves its photo: one file in the cache, shared to it through the app's FileProvider and read back from there. */
    private val shot by lazy {
        val file = File(activity.cacheDir, "camera/wallpaper.jpg").apply { parentFile?.mkdirs() }
        FileProvider.getUriForFile(activity, checkNotNull(OwnWallpaper.host.files) { "no FileProvider" }, file)
    }
    private val camera = activity.registerForActivityResult(ActivityResultContracts.TakePicture()) { taken -> if (taken) editor().picked(shot) }

    // An app that declares Camera may open the camera app only once Camera is granted; one that doesn't declare it may at once.
    private val permission = activity.registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted -> if (granted) takePhoto() }
    private fun mayAsk(): Boolean = activity.packageManager.getPackageInfo(activity.packageName, PackageManager.GET_PERMISSIONS).requestedPermissions.orEmpty().contains(Manifest.permission.CAMERA)
    private fun takePhoto() { runCatching { camera.launch(shot) }.onFailure { Log.e(OwnWallpaper.host.tag, "wallpaper camera not opened: $it") } }

    private val pick: (WallpaperSource) -> Unit = { source ->
        runCatching {
            when (source) {
                WallpaperSource.Photos -> photos.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                WallpaperSource.Files -> files.launch(arrayOf("image/*"))
                WallpaperSource.Camera ->
                    if (activity.checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED || !mayAsk()) takePhoto()
                    else permission.launch(Manifest.permission.CAMERA)
            }
        }.onFailure { Log.e(OwnWallpaper.host.tag, "wallpaper source ${source.name} not opened: $it") }
    }

    fun attach() { editor().picker = pick }

    /** Lets go of the editor, unless a newer activity has it by now. */
    fun detach() { if (editor().picker === pick) editor().picker = null }
}
