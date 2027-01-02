package com.artifact.wallpaper.core

import com.artifact.wallpaper.core.ColorWallpaper.Oklch
import com.artifact.wallpaper.core.ColorWallpaper.Point
import com.artifact.wallpaper.core.ColorWallpaper.Spec
import java.math.BigDecimal
import java.math.RoundingMode
import java.net.URI
import java.net.URLDecoder
import java.net.URLEncoder

/**
 * A wallpaper as a wallpaper.fyi link: its [spec], and the address of its
 * [image], if it has one, with the part of it at [place]. The [spec] has a
 * wash where there is an image. A port of `web/src/core/link.ts`;
 * the README lists the parameters, and `web/test/links.json` holds the two together.
 */
data class WallpaperLink(val spec: Spec, val image: String? = null, val place: PhotoPlace = PhotoPlace()) {
    /** The link, which the site and the apps open. */
    fun write(): String = "$SITE?${parameters()}"

    internal fun parameters(): String {
        val parts = mutableListOf<String>()
        fun add(key: String, value: String, usual: String? = null) { if (value != usual) parts += "$key=$value" }
        if (!spec.gradient) add("type", "solid")
        val second = spec.second
        val colors = if (!spec.gradient || second == null) listOf(spec.first) else listOfNotNull(spec.first, spec.mid, second)
        add("colors", colors.joinToString(",") { listOf(short(it.l, 4), short(it.c, 4), short((it.h % 360 + 360) % 360, 1)).joinToString("-") })
        if (colors.size == 3) add("middle", short(spec.bias), "0.5")
        spec.texture?.let { add("texture", it.kind.key); add("depth", short(it.depth), short(DEPTH)); add("size", short(it.size), "1") }
        spec.curve?.let { add("bend", short(it.amount)); add("axis", it.axis.key, "vertical") }
        spec.reflect?.let { add("lighting", short(it)) }
        spec.light?.let { add("light", "${short(it.x)},${short(it.y)}") }
        if (image != null) {
            val wash = spec.wash ?: PhotoWash.Wash(PhotoWash.Blend.None)
            add("image", escaped(image))
            add("blend", wash.blend.named, "recolor")
            add("strength", short(wash.amount), short(wash.blend.amount))
            add("saturation", short(wash.saturation), "1")
            add("blur", short(wash.blur), "1")
            add("position", "${short(place.x)},${short(place.y)}", "0.5,0.5")
            add("zoom", short(place.zoom), "1")
            add("rotation", short(place.turn, 1), "0")
        }
        return parts.joinToString("&")
    }

    companion object {
        const val SITE = "https://wallpaper.fyi/edit"
        private const val IMAGE_MAX = 2048

        /** What a texture and a bend are where the link doesn't say. Links leave these out, so they can't change. */
        private const val DEPTH = 0.6
        private const val BEND = 0.5

        /** The colors of an image that came without any, for when some are laid over it. */
        private val PLAIN = listOf(Oklch(0.8, 0.155, 62.0), Oklch(0.66, 0.235, 12.0), Oklch(0.4, 0.135, 300.0))

        /** The wallpaper in [url], or null: after its ?, or after the # of an older link, which goes first. The oldest have the line the apps keep there. */
        fun read(url: String): WallpaperLink? {
            val old = url.substringAfter('#', "")
            // Some apps send a link on with all of that part escaped.
            fun either(text: String) = readParameters(text) ?: readParameters(decoded(text).orEmpty())
            return either(old) ?: readOld(decoded(old).orEmpty()) ?: either(url.substringBefore('#').substringAfter('?', ""))
        }

        /** [text], if it is an image's address on the web. */
        fun imageAddress(text: String?): String? = text?.takeIf {
            it.length <= IMAGE_MAX && ADDRESS.matches(it) && runCatching { URI(it.replace(LOOSE) { c -> URLEncoder.encode(c.value, "UTF-8") }).host }.getOrNull() != null
        }

        private val ADDRESS = Regex("https://[^/?#@\\s]+([/?#]\\S*)?", RegexOption.IGNORE_CASE)
        /** What browsers take in an address and [URI] doesn't. */
        private val LOOSE = Regex("[^\\x21-\\x7e]|[\"<>\\\\^`{|}\\[\\]]")
        private val NUMBER = Regex("-?(\\d+\\.?\\d*|\\.\\d+)")
        private val HEX = Regex("[0-9a-fA-F]{6}")

        private val PhotoWash.Blend.named get() = label.lowercase().replace(' ', '-')

        /** [v] to so many places, without the zeros at its end. */
        private fun short(v: Double, places: Int = 3): String {
            val text = BigDecimal(v).setScale(places, RoundingMode.HALF_UP).stripTrailingZeros()
            return if (text.signum() == 0) "0" else text.toPlainString()
        }

        private fun escaped(text: String) = URLEncoder.encode(text, "UTF-8").replace("+", "%20").replace("*", "%2A").replace("%7E", "~").replace("%3A", ":").replace("%2F", "/")

        private fun decoded(text: String): String? = runCatching { URLDecoder.decode(text.replace("+", "%2B"), "UTF-8") }.getOrNull()

        private fun number(text: String?): Double? = text?.takeIf(NUMBER::matches)?.toDouble()

        private fun pair(text: String?): Pair<Double, Double>? = text?.split(",")?.map { number(it) ?: return null }?.takeIf { it.size == 2 }?.let { it[0] to it[1] }

        /** L-C-H, or six hex digits as the web writes sRGB. */
        private fun color(text: String): Oklch? {
            if (HEX.matches(text)) return ColorWallpaper.parse(text)
            val n = text.split("-").map { number(it) ?: return null }
            return if (n.size == 3) Oklch(n[0].coerceIn(0.0, 1.0), n[1].coerceIn(0.0, 0.5), n[2] % 360) else null
        }

        private fun readParameters(query: String): WallpaperLink? {
            val all = mutableMapOf<String, String>()
            for (part in query.split("&")) {
                val at = part.indexOf('=')
                if (at < 1 || part.take(at) in all) continue
                decoded(part.drop(at + 1))?.takeIf(String::isNotEmpty)?.let { all[part.take(at)] = it }
            }
            fun amount(key: String, usual: Double, low: Double = 0.0, high: Double = 1.0) = (number(all[key]) ?: usual).coerceIn(low, high)

            val image = imageAddress(all["image"])
            val given = all["colors"]?.split(",")?.map(::color)?.takeIf { it.size <= 3 && null !in it }?.filterNotNull()
            if (given == null && image == null) return null
            val colors = given ?: PLAIN
            val gradient = all["type"] != "solid"
            val three = gradient && colors.size == 3
            val texture = WallpaperTexture.Kind.entries.firstOrNull { it.key == all["texture"] }
            val axis = WallpaperCurve.Axis.entries.firstOrNull { it.key == all["axis"] }
            val spec = Spec(
                colors[0], gradient, colors.last().takeIf { gradient && colors.size > 1 },
                mid = colors[1.coerceAtMost(colors.size - 1)].takeIf { three },
                bias = if (three) amount("middle", 0.5, ColorWallpaper.BIAS_MIN, ColorWallpaper.BIAS_MAX) else 0.5,
                texture = texture?.let { WallpaperTexture.Texture(it, amount("depth", DEPTH), amount("size", 1.0, WallpaperTexture.SIZE_MIN, WallpaperTexture.SIZE_MAX)) },
                curve = if (axis != null || number(all["bend"]) != null) WallpaperCurve.Curve(axis ?: WallpaperCurve.Axis.Vertical, amount("bend", BEND, -1.0)) else null,
                reflect = number(all["lighting"])?.coerceIn(0.0, 1.0),
                light = point(all["light"]),
            )
            if (image == null) return WallpaperLink(spec)

            val blend = PhotoWash.Blend.entries.firstOrNull { it.named == all["blend"] } ?: if (given != null) PhotoWash.Blend.Duotone else PhotoWash.Blend.None
            val wash = PhotoWash.Wash(blend, amount("strength", blend.amount), amount("saturation", 1.0, PhotoWash.SATURATION_MIN, PhotoWash.SATURATION_MAX), amount("blur", 1.0, PhotoWash.BLUR_MIN, PhotoWash.BLUR_MAX))
            val at = point(all["position"]) ?: Point(0.5, 0.5)
            return WallpaperLink(spec.copy(wash = wash), image, PhotoPlace(at.x, at.y, amount("zoom", 1.0, PhotoPlace.ZOOM_MIN, PhotoPlace.ZOOM_MAX), PhotoPlace.around(number(all["rotation"]) ?: 0.0)))
        }

        private fun point(text: String?): Point? = pair(text)?.let { (x, y) -> Point(x.coerceIn(0.0, 1.0), y.coerceIn(0.0, 1.0)) }

        private fun readOld(text: String): WallpaperLink? {
            val parts = text.split("&")
            val spec = ColorWallpaper.read(parts[0].replace('_', ' ')) ?: return null
            return WallpaperLink(spec.copy(wash = null, light = point(parts.drop(1).firstOrNull { it.startsWith("light=") }?.removePrefix("light="))))
        }
    }
}
