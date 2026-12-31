package com.artifact.wallpaper.app

import android.app.Application
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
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
import com.artifact.about.AboutLinks
import com.artifact.about.AboutSheet
import com.artifact.wallpaper.OwnWallpaper
import com.artifact.wallpaper.OwnWallpaperService
import com.artifact.wallpaper.WallpaperEditor
import com.artifact.wallpaper.WallpaperEditorScreen
import com.artifact.wallpaper.WallpaperPhotoPicker
import com.artifact.wallpaper.core.WallpaperLink

/** The standalone app: the wallpaper, and the editor that changes it. */
class WallpaperApp : Application() {
    val editor by lazy { WallpaperEditor(this) }

    override fun onCreate() {
        super.onCreate()
        val about = AboutLinks("https://wallpaper.fyi", "support@artifact.com", "https://artifact.com/privacy?Artifact+Wallpaper")
        OwnWallpaper.install(OwnWallpaper.Host(LiveWallpaper::class.java, files = "$packageName.files", debug = BuildConfig.DEBUG, links = true, about = { AboutSheet(about, it) }))
    }
}

class LiveWallpaper : OwnWallpaperService()

class MainActivity : ComponentActivity() {
    private val editor get() = (application as WallpaperApp).editor
    private val picker = WallpaperPhotoPicker(this) { editor }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Light symbols: the editor is black, and white ones show on most wallpapers.
        enableEdgeToEdge(SystemBarStyle.dark(Color.TRANSPARENT), SystemBarStyle.dark(Color.TRANSPARENT))
        super.onCreate(savedInstanceState)
        picker.attach()
        if (savedInstanceState == null && !follow(intent) && editor.start == null) editor.open()
        setContent {
            MaterialTheme(if (isSystemInDarkTheme()) darkColorScheme() else lightColorScheme()) {
                if (editor.start == null) Box(Modifier.fillMaxSize(), Alignment.Center) { Button({ editor.open() }) { Text("Edit wallpaper") } }
                WallpaperEditorScreen(editor)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (!follow(intent) && editor.start == null) editor.open()
    }

    /** Opens the wallpaper in a wallpaper.fyi link, if that is what started this. */
    private fun follow(intent: Intent): Boolean {
        val link = intent.takeIf { it.action == Intent.ACTION_VIEW }?.dataString?.let(WallpaperLink::read) ?: return false
        editor.open(link)
        return true
    }

    override fun onDestroy() {
        picker.detach()
        super.onDestroy()
    }
}
