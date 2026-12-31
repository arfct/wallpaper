package com.artifact.wallpaper

import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.util.Log
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.nio.ByteBuffer

/** An image a link names by its address: all the editor ever asks the network for. */
internal object WebImage {
    private const val LARGEST = 25 * 1024 * 1024
    private const val TIMEOUT = 20_000

    /** The picture at [address], or null. It follows no redirect away from https. Off the main thread. */
    fun read(address: String): Bitmap? = runCatching { download(address) }
        .onFailure { Log.e(OwnWallpaper.host.tag, "link's image not loaded: $it") }.getOrNull()
        ?.let { OwnWallpaper.read(ImageDecoder.createSource(ByteBuffer.wrap(it))) }

    private fun download(address: String): ByteArray {
        val connection = URL(address).openConnection() as HttpURLConnection
        connection.connectTimeout = TIMEOUT
        connection.readTimeout = TIMEOUT
        connection.setRequestProperty("Accept", "image/*")
        try {
            if (connection.responseCode != HttpURLConnection.HTTP_OK) throw IOException("${connection.responseCode}")
            val out = ByteArrayOutputStream()
            connection.inputStream.use { input ->
                val buffer = ByteArray(64 * 1024)
                while (true) {
                    val n = input.read(buffer)
                    if (n < 0) break
                    out.write(buffer, 0, n)
                    if (out.size() > LARGEST) throw IOException("too large")
                }
            }
            return out.toByteArray()
        } finally {
            connection.disconnect()
        }
    }
}
