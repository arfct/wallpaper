package com.artifact.wallpaper

import androidx.compose.runtime.Stable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import com.artifact.wallpaper.core.ColorWallpaper
import com.artifact.wallpaper.core.ColorWallpaper.Oklch
import com.artifact.wallpaper.core.ColorWallpaper.Point
import com.artifact.wallpaper.core.PhotoPlace
import com.artifact.wallpaper.core.PhotoWash
import com.artifact.wallpaper.core.SliderStops
import com.artifact.wallpaper.core.WallpaperCurve
import com.artifact.wallpaper.core.WallpaperLink
import com.artifact.wallpaper.core.WallpaperPalettes
import com.artifact.wallpaper.core.WallpaperTexture
import kotlin.math.roundToInt

/**
 * What [WallpaperEditorScreen] has chosen so far. It outlives the activity,
 * so turning or folding the device loses nothing. On the main thread.
 */
@Stable
internal class EditorModel(private val editor: WallpaperEditor, start: ColorWallpaper.Spec) {
    enum class Stop { Top, Middle, Bottom }

    /** What is on the colors, in the order of their buttons, as the editor calls them. */
    enum class Effect(val title: String, val icon: Int, val tag: String) {
        Photo("Image", R.drawable.wallpaper_ic_panorama, "effect-image"),
        Texture("Texture", R.drawable.wallpaper_ic_texture, "effect-texture"),
        Curve("Bend", R.drawable.wallpaper_ic_curve, "effect-bend"),
        Highlight("Lighting", R.drawable.wallpaper_ic_highlight, "effect-lighting"),
    }

    /** The colors and the surface they light; the wash is beside them. */
    var spec by mutableStateOf(start.copy(wash = null))
        private set

    /** Which color the picker moves, and the color as its field holds it. */
    var stop by mutableStateOf(Stop.Top)
        private set
    var picker by mutableStateOf(pickerFor(start.first, start.first.h))
        private set

    /** How the colors lie over the photo. One kept bare opens as the first blend at no strength, so it looks as it was. */
    private var wash by mutableStateOf(
        start.wash?.takeIf { it.blend != PhotoWash.Blend.None } ?: if (editor.photoMode) PhotoWash.Wash(BLENDS[0], 0.0, start.wash?.saturation ?: 1.0, start.wash?.blur ?: 1.0) else PhotoWash.Wash(PhotoWash.Blend.Duotone),
    )
    private val strengths = mutableMapOf<PhotoWash.Blend, Double>()

    /** The effect the row is for; null is the colors. */
    var selected by mutableStateOf<Effect?>(null)

    /** Whether the color picker is on the preview. */
    var picking by mutableStateOf(true)

    /** Whether the preview fills the window, with the controls over it. */
    var full by mutableStateOf(false)

    /** Whether [WallpaperEditor.overlay] is on the preview, where there is one. */
    var overlaid by mutableStateOf(true)

    /** The last picture drawn, which another activity starts from. */
    val picture = mutableStateOf<ImageBitmap?>(null)

    /** The colors Custom had when it was left, and the color it left in their place: Custom brings them back while that one is unchanged. */
    private var left: Pair<ColorWallpaper.Spec, Oklch>? = null

    /** What each effect was when it was turned off, or what it starts as. */
    private class OffPhoto(val taken: WallpaperEditor.Taken, val wash: PhotoWash.Wash, val strengths: Map<PhotoWash.Blend, Double>)
    private var offPhoto by mutableStateOf<OffPhoto?>(null)
    private var offTexture by mutableStateOf(WallpaperTexture.Texture(WallpaperTexture.Kind.Damask))
    private var offCurve by mutableStateOf(WallpaperCurve.Curve(WallpaperCurve.Axis.Vertical))
    private var offHighlight by mutableStateOf<Pair<Double, Point?>?>(null)

    /** The look as it is kept: the wash too, where there is a photo. One of nothing stays only beside an effect, without which the line would be a color's. */
    val look: ColorWallpaper.Spec get() = if (editor.photoMode) spec.copy(wash = wash.takeUnless { it.bare && !spec.lit }) else spec

    val place: PhotoPlace get() = editor.place

    /** The look as a link. A photo from this device can't be in one. */
    val link: WallpaperLink get() = editor.source.takeIf { editor.photoMode }?.let { WallpaperLink(spec.copy(wash = wash), it, place) } ?: WallpaperLink(spec)
    val leavesPhotoOut: Boolean get() = editor.photoMode && editor.source == null

    // The colors

    /** What the controls are for, without the amounts, so that a drag of one composes none of them again. */
    private data class Kinds(val second: Second, val texture: WallpaperTexture.Kind?, val axis: WallpaperCurve.Axis?, val highlight: Boolean)
    private val kinds by derivedStateOf { Kinds(spec.mode, spec.texture?.kind, spec.curve?.axis, spec.reflect != null) }

    var second: Second
        get() = kinds.second
        set(mode) {
            val from = spec
            if (mode == from.mode) return
            val next = from.turned(mode, left)
            if (from.mode == Second.Custom) left = from to next.first
            spec = next
            choose(if (mode == Second.Custom) Stop.Bottom else Stop.Top)
        }

    val middleColor: Oklch get() = spec.middle ?: ColorWallpaper.color(spec, spec.bias)

    /** Puts the picker on a color. The middle becomes one of its own, if it is not yet. */
    fun choose(next: Stop) {
        stop = next
        val color = when (next) { Stop.Top -> spec.first; Stop.Bottom -> spec.below; Stop.Middle -> middleColor }
        if (next == Stop.Middle) spec = spec.copy(mid = color)
        picker = pickerFor(color, picker.hue)
    }

    fun move(to: Picker) {
        picker = to
        val color = to.pick.color
        spec = when (stop) {
            Stop.Top -> spec.copy(first = color)
            Stop.Middle -> spec.copy(mid = color)
            Stop.Bottom -> spec.copy(gradient = true, second = color)
        }
    }

    /** Moves the middle color, in whole percents. */
    fun bias(percent: Int) {
        if (!spec.gradient) return
        if (stop != Stop.Middle) choose(Stop.Middle)
        spec = spec.copy(bias = SliderStops.MIDDLE.whole(percent.toDouble()) / 100.0)
    }

    fun removeMiddle() { spec = spec.copy(mid = null, bias = 0.5); choose(Stop.Bottom) }
    fun randomize() { spec = WallpaperPalettes.random(spec, recolor = editor.photoMode && wash.blend == PhotoWash.Blend.Duotone); choose(Stop.Top) }
    fun swap() { if (spec.gradient) { spec = spec.swapped; choose(stop) } }

    // The effects

    fun has(effect: Effect): Boolean = when (effect) {
        Effect.Photo -> editor.photoMode
        Effect.Texture -> kinds.texture != null
        Effect.Curve -> kinds.axis != null
        Effect.Highlight -> kinds.highlight
    }

    /** Whether Lighting can be chosen: light shows on a slope, and a flat sheet has none. */
    val lights: Boolean get() = kinds.run { texture != null || axis != null || highlight }

    /** Whether there is a photo, or one turned off that can be turned on again. */
    val holdsPhoto: Boolean get() = editor.photoMode || offPhoto != null

    /** Selects an effect, which turns it on. The first photo is added by choosing one. */
    fun select(effect: Effect?) {
        if (effect == null) picking = true else turn(effect, true)
        selected = effect
    }

    /** Turns an effect on as it last was, or off. */
    fun turn(effect: Effect, on: Boolean) {
        if (has(effect) == on) return
        when (effect) {
            Effect.Photo -> if (on) offPhoto?.let {
                editor.putPhoto(it.taken)
                wash = it.wash; strengths.clear(); strengths += it.strengths
                offPhoto = null
            } else { offPhoto = OffPhoto(editor.takePhoto(), wash, strengths.toMap()); freshWash() }
            Effect.Texture -> { spec.texture?.let { offTexture = it }; spec = spec.copy(texture = offTexture.takeIf { on }) }
            Effect.Curve -> { spec.curve?.let { offCurve = it }; spec = spec.copy(curve = offCurve.takeIf { on }) }
            Effect.Highlight -> spec = if (on) spec.copy(reflect = offHighlight?.first ?: shineFor(spec), light = offHighlight?.second)
                else { offHighlight = spec.reflect?.let { it to spec.light }; spec.copy(reflect = null, light = null) }
        }
    }

    /** A photo was chosen: it starts as Duotone, whole, with the lighter color on top. */
    fun photoPicked() { fresh(); spec = spec.lightTop; choose(stop); selected = Effect.Photo }

    /** A link's image came: it lies under the colors as the link has it. No blend isn't offered, and one of no strength looks the same. */
    fun photoLinked(to: PhotoWash.Wash) { offPhoto = null; strengths.clear(); wash = if (to.blend == PhotoWash.Blend.None) to.copy(blend = PhotoWash.Blend.Tint, amount = 0.0) else to }

    private fun fresh() { offPhoto = null; freshWash() }
    private fun freshWash() { wash = PhotoWash.Wash(PhotoWash.Blend.Duotone); strengths.clear() }

    var texture: WallpaperTexture.Kind
        get() = kinds.texture ?: offTexture.kind
        set(kind) { spec = spec.copy(texture = spec.texture?.copy(kind = kind)) }

    var depth: Int
        get() = percent((spec.texture ?: offTexture).depth)
        set(to) { spec = spec.copy(texture = spec.texture?.copy(depth = SliderStops.AMOUNT.whole(to.toDouble()) / 100.0)) }

    var size: Int
        get() = percent((spec.texture ?: offTexture).size)
        set(to) { spec = spec.copy(texture = spec.texture?.copy(size = SliderStops.SIZE.whole(to.toDouble()) / 100.0)) }

    var axis: WallpaperCurve.Axis
        get() = kinds.axis ?: offCurve.axis
        set(axis) { spec = spec.copy(curve = spec.curve?.copy(axis = axis)) }

    var bend: Int
        get() = percent((spec.curve ?: offCurve).amount)
        set(to) { spec = spec.copy(curve = spec.curve?.copy(amount = SliderStops.CURVE.whole(to.toDouble()) / 100.0)) }

    var reflect: Int
        get() = percent(spec.reflect ?: offHighlight?.first ?: 0.0)
        set(to) { spec = spec.copy(reflect = SliderStops.AMOUNT.whole(to.toDouble()) / 100.0) }

    private val washing by derivedStateOf { wash.blend }

    var blend: PhotoWash.Blend
        get() = washing
        set(blend) {
            strengths[wash.blend] = wash.amount
            wash = PhotoWash.Wash(blend, strengths[blend] ?: blend.amount, wash.saturation, wash.blur)
        }

    var strength: Int
        get() = percent(wash.amount)
        set(to) { wash = wash.copy(amount = SliderStops.AMOUNT.whole(to.toDouble()) / 100.0) }

    /** How much of its own blur the texture has over the photo. */
    var blur: Int
        get() = percent(wash.blur)
        set(to) { wash = wash.copy(blur = SliderStops.BLUR.whole(to.toDouble()) / 100.0) }

    // The colors alone, so that a Highlight's strength doesn't look for the lightest again.
    private val colors by derivedStateOf { spec.copy(texture = null, curve = null, reflect = null, light = null) }
    private val lightest by derivedStateOf { WallpaperTexture.Light(colors).place }

    /** Where the light is. Until it is moved, it is at the left, as far down as the gradient is lightest. */
    var lamp: Point
        get() = spec.light ?: Point(0.12, lightest.coerceIn(0.08, 0.92))
        set(to) { spec = spec.copy(light = Point(to.x.coerceIn(0.0, 1.0), to.y.coerceIn(0.0, 1.0))) }

    /** Moves the photo from [start] by a drag of [dx], [dy], makes it [times] as large and turns it [by] degrees, both about [px], [py] from the middle, over a preview [w] by [h]. */
    fun movePhoto(start: PhotoPlace, dx: Double, dy: Double, times: Double, by: Double, px: Double, py: Double, w: Double, h: Double) {
        val photo = editor.photo ?: return
        // A bent photo is drawn larger, to reach the edges.
        val (across, down) = WallpaperCurve.needs(spec.curve, w.toInt().coerceAtLeast(1), h.toInt().coerceAtLeast(1))
        val own = photo.width.toDouble() to photo.height.toDouble()
        val sized = if (times == 1.0 && by == 0.0) start else start.pinched(times, by, px, py, own.first, own.second, across.toDouble(), down.toDouble())
        editor.place = sized.moved(dx, dy, own.first, own.second, across.toDouble(), down.toDouble())
    }

    private fun percent(share: Double): Int = (share * 100).roundToInt()
}
