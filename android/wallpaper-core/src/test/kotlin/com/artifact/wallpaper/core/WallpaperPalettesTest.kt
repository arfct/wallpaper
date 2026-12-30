package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.ColorWallpaper.Spec
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNotEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class WallpaperPalettesTest {
    @Test
    fun offersThePalettesAGradientHolds() {
        assertEquals(mapOf(2 to 124, 3 to 175), WallpaperPalettes.all.groupingBy { it.size }.eachCount())
        assertEquals(listOf("#d96629", "#0093a5").map { ColorWallpaper.parse(it) }, WallpaperPalettes.all.first())
    }

    @Test
    fun aRandomPaletteKeepsTheTextureAndIsNeverTheSame() {
        val texture = WallpaperTexture.Texture(WallpaperTexture.Kind.Linen)
        var spec = Spec(ColorWallpaper.parse("#1e1e1e")!!, texture = texture, bias = 0.3)
        repeat(200) {
            val next = WallpaperPalettes.random(spec)
            assertNotEquals(spec, next)
            assertEquals(texture, next.texture)
            assertEquals(0.5, next.bias)
            spec = next
        }
    }

    @Test
    fun recolorsRandomPaletteHasItsLighterEndOnTop() {
        val spec = Spec(ColorWallpaper.parse("#1e1e1e")!!)
        repeat(200) { WallpaperPalettes.random(spec, recolor = true).let { assertTrue(it.first.l >= it.second!!.l) } }
    }
}
