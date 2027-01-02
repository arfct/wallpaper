package com.artifact.wallpaper

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.LocalOverscrollFactory
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.drag
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.BlurredEdgeTreatment
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.colorspace.ColorSpaces
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.toggleableState
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.artifact.wallpaper.core.ColorWallpaper
import com.artifact.wallpaper.core.ColorWallpaper.Oklch
import com.artifact.wallpaper.core.ColorWallpaper.Pick
import com.artifact.wallpaper.core.PhotoPlace
import com.artifact.wallpaper.core.PhotoWash
import com.artifact.wallpaper.core.SliderStops
import com.artifact.wallpaper.core.WallpaperCurve
import com.artifact.wallpaper.core.WallpaperPalettes
import com.artifact.wallpaper.core.WallpaperTexture
import kotlin.math.roundToInt

/** [color] for Compose, in Display P3. */
internal fun p3Color(color: Oklch): Color = ColorWallpaper.p3(color).let { Color(it[0].toFloat(), it[1].toFloat(), it[2].toFloat(), 1f, ColorSpaces.DisplayP3) }

/** The most height the preview and the picker share, and the least a short window brings it to. */
private val HERO = 248.dp
private val HERO_LEAST = 140.dp

/** What the sheet has above and below the preview, with the bars of the screen: a window shorter than this and [HERO] has a shorter preview. */
private val AROUND = 288.dp

/** What each row under the preview adds: an effect, or a texture's size. */
private val ROW = 48.dp

/** The blends the sheet offers, in its menu's order. None and Soft overlay are gone from it; a wallpaper kept with either still reads. */
internal val BLENDS = listOf(PhotoWash.Blend.Duotone, PhotoWash.Blend.Multiply, PhotoWash.Blend.Screen, PhotoWash.Blend.PhotoSoftLight, PhotoWash.Blend.Overlay, PhotoWash.Blend.Color, PhotoWash.Blend.Tint)

/** The field's thumb's width. */
private val THUMB = 28.dp

/** The strip of hues' height, its thumb two thirds of it, and the gap that joins it to the field over it. */
private val STRIP = 24.dp
private val HUE_THUMB = 16.dp
private val PICKER_GAP = 2.dp

/** The sheet's sides, and those of its rows of icons, which are this much nearer the edge so that the icons, not the space to touch round them, line up with the preview. */
private val SIDES = 24.dp
private val ICON_SIDES = 12.dp

/** The line round anything drawn in a chosen color, so white and black still have an edge on the sheet, light or dark. */
@Composable
private fun edge(): Color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.18f)

/** How the bottom color is chosen. */
internal enum class Second(val label: String, val letter: String?, val tag: String) {
    Solid("Solid", "S", "color-second-solid"),
    Auto("Auto", null, "color-second-auto"),
    Custom("Custom", null, "color-second-custom"),
}

internal val ColorWallpaper.Spec.mode: Second get() = if (!gradient) Second.Solid else if (second == null) Second.Auto else Second.Custom

/** The color at the bottom of the picture: the top one again when it is solid. */
internal val ColorWallpaper.Spec.below: Oklch get() = if (gradient) bottom else first

/**
 * The gradient with its bottom color chosen as [mode]. [left] is the colors
 * Custom had when it was left, and the color it left in their place: Custom
 * brings them back while that one is unchanged.
 */
internal fun ColorWallpaper.Spec.turned(mode: Second, left: Pair<ColorWallpaper.Spec, Oklch>?): ColorWallpaper.Spec = when (mode) {
    Second.Solid -> copy(gradient = false, second = null, mid = null, bias = 0.5)
    // Auto's one color is the middle of its gradient.
    Second.Auto -> copy(first = if (this.mode == Second.Custom) ColorWallpaper.color(this, bias) else first, gradient = true, second = null, mid = null, bias = 0.5)
    Second.Custom -> left?.takeIf { it.second == first }?.first?.let { copy(first = it.first, gradient = true, second = it.second, mid = it.mid, bias = it.bias) }
        ?: if (auto) chosen else copy(gradient = true, second = bottom)
}

/**
 * Where the picker is: the [hue] its strip of hues is on and the color as
 * the field holds it ([pick]). Kept beside the color, so black and the
 * grays remember their hue.
 */
internal data class Picker(val hue: Double, val pick: Pick)

internal fun pickerFor(color: Oklch, hue: Double): Picker = ColorWallpaper.pick(color, hue).let { Picker(it.h, it) }

/**
 * The wallpaper's color: a top color and a bottom one,
 * as a raking gradient. The bottom color is Solid (the top one again, so
 * the picture is one color), Auto or Custom (chosen). Auto is Euclid's ramp
 * a little lighter to a little darker than one color, which is its middle
 * ([ColorWallpaper.Spec.auto]); turned to Custom it looks nearly the same, as three
 * colors.
 *
 * The preview is the wallpaper itself, drawn small in Display P3 with its
 * noise. The two colors are the two dots on it, the bottom one lettered S
 * while it follows the top, and Auto's one color is a dot in the middle; a tap on its top or bottom takes that
 * color to the picker beside it. The A in its corner chooses among the
 * bottom's three ways ([TypeMenu]), and Swap in the other turns the
 * gradient over.
 * The picker is a field for one hue laid out as Okhsv, white at its top
 * left, the purest color at its top right and black along its bottom,
 * over a strip of hues, which moves the hue and keeps the thumb where it
 * is on the field. Moving the
 * picker with the bottom chosen makes the bottom Custom. A Custom bottom
 * has a third dot between them: a tap gives the gradient a middle color,
 * which the picker then moves, a drag up or down moves where the
 * gradient passes through it, its easing a Bézier ([ColorWallpaper.color]),
 * and a swipe sideways removes it.
 *
 * A photo, a texture, a curve and a Highlight are effects, any of them
 * together. The bottom row has a button to add each one there isn't, and
 * Random Colors; an effect there is has a row under the picker instead,
 * with its kind, its strength and a button that takes it off. The colors
 * lie over the photo ([PhotoWash]) by one of [BLENDS] and light the texture
 * ([WallpaperTexture]) and the curve ([WallpaperCurve]). A Highlight needs a
 * slope to show on, so it can be added only with one of those two.
 *
 * The sheet has no handle and opens whole. In a short window the preview
 * and the picker are shorter, and the sheet scrolls where that isn't enough.
 *
 * It is up while [WallpaperEditor.start] is set. [container] is the sheet
 * it stands in, for an app with a sheet of its own.
 */
@Composable
fun WallpaperSheet(
    editor: WallpaperEditor,
    container: @Composable (onDismiss: () -> Unit, content: @Composable ColumnScope.() -> Unit) -> Unit = { onDismiss, content -> PlainSheet(onDismiss, content) },
) {
    val start = editor.start ?: return
    // The colors and the surface they light; the wash is beside them.
    var spec by remember { mutableStateOf(start.copy(wash = null)) }
    val photoMode = editor.photoMode
    val photo = editor.photo
    // Each effect, or the last one there was, which its row shows as it closes. A texture added again is that one: Damask at first.
    val texture = lastOf(spec.texture, WallpaperTexture.Texture(WallpaperTexture.Kind.Damask))
    val curve = lastOf(spec.curve, WallpaperCurve.Curve(WallpaperCurve.Axis.Vertical))
    val reflect = lastOf(spec.reflect, HIGHLIGHT)
    // How the colors lie over the photo; each blend's strength is kept as it is left. A photo kept bare
    // (no wash, or None) opens as the first blend at no strength, so it looks as it was.
    var wash by remember {
        val kept = start.wash?.takeIf { it.blend != PhotoWash.Blend.None }
        mutableStateOf(kept ?: if (photoMode) PhotoWash.Wash(BLENDS[0], 0.0, blur = start.wash?.blur ?: 1.0) else PhotoWash.Wash(PhotoWash.Blend.Duotone))
    }
    val strengths = remember { mutableMapOf<PhotoWash.Blend, Double>().also { m -> start.wash?.let { m[it.blend] = it.amount } } }
    // A saturation kept from before the slider went stays as it was; the colors chosen are the way to change it now.
    val saturation = remember { start.wash?.saturation ?: 1.0 }
    // A wash of nothing stays where the photo has an effect: without one the line would be a color's.
    val look = if (photoMode) spec.copy(wash = wash.copy(saturation = saturation).takeUnless { it.bare && !spec.lit }) else spec
    // Which color the picker moves: the top, the bottom, or the middle.
    var bottom by remember { mutableStateOf(false) }
    var middle by remember { mutableStateOf(false) }
    // The colors Custom had when it was left, and the color it left in their place: Custom brings them back while that one is unchanged.
    var left by remember { mutableStateOf<Pair<ColorWallpaper.Spec, Oklch>?>(null) }
    var picker by remember { mutableStateOf(pickerFor(start.first, start.first.h)) }
    fun show(next: ColorWallpaper.Spec, second: Boolean) {
        spec = next; bottom = second; middle = false
        picker = pickerFor(if (second) next.below else next.first, picker.hue)
    }
    // The middle dot chosen: it becomes a color of its own, the one the gradient has there, if it is not one yet.
    fun showMiddle() {
        val color = spec.middle ?: ColorWallpaper.color(spec, spec.bias)
        spec = spec.copy(mid = color); bottom = false; middle = true
        picker = pickerFor(color, picker.hue)
    }
    fun bias(to: Double) {
        if (!middle) showMiddle()
        spec = spec.copy(bias = to.coerceIn(ColorWallpaper.BIAS_MIN, ColorWallpaper.BIAS_MAX))
    }
    fun move(to: Picker) {
        picker = to
        val color = to.pick.color
        if (middle) spec = spec.copy(mid = color)
        else if (bottom) spec = spec.copy(gradient = true, second = color) else spec = spec.copy(first = color)
    }
    // The gradient turned over; the picker stays on the end it was on, which has the other's color now.
    fun turn(to: ColorWallpaper.Spec) {
        spec = to
        picker = pickerFor(if (middle) spec.middle ?: spec.first else if (bottom) spec.below else spec.first, picker.hue)
    }
    fun swap() = turn(spec.swapped)
    // Each photo picked starts as Duotone, whole, with the lighter color on top.
    val picks = remember { editor.picks }
    LaunchedEffect(editor.picks) { if (editor.picks != picks) { strengths.clear(); wash = PhotoWash.Wash(PhotoWash.Blend.Duotone); turn(spec.lightTop) } }
    fun second(mode: Second) {
        val from = spec
        if (mode == from.mode) return
        val next = from.turned(mode, left)
        if (from.mode == Second.Custom) left = from to next.first
        show(next, mode != Second.Auto)
    }
    // The wallpaper behind the sheet shows the color as it changes, and goes back to the kept one when the sheet closes unset.
    // A photo not chosen yet shows the kept wallpaper meanwhile.
    val place = editor.place
    LaunchedEffect(look, photoMode, photo, place) { if (!photoMode) OwnWallpaper.tryColor(look) else OwnWallpaper.tryLook(photo?.let { look }, photo, place) }
    DisposableEffect(Unit) { onDispose { OwnWallpaper.tryColor(null) } }
    val window = with(LocalDensity.current) { LocalWindowInfo.current.containerSize.height.toDp() }
    val rows = listOf(spec.curve != null, photoMode, spec.texture != null, spec.texture != null, spec.reflect != null).count { it }
    val hero = (window - AROUND - ROW * rows).coerceIn(HERO_LEAST, HERO)
    val choosePhoto = { editor.pick(WallpaperSource.Photos) }
    container({ editor.close() }) {
        // Nothing here stretches or glows at the end of a scroll: the sheet fits, and scrolls only in a window too short for it.
        CompositionLocalProvider(LocalOverscrollFactory provides null) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(top = 20.dp, bottom = 16.dp)) {
                Row(Modifier.fillMaxWidth().padding(start = ICON_SIDES, end = SIDES), verticalAlignment = Alignment.CenterVertically) {
                    EffectsMenu()
                    Spacer(Modifier.weight(1f))
                    SheetButton(R.drawable.wallpaper_ic_close, "Cancel", "color-cancel", on = false) { editor.close() }
                    Spacer(Modifier.width(8.dp))
                    SheetButton(R.drawable.wallpaper_ic_check, "Apply", "color-set", on = true, enabled = (!photoMode || photo != null) && !editor.keeping, strong = true) { editor.keep(look, photoMode) }
                }
                Row(Modifier.padding(horizontal = SIDES).padding(top = 16.dp).height(hero), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                    Box {
                        Preview(look, bottom, middle, hero, photo.takeIf { photoMode }, place, photoMode, choosePhoto, ::showMiddle, ::bias, { show(spec.copy(mid = null, bias = 0.5), true) }) { show(spec, it) }
                        // Out past the preview's sides, so the bottom color's dot between them keeps its own space to touch.
                        TypeMenu(spec.mode, Modifier.align(Alignment.BottomStart).offset(x = -CORNER_OUT), ::second)
                        PreviewButton(R.drawable.wallpaper_ic_swap, "Swap colors", "color-swap", Modifier.align(Alignment.BottomEnd).offset(x = CORNER_OUT), enabled = spec.gradient) { swap() }
                    }
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(PICKER_GAP)) {
                        Field(picker.pick, Modifier.weight(1f).fillMaxWidth()) { color -> move(Picker(picker.pick.h, ColorWallpaper.pick(color, picker.pick.h))) }
                        HueStrip(picker) { hue ->
                            val at = ColorWallpaper.hsv(picker.pick.color, picker.pick.h)
                            move(Picker(hue, ColorWallpaper.pick(ColorWallpaper.okhsv(hue, at.s, at.v), hue)))
                        }
                    }
                }
                Column(Modifier.padding(horizontal = ICON_SIDES).padding(top = 8.dp)) {
                    Effect(spec.curve != null) {
                        EffectRow(
                            { RowIcon(R.drawable.wallpaper_ic_curve) },
                            { KindMenu("Curve", "wallpaper-curve", WallpaperCurve.Axis.entries, curve.axis, { it.label }, { "curve-${it.key}" }) { spec = spec.copy(curve = curve.copy(axis = it)) } },
                            "Curve", curve.amount, SliderStops.CURVE, "curve-amount",
                            says = ::saysCurve,
                            remove = "Remove curve" to "curve-remove", onRemove = { spec = spec.copy(curve = null) },
                        ) { spec = spec.copy(curve = curve.copy(amount = it)) }
                    }
                    Effect(photoMode) {
                        EffectRow(
                            { PhotoMenu(editor, R.drawable.wallpaper_ic_panorama, "Change photo") },
                            { KindMenu("Blend", "wallpaper-blend", BLENDS, wash.blend, { it.label }, { "wash-${it.key}" }) { blend ->
                                strengths[wash.blend] = wash.amount
                                wash = PhotoWash.Wash(blend, strengths[blend] ?: blend.amount, blur = wash.blur)
                            } },
                            "Strength", wash.amount, SliderStops.AMOUNT, "wash-amount",
                            remove = "Remove photo" to "photo-remove", onRemove = { editor.removePhoto() },
                        ) { wash = wash.copy(amount = it) }
                    }
                    Effect(spec.texture != null) {
                        Column {
                            EffectRow(
                                { RowIcon(R.drawable.wallpaper_ic_texture) },
                                { KindMenu("Texture", "wallpaper-texture", WallpaperTexture.Kind.entries, texture.kind, { it.label }, { "texture-${it.key}" }) { spec = spec.copy(texture = texture.copy(kind = it)) } },
                                "Depth", texture.depth, SliderStops.AMOUNT, "texture-depth",
                                remove = "Remove texture" to "texture-remove", onRemove = { spec = spec.copy(texture = null) },
                            ) { spec = spec.copy(texture = texture.copy(depth = it)) }
                            EffectRow({}, { RowName("Size") }, "Size", texture.size, SliderStops.SIZE, "texture-size") { spec = spec.copy(texture = texture.copy(size = it)) }
                        }
                    }
                    Effect(spec.reflect != null) {
                        EffectRow(
                            { RowIcon(R.drawable.wallpaper_ic_highlight) }, { RowName("Highlight") },
                            "Highlight", reflect, SliderStops.AMOUNT, "highlight-amount",
                            remove = "Remove Highlight" to "highlight-remove", onRemove = { spec = spec.copy(reflect = null, light = null) },
                        ) { spec = spec.copy(reflect = it) }
                    }
                }
                // An effect moves up from here to its row, and back.
                Row(Modifier.fillMaxWidth().padding(horizontal = ICON_SIDES).padding(top = 8.dp)) {
                    if (!photoMode) PhotoMenu(editor, R.drawable.wallpaper_ic_panorama, "Add photo")
                    if (spec.texture == null) SheetButton(R.drawable.wallpaper_ic_texture, "Add texture", "photo-texture", on = false) { spec = spec.copy(texture = texture) }
                    if (spec.curve == null) SheetButton(R.drawable.wallpaper_ic_curve, "Add curve", "curve-add", on = false) { spec = spec.copy(curve = WallpaperCurve.Curve(WallpaperCurve.Axis.Vertical)) }
                    if (spec.reflect == null) {
                        // Light shows on a slope, and a flat sheet has none.
                        val slopes = spec.texture != null || spec.curve != null
                        SheetButton(R.drawable.wallpaper_ic_highlight, if (slopes) "Add Highlight" else "Highlight needs a texture or a curve", "highlight-add", on = false, enabled = slopes) {
                            spec = spec.copy(reflect = shineFor(spec))
                        }
                    }
                    Spacer(Modifier.weight(1f))
                    SheetButton(R.drawable.wallpaper_ic_random, "Random Colors", "color-random", on = false) { show(WallpaperPalettes.random(spec, recolor = photoMode && wash.blend == PhotoWash.Blend.Duotone), false) }
                }
            }
        }
    }
}

/** What a Highlight starts at where the texture has none of its own to start with, or there is none. */
private const val HIGHLIGHT = 0.5

/** What a Highlight added to [spec] starts at: as much as suits the texture, since glass and metal shine more than cloth. */
internal fun shineFor(spec: ColorWallpaper.Spec): Double = spec.texture?.kind?.shine?.takeIf { it > 0.0 } ?: HIGHLIGHT

/** [value], or the last there was while it is null, [first] before any. */
@Composable
private fun <T : Any> lastOf(value: T?, first: T): T {
    val kept = remember { arrayOf<Any>(first) }
    if (value != null) kept[0] = value
    @Suppress("UNCHECKED_CAST")
    return kept[0] as T
}

/** An effect's row, there while [there] is, opening and closing as that changes. */
@Composable
private fun ColumnScope.Effect(there: Boolean, content: @Composable () -> Unit) =
    AnimatedVisibility(there, enter = expandVertically() + fadeIn(), exit = shrinkVertically() + fadeOut()) { content() }

/**
 * A row of an effect: its [icon], its kind or name ([title]), a slider
 * called [name] with its [stops], whose value reads as [says], and where there is a [remove],
 * its label and tag, the button that takes the effect off.
 */
@Composable
private fun EffectRow(
    icon: @Composable () -> Unit, title: @Composable () -> Unit,
    name: String, value: Double, stops: SliderStops, tag: String,
    says: (Int) -> String = { "$it%" }, remove: Pair<String, String>? = null, onRemove: () -> Unit = {}, onChange: (Double) -> Unit,
) = BoxWithConstraints(Modifier.fillMaxWidth()) {
    val middle = maxWidth - 96.dp
    Row(Modifier.fillMaxWidth().height(ROW), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(48.dp), contentAlignment = Alignment.Center) { icon() }
        Box(Modifier.width((middle * 0.46f).coerceAtMost(112.dp)).fillMaxHeight(), contentAlignment = Alignment.CenterStart) { title() }
        AmountSlider(name, { (value * 100).roundToInt() }, stops, tag, Modifier.weight(1f), says = says) { onChange(it / 100.0) }
        Box(Modifier.size(48.dp)) { if (remove != null) SheetButton(R.drawable.wallpaper_ic_remove, remove.first, remove.second, on = false, onClick = onRemove) }
    }
}

@Composable
private fun RowIcon(icon: Int) = Icon(painterResource(icon), contentDescription = null, tint = MaterialTheme.colorScheme.onSurface, modifier = Modifier.size(24.dp))

@Composable
private fun RowName(name: String) = Text(name, Modifier.padding(start = 8.dp), style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)

/** An effect's kind in its row, a menu of [kinds] with the one in use checked. [what] is what they are kinds of and [inset] how far its name is from its left. */
@Composable
internal fun <T> KindMenu(what: String, tag: String, kinds: List<T>, selected: T, label: (T) -> String, tagOf: (T) -> String, inset: Dp = 8.dp, enabled: Boolean = true, onChoose: (T) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val colors = MaterialTheme.colorScheme
    Box {
        Row(
            Modifier.heightIn(min = 48.dp).alpha(if (enabled) 1f else 0.38f).clip(RoundedCornerShape(12.dp)).clickable(enabled, role = Role.DropdownList, onClickLabel = "Change") { open = true }
                .semantics { contentDescription = "$what: ${label(selected)}" }.testTag(tag).padding(start = inset, end = 2.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            val style = MaterialTheme.typography.bodyLarge
            Text(label(selected), Modifier.weight(1f, fill = false), autoSize = TextAutoSize.StepBased(11.sp, style.fontSize, 0.5.sp), style = style, color = colors.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Icon(painterResource(R.drawable.wallpaper_ic_expand), contentDescription = null, tint = colors.onSurfaceVariant, modifier = Modifier.size(18.dp))
        }
        Kinds(open, { open = false }, kinds, selected, label, tagOf, onChoose)
    }
}

/** A menu of [kinds], the one in use checked. */
@Composable
private fun <T> Kinds(open: Boolean, onClose: () -> Unit, kinds: List<T>, selected: T, label: (T) -> String, tagOf: (T) -> String, onChoose: (T) -> Unit) =
    DropdownMenu(expanded = open, onDismissRequest = onClose, shape = RoundedCornerShape(16.dp)) {
        kinds.forEach { kind ->
            DropdownMenuItem(
                text = { Text(label(kind)) },
                trailingIcon = { if (kind == selected) Icon(painterResource(R.drawable.wallpaper_ic_check), contentDescription = null) },
                onClick = { onClose(); onChoose(kind) },
                modifier = Modifier.testTag(tagOf(kind)).semantics { this.selected = kind == selected },
            )
        }
    }

/** The sheet [WallpaperSheet] stands in by itself: whole at once, no handle, and nothing dimmed, so the wallpaper behind it shows as it is. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun PlainSheet(onDismiss: () -> Unit, content: @Composable ColumnScope.() -> Unit) =
    ModalBottomSheet(onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), scrimColor = Color.Transparent, dragHandle = null, content = content)

/** A button with [icon] that adds a photo or changes it: a menu of its sources (Choose File, Choose Photo, Camera). */
@Composable
private fun PhotoMenu(editor: WallpaperEditor, icon: Int, label: String) {
    var open by remember { mutableStateOf(false) }
    Box {
        SheetButton(icon, label, "wallpaper-photo", on = open) { open = true }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, shape = RoundedCornerShape(16.dp)) {
            PhotoSources(editor) { open = false }
        }
    }
}

/** Each place a photo can come from, and its icon. */
internal fun photoSources(): List<Pair<WallpaperSource, Int>> =
    listOf(WallpaperSource.Files to R.drawable.wallpaper_ic_folder, WallpaperSource.Photos to R.drawable.wallpaper_ic_photo, WallpaperSource.Camera to R.drawable.wallpaper_ic_camera).filter { it.first != WallpaperSource.Camera || OwnWallpaper.host.files != null }

/** A menu's items for those places. */
@Composable
internal fun PhotoSources(editor: WallpaperEditor, close: () -> Unit) =
    photoSources().forEach { (source, icon) ->
        DropdownMenuItem(
            text = { Text(source.title) },
            leadingIcon = { Icon(painterResource(icon), contentDescription = null) },
            onClick = { close(); editor.pick(source) },
            modifier = Modifier.testTag("photo-${source.name.lowercase()}"),
        )
    }

/**
 * The sheet's Effects menu: a switch for each way the wallpaper moves or
 * is lit, kept as it changes. Tilt-lighting, on by default, has the
 * wallpaper follow the phone's tilt ([WallpaperMotion]); Parallax, on too,
 * has it move with the launcher's pages. The wake and zoom move it anyway.
 */
@Composable
private fun EffectsMenu() {
    var open by remember { mutableStateOf(false) }
    Box {
        SheetButton(R.drawable.wallpaper_ic_effects, "Effects", "wallpaper-effects", on = false) { open = true }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, shape = RoundedCornerShape(16.dp)) {
            MotionItems()
        }
    }
}

/** A menu's switches for Tilt-lighting and Parallax. */
@Composable
internal fun MotionItems() {
    val context = LocalContext.current
    var motion by remember { mutableStateOf(OwnWallpaper.motion(context)) }
    var parallax by remember { mutableStateOf(OwnWallpaper.parallax(context)) }
    // A tap anywhere on the row turns it over, and the menu stays up.
    DropdownMenuItem(
        text = { Text("Tilt-lighting") },
        trailingIcon = { Switch(checked = motion, onCheckedChange = null) },
        onClick = { motion = !motion; OwnWallpaper.setMotion(context, motion) },
        modifier = Modifier.testTag("color-motion").semantics { role = Role.Switch; toggleableState = ToggleableState(motion) },
    )
    DropdownMenuItem(
        text = { Text("Parallax") },
        trailingIcon = { Switch(checked = parallax, onCheckedChange = null) },
        onClick = { parallax = !parallax; OwnWallpaper.setParallax(context, parallax) },
        modifier = Modifier.testTag("wallpaper-parallax").semantics { role = Role.Switch; toggleableState = ToggleableState(parallax) },
    )
}

/**
 * A round 48 dp button with [icon], filled with the accent's container
 * color while [on], or with the accent itself when [strong]; dimmed
 * while not [enabled].
 */
@Composable
private fun SheetButton(icon: Int, label: String, tag: String, on: Boolean, enabled: Boolean = true, strong: Boolean = false, onClick: () -> Unit) {
    val colors = MaterialTheme.colorScheme
    val fill = when { !on -> Color.Transparent; strong -> colors.primary; else -> colors.secondaryContainer }
    val tint = when { !on -> colors.onSurface; strong -> colors.onPrimary; else -> colors.onSecondaryContainer }
    Box(
        Modifier.size(48.dp).alpha(if (enabled) 1f else 0.38f).clip(CircleShape).background(fill)
            .clickable(enabled = enabled, role = Role.Button, onClickLabel = label, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Icon(painterResource(icon), contentDescription = label, tint = tint, modifier = Modifier.size(24.dp))
    }
}

/** How far the preview's corner buttons reach past its sides. */
private val CORNER_OUT = 5.dp

/** The gradient's type, an A in the preview's corner: a menu of the bottom color's three ways. */
@Composable
private fun TypeMenu(selected: Second, modifier: Modifier, onChoose: (Second) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box(modifier) {
        PreviewButton(R.drawable.wallpaper_ic_type, "Bottom color: ${selected.label}", "color-type") { open = true }
        Kinds(open, { open = false }, Second.entries, selected, { it.label }, { it.tag }, onChoose = onChoose)
    }
}

/** A white icon in a corner of the preview, with a soft shadow so that it shows on any color; dimmed while not [enabled]. */
@Composable
private fun PreviewButton(icon: Int, label: String, tag: String, modifier: Modifier = Modifier, enabled: Boolean = true, onClick: () -> Unit) {
    Box(
        modifier.size(48.dp).clip(CircleShape).clickable(enabled = enabled, role = Role.Button, onClickLabel = label, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        val image = painterResource(icon)
        val alpha = if (enabled) 1f else 0.5f
        // Android blurs from 12; before it the shadow is a hard one, just under the icon.
        Icon(image, contentDescription = null, tint = Color.Black.copy(alpha = 0.85f * alpha), modifier = Modifier.size(24.dp).offset(y = 0.5.dp).blur(1.5.dp, BlurredEdgeTreatment.Unbounded))
        Icon(image, contentDescription = label, tint = Color.White.copy(alpha = alpha), modifier = Modifier.size(24.dp))
    }
}

/** The preview's least width: its corner icons with the bottom color's dot between them. */
private val PREVIEW_LEAST = 104.dp

/**
 * The wallpaper in the screen's shape, [height] tall, drawn as the
 * wallpaper draws it: the colors, or in [photoMode] [photo] washed with
 * them, with their texture, curve and Highlight. Its colors are dots at its top and bottom, the one the picker
 * moves the larger, the bottom one lettered while it follows the top; a
 * tap on either half chooses it ([onChoose], true for the bottom). A
 * Custom bottom adds a dot for the middle color ([MidStop]). In
 * [photoMode] with no photo yet it is a tap to choose one ([onPhoto]).
 */
@Composable
private fun Preview(
    spec: ColorWallpaper.Spec,
    bottom: Boolean,
    middle: Boolean,
    height: Dp,
    photo: android.graphics.Bitmap?,
    place: PhotoPlace,
    photoMode: Boolean,
    onPhoto: () -> Unit,
    onMiddle: () -> Unit,
    onBias: (Double) -> Unit,
    onRemoveMiddle: () -> Unit,
    onChoose: (Boolean) -> Unit,
) {
    val metrics = LocalContext.current.resources.displayMetrics
    val density = LocalDensity.current
    val width = (height * (metrics.widthPixels.toFloat() / metrics.heightPixels.coerceAtLeast(1))).coerceIn(PREVIEW_LEAST, 168.dp)
    val wPx = with(density) { width.roundToPx() }
    val hPx = with(density) { height.roundToPx() }
    // The last picture stays while the next is drawn, so a drag doesn't flash the bare color.
    val picture = remember { mutableStateOf<ImageBitmap?>(null) }
    LivePicture(picture) {
        val unit = wPx * metrics.density.toDouble() / metrics.widthPixels.coerceAtLeast(1)
        if (photoMode && photo == null) null else Look(spec, photo, place, wPx, hPx, unit)
    }
    val shape = RoundedCornerShape(14.dp)
    val mode = spec.mode
    val colors = MaterialTheme.colorScheme
    if (photoMode && photo == null) {
        Box(
            Modifier.size(width, height).clip(shape).background(colors.onSurface.copy(alpha = 0.06f)).border(1.dp, edge(), shape)
                .clickable(role = Role.Button, onClick = onPhoto).testTag("color-preview"),
            contentAlignment = Alignment.Center,
        ) {
            Text("Choose a photo", Modifier.padding(12.dp), color = colors.onSurfaceVariant, style = MaterialTheme.typography.bodyMedium, textAlign = TextAlign.Center)
        }
        return
    }
    Box(Modifier.size(width, height).clip(shape).background(if (photoMode) colors.onSurface.copy(alpha = 0.06f) else p3Color(spec.first)).border(1.dp, edge(), shape).testTag("color-preview")) {
        Canvas(Modifier.fillMaxSize()) { picture.value?.let { drawImage(it, dstSize = IntSize(size.width.roundToInt(), size.height.roundToInt()), filterQuality = FilterQuality.Medium) } }
        if (mode == Second.Auto) Stop(spec.first, "Color", true, null, Alignment.Center, "color-auto", Modifier.fillMaxSize()) { onChoose(false) }
        else Column(Modifier.fillMaxSize()) {
            Stop(spec.first, "Top color", !bottom, null, Alignment.TopCenter, "color-top", Modifier.weight(1f)) { onChoose(false) }
            Stop(spec.below, "Bottom color, ${mode.label.lowercase()}", bottom, mode.letter, Alignment.BottomCenter, "color-bottom", Modifier.weight(1f)) { onChoose(true) }
        }
        if (mode == Second.Custom) MidStop(spec, middle, height, Modifier.align(Alignment.TopCenter), onMiddle, onBias, onRemoveMiddle)
    }
}

/** The middle dot's place to touch: wider than the dot, so a drag finds it. */
private val MID_TOUCH = 48.dp

/**
 * The middle color's dot on the preview, [ColorWallpaper.Spec.bias] of
 * the way down. Without a middle color yet it is small and shows the
 * gradient's own color there with a plus; a tap chooses it ([onMiddle]),
 * a drag up or down moves it ([onBias]) between
 * [ColorWallpaper.BIAS_MIN] and [ColorWallpaper.BIAS_MAX], and a swipe
 * sideways past [MID_TOUCH] removes the middle color ([onRemove]). The
 * drag's first move past the touch slop decides which it is.
 */
@Composable
private fun MidStop(spec: ColorWallpaper.Spec, selected: Boolean, height: Dp, modifier: Modifier, onMiddle: () -> Unit, onBias: (Double) -> Unit, onRemove: () -> Unit) {
    val density = LocalDensity.current
    val hPx = with(density) { height.toPx() }
    val touch = with(density) { MID_TOUCH.toPx() }
    val color = spec.middle ?: ColorWallpaper.color(spec, spec.bias)
    val size by animateDpAsState(if (selected) 30.dp else if (spec.middle != null) 22.dp else 18.dp, label = "mid")
    val bias by rememberUpdatedState(spec.bias)
    val choose by rememberUpdatedState(onMiddle)
    val move by rememberUpdatedState(onBias)
    val remove by rememberUpdatedState(onRemove)
    val has by rememberUpdatedState(spec.middle != null)
    // How far a sideways swipe has carried the dot.
    var slide by remember { mutableStateOf(0f) }
    Box(
        modifier.offset { IntOffset(slide.roundToInt(), (bias * hPx - touch / 2).roundToInt()) }.size(MID_TOUCH)
            .alpha(1f - (kotlin.math.abs(slide) / (touch * 2)).coerceAtMost(0.6f))
            .pointerInput(hPx) {
                awaitEachGesture {
                    val down = awaitFirstDown()
                    choose()
                    var at = bias
                    // Null until the drag passes the touch slop, then whether it is sideways.
                    var sideways: Boolean? = null
                    var travel = Offset.Zero
                    try {
                        drag(down.id) { change ->
                            val d = change.positionChange()
                            travel += d
                            if (sideways == null && travel.getDistance() > viewConfiguration.touchSlop) sideways = has && kotlin.math.abs(travel.x) > kotlin.math.abs(travel.y)
                            when (sideways) {
                                true -> slide = travel.x
                                false -> { at = (at + d.y / hPx).coerceIn(ColorWallpaper.BIAS_MIN, ColorWallpaper.BIAS_MAX); move(at) }
                                null -> {}
                            }
                            change.consume()
                        }
                        if (sideways == true && kotlin.math.abs(slide) > touch) remove()
                    } finally {
                        slide = 0f
                    }
                }
            }
            .semantics {
                contentDescription = if (spec.middle != null) "Middle color" else "Add a middle color"
                stateDescription = "${(bias * 100).roundToInt()}% down"
                if (spec.middle != null) customActions = listOf(CustomAccessibilityAction("Remove middle color") { remove(); true })
            }
            .testTag("color-mid"),
        contentAlignment = Alignment.Center,
    ) {
        Dot(color, size, letter = if (spec.middle == null) "+" else null)
    }
}

/** One of the picture's colors on the preview: its part of it to tap, and a dot [at] its place there, with [letter] in it. */
@Composable
private fun Stop(color: Oklch, name: String, selected: Boolean, letter: String?, at: Alignment, tag: String, modifier: Modifier, onClick: () -> Unit) {
    val size by animateDpAsState(if (selected) 30.dp else 22.dp, label = "stop")
    Box(
        modifier.fillMaxWidth()
            .selectable(selected, interactionSource = remember { MutableInteractionSource() }, indication = null, role = Role.RadioButton, onClick = onClick)
            .semantics { contentDescription = name }.testTag(tag),
    ) {
        // Centered on the same line at either size.
        Dot(color, size, Modifier.align(at).padding(vertical = 25.dp - size / 2), letter)
    }
}

/**
 * A color in a white ring, as a thumb or one of the picture's colors:
 * seen on any color under it. [letter] is written on the color.
 */
@Composable
internal fun Dot(color: Oklch, size: Dp, modifier: Modifier = Modifier, letter: String? = null) {
    Box(
        modifier.size(size).border(0.5.dp, Color.Black.copy(alpha = 0.3f), CircleShape).padding(0.5.dp).background(Color.White, CircleShape).padding(2.5.dp)
            .background(p3Color(color), CircleShape).border(0.5.dp, Color.Black.copy(alpha = 0.18f), CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        if (letter != null) {
            val type = with(LocalDensity.current) { ((size - 6.dp) * 0.62f).toSp() }
            // Euclid's ladder has white words from about its 600 down.
            BasicText(letter, style = TextStyle(color = if (color.l > 0.66) Color.Black else Color.White, fontSize = type, lineHeight = type, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center, platformStyle = PlatformTextStyle(includeFontPadding = false), lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.Both)), maxLines = 1)
        }
    }
}

/**
 * The picker's field for [pick]'s hue, as Okhsv lays it out
 * ([ColorWallpaper.field]): saturation from white or gray at the left to
 * the hue's purest Display P3 color at the right, value from the top to
 * black at the bottom. Along the bottom every saturation is black, so the
 * thumb keeps the one last touched there.
 */
@Composable
internal fun Field(pick: Pick, modifier: Modifier, onChange: (Oklch) -> Unit) {
    val shape = RoundedCornerShape(topStart = 14.dp, topEnd = 14.dp)
    val picture by madeOf({ pick.h }) { OwnWallpaper.p3Bitmap(ColorWallpaper.field(it, FIELD_COLS, FIELD_ROWS), FIELD_COLS, FIELD_ROWS).asImageBitmap() }
    var held by remember { mutableStateOf(false) }
    var touched by remember { mutableStateOf<ColorWallpaper.Hsv?>(null) }
    val at = remember(pick) { ColorWallpaper.hsv(pick.color, pick.h) }.let { if (it.v < 1e-3 && touched != null) it.copy(s = touched!!.s) else it }
    Thumbed(
        modifier.semantics { contentDescription = "Saturation and brightness"; stateDescription = "${(at.s * 100).roundToInt()}% saturated, ${(at.v * 100).roundToInt()}% bright" }.testTag("color-field"),
        x = at.s.toFloat(), y = 1f - at.v.toFloat(), color = pick.color, inset = 0.dp, keep = 10.dp,
        onHeld = { held = it }, held = held,
        onTouch = { x, y ->
            touched = ColorWallpaper.Hsv(x.toDouble(), 1.0 - y)
            onChange(ColorWallpaper.okhsv(pick.h, x.toDouble(), 1.0 - y))
        },
    ) {
        Box(Modifier.fillMaxSize().clip(shape).border(1.dp, edge(), shape)) { picture?.let { Image(it, contentDescription = null, contentScale = ContentScale.FillBounds, modifier = Modifier.fillMaxSize()) } }
    }
}

private const val FIELD_COLS = 96
private const val FIELD_ROWS = 72

/** Every hue, joined under the field: a little of the way to its purest ([ColorWallpaper.hues]), and the thumb a plain white dot. */
@Composable
internal fun HueStrip(picker: Picker, onChange: (Double) -> Unit) {
    val hues = remember { ColorWallpaper.hues(0.15).map(::p3Color) }
    val inset = STRIP / 2
    val shape = RoundedCornerShape(bottomStart = 14.dp, bottomEnd = 14.dp)
    Thumbed(
        // Compose takes a touch up to 12 dp below it as its own, since it is shorter than 48 dp.
        Modifier.fillMaxWidth().height(STRIP).testTag("color-hue").semantics {
            contentDescription = "Hue"
            progressBarRangeInfo = ProgressBarRangeInfo(picker.hue.toFloat(), 0f..360f)
            setProgress { onChange(it.toDouble().coerceIn(0.0, 360.0)); true }
        },
        x = (picker.hue / 360.0).toFloat(), y = 0.5f, color = null, inset = inset, keep = 0.dp,
        onHeld = {}, held = false,
        onTouch = { x, _ -> onChange(x * 360.0) },
    ) {
        Canvas(Modifier.fillMaxSize().clip(shape).border(1.dp, edge(), shape)) {
            drawRect(Brush.horizontalGradient(hues, startX = inset.toPx(), endX = size.width - inset.toPx()))
        }
    }
}

/**
 * [content] with a thumb over it at [x], [y], each 0 to 1 of its size
 * less [inset] at the left and right; the thumb's middle is drawn no
 * nearer an edge than [keep]. A finger down anywhere on it moves
 * the thumb there at once and takes the drag, so neither the sheet nor
 * its scrolling moves under a finger that is picking; the thumb is
 * larger while [held]. With no [color] it is a plain white dot.
 */
@Composable
private fun Thumbed(
    modifier: Modifier, x: Float, y: Float, color: Oklch?, inset: Dp, keep: Dp, held: Boolean,
    onHeld: (Boolean) -> Unit, onTouch: (x: Float, y: Float) -> Unit, content: @Composable BoxScope.() -> Unit,
) {
    val touch by rememberUpdatedState(onTouch)
    val hold by rememberUpdatedState(onHeld)
    var size by remember { mutableStateOf(IntSize.Zero) }
    val insetPx = with(LocalDensity.current) { inset.toPx() }
    val thumb by animateDpAsState(if (color == null) HUE_THUMB else if (held) THUMB + 10.dp else THUMB, label = "thumb")
    val thumbPx = with(LocalDensity.current) { thumb.toPx() }
    Box(
        modifier.onSizeChanged { size = it }.pointerInput(insetPx) {
            fun at(p: Offset) {
                val across = (this.size.width - 2 * insetPx).coerceAtLeast(1f)
                touch(((p.x - insetPx) / across).coerceIn(0f, 1f), (p.y / this.size.height.coerceAtLeast(1)).coerceIn(0f, 1f))
            }
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false)
                down.consume(); hold(true); at(down.position)
                try { drag(down.id) { it.consume(); at(it.position) } } finally { hold(false) }
            }
        },
    ) {
        content()
        val keepPx = with(LocalDensity.current) { keep.toPx() }
        val cx = (insetPx + x.coerceIn(0f, 1f) * (size.width - 2 * insetPx)).coerceIn(keepPx, (size.width - keepPx).coerceAtLeast(keepPx))
        val cy = (y.coerceIn(0f, 1f) * size.height).coerceIn(keepPx, (size.height - keepPx).coerceAtLeast(keepPx))
        val at = Modifier.offset { IntOffset((cx - thumbPx / 2).roundToInt(), (cy - thumbPx / 2).roundToInt()) }
        if (color == null) Box(at.size(thumb).shadow(1.5.dp, CircleShape).background(Color.White, CircleShape)) else Dot(color, thumb, at)
    }
}
