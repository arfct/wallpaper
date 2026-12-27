package com.artifact.wallpaper.app

import android.app.Application
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import com.artifact.wallpaper.OwnWallpaper
import com.artifact.wallpaper.OwnWallpaperService
import com.artifact.wallpaper.WallpaperEditor
import com.artifact.wallpaper.WallpaperPhotoPicker
import com.artifact.wallpaper.WallpaperSheet

/** The standalone app: the wallpaper, and the sheet that edits it over the wallpaper itself. */
class WallpaperApp : Application() {
    val editor by lazy { WallpaperEditor(this) }

    override fun onCreate() {
        super.onCreate()
        OwnWallpaper.install(OwnWallpaper.Host(LiveWallpaper::class.java, files = "$packageName.files", debug = BuildConfig.DEBUG))
    }
}

class LiveWallpaper : OwnWallpaperService()

class MainActivity : ComponentActivity() {
    private val editor get() = (application as WallpaperApp).editor
    private val picker = WallpaperPhotoPicker(this) { editor }

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        picker.attach()
        if (savedInstanceState == null && editor.start == null) editor.open()
        setContent {
            MaterialTheme(if (isSystemInDarkTheme()) darkColorScheme() else lightColorScheme()) {
                if (editor.start == null) Box(Modifier.fillMaxSize(), Alignment.Center) { Button({ editor.open() }) { Text("Edit wallpaper") } }
                WallpaperSheet(editor)
            }
        }
    }

    override fun onDestroy() {
        picker.detach()
        super.onDestroy()
    }
}
