package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.ColorWallpaper.Oklch
import com.artifact.wallpaper.core.ColorWallpaper.Spec
import kotlin.random.Random

/**
 * Sanzo Wada's palettes, from arfct/sanzo-wada-colors, for the sheet's
 * Random Colors. The file has all 581; a gradient holds two or three
 * colors, so only the palettes of two or three are offered.
 */
object WallpaperPalettes {
    /** Each palette offered, its colors in the book's order. */
    val all: List<List<Oklch>> by lazy {
        val text = checkNotNull(WallpaperPalettes::class.java.getResourceAsStream("/com/artifact/wallpaper/core/palettes/sanzo-wada.json")) { "no palettes" }
            .bufferedReader().use { it.readText() }
        Regex("\\[([^\\]]*)]").findAll(text)
            .map { palette -> palette.groupValues[1].split(',').map { it.trim(' ', '"') } }
            .filter { it.size in 2..3 }
            .map { palette -> palette.map { checkNotNull(ColorWallpaper.parse(it)) { it } } }
            .toList()
    }

    /** [spec] in [palette]'s colors from top to bottom, with the texture and wash it has. */
    fun apply(palette: List<Oklch>, spec: Spec): Spec =
        spec.copy(first = palette.first(), gradient = true, second = palette.last(), mid = palette.getOrNull(1).takeIf { palette.size == 3 }, bias = 0.5)

    /** [palette] with the lighter of its ends on top, so Recolor keeps a photo's light and dark. */
    fun lit(palette: List<Oklch>): List<Oklch> = if (palette.first().l < palette.last().l) palette.reversed() else palette

    /** [spec] in the colors of a palette other than the one it has, for Recolor with the lighter end on top. */
    fun random(spec: Spec, random: Random = Random.Default, recolor: Boolean = false): Spec =
        all.map { apply(if (recolor) lit(it) else it, spec) }.filter { it.first != spec.first || it.second != spec.second || it.mid != spec.mid }.random(random)
}
