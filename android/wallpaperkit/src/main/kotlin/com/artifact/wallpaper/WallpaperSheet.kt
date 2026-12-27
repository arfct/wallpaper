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
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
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
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.colorspace.ColorSpaces
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.toggleableState
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.artifact.wallpaper.core.ColorWallpaper
import com.artifact.wallpaper.core.ColorWallpaper.Oklch
import com.artifact.wallpaper.core.ColorWallpaper.Pick
import com.artifact.wallpaper.core.PhotoWash
import com.artifact.wallpaper.core.WallpaperPalettes
import com.artifact.wallpaper.core.WallpaperTexture
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** [color] for Compose, in Display P3. */
private fun p3Color(color: Oklch): Color = ColorWallpaper.p3(color).let { Color(it[0].toFloat(), it[1].toFloat(), it[2].toFloat(), 1f, ColorSpaces.DisplayP3) }

/** The most height the preview and the picker share, and the least a short window brings it to. */
private val HERO = 248.dp
private val HERO_LEAST = 140.dp

/** What the sheet has above and below the preview, with the bars of the screen: a window shorter than this and [HERO] has a shorter preview. */
private val AROUND = 232.dp

/** What a photo's strength adds below the picker. */
private val PHOTO_ROWS = 68.dp

/** What a texture's depth and size add below the picker. */
private val TEXTURE_ROWS = 116.dp

/** The blends the sheet offers, in its menu's order. None and Soft overlay are gone from it; a wallpaper kept with either still reads. */
private val BLENDS = listOf(PhotoWash.Blend.Tint, PhotoWash.Blend.Duotone, PhotoWash.Blend.Multiply, PhotoWash.Blend.Screen, PhotoWash.Blend.PhotoSoftLight, PhotoWash.Blend.Overlay, PhotoWash.Blend.Color)

/** A thumb's width, and a strip's height. */
private val THUMB = 28.dp

/** Between the preview and its type, and the field and its hues, so the two rows line up. */
private val PICKER_GAP = 10.dp

/** The line round anything drawn in a chosen color, so white and black still have an edge on the sheet, light or dark. */
@Composable
private fun edge(): Color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.18f)

/** How the bottom color is chosen. */
private enum class Second(val label: String, val letter: String?, val tag: String) {
    Solid("Solid", "S", "color-second-solid"),
    Auto("Auto", null, "color-second-auto"),
    Custom("Custom", null, "color-second-custom"),
}

private val ColorWallpaper.Spec.mode: Second get() = if (!gradient) Second.Solid else if (second == null) Second.Auto else Second.Custom

/** The color at the bottom of the picture: the top one again when it is solid. */
private val ColorWallpaper.Spec.below: Oklch get() = if (gradient) bottom else first

/**
 * Where the picker is: the [hue] its strip of hues is on and the color as
 * the field holds it ([pick]). Kept beside the color, so black and the
 * grays remember their hue.
 */
private data class Picker(val hue: Double, val pick: Pick)

private fun pickerFor(color: Oklch, hue: Double): Picker = ColorWallpaper.pick(color, hue).let { Picker(it.h, it) }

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
 * color to the picker beside it. The capsule under it chooses among the
 * bottom's three ways ([TypeMenu]).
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
 * Above them, Color or Photo. Photo keeps a
 * photo, from Photos or Files, and lays the same colors over it ([PhotoWash])
 * by one of the blends in the header's blend menu ([BLENDS]), at the
 * strength of the slider under the picker, 0 for the photo bare. The preview is then the photo
 * washed, as is the wallpaper behind the sheet; with no photo yet the
 * preview is where to choose one.
 *
 * The sheet has no handle and opens whole. In a short window the preview
 * and the picker are shorter, so nothing needs scrolling to.
 *
 * A texture the colors light ([WallpaperTexture]) is the other choice in
 * the photo's menu, and takes a photo's place. While there is one, the
 * header has a menu of them where a photo has its blends, and sliders for
 * its depth and size are under the picker.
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
    val colors = MaterialTheme.colorScheme
    // The colors alone; the wash is beside them.
    var spec by remember { mutableStateOf(start.copy(wash = null)) }
    val photoMode = editor.photoMode
    val photo = editor.photo
    // The texture, or the last one there was, which Texture brings back: Damask at first.
    var lastTexture by remember { mutableStateOf(start.texture ?: WallpaperTexture.Texture(WallpaperTexture.Kind.Damask)) }
    val texture = spec.texture ?: lastTexture
    LaunchedEffect(spec.texture) { spec.texture?.let { lastTexture = it } }
    // A photo takes the texture's place.
    LaunchedEffect(photoMode) { if (photoMode) spec = spec.copy(texture = null) }
    // How the colors lie over the photo; each blend's strength is kept as it is left. A photo kept bare
    // (no wash, or None) opens as the first blend at no strength, so it looks as it was.
    var wash by remember {
        val kept = start.wash?.takeIf { it.blend != PhotoWash.Blend.None }
        mutableStateOf(kept ?: if (photoMode && photo != null) PhotoWash.Wash(BLENDS[0], 0.0) else PhotoWash.Wash(PhotoWash.Blend.Duotone))
    }
    // Each photo picked starts as Duotone, whole.
    val picks = remember { editor.picks }
    LaunchedEffect(editor.picks) { if (editor.picks != picks) wash = PhotoWash.Wash(PhotoWash.Blend.Duotone) }
    val strengths = remember { mutableMapOf<PhotoWash.Blend, Double>().also { m -> start.wash?.let { m[it.blend] = it.amount } } }
    // A saturation kept from before the slider went stays as it was; the colors chosen are the way to change it now.
    val saturation = remember { start.wash?.saturation ?: 1.0 }
    val look = if (photoMode) spec.copy(texture = null, wash = wash.copy(saturation = saturation).takeUnless { it.bare }) else spec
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
    fun second(mode: Second) {
        val from = spec
        if (mode == from.mode) return
        val next = when (mode) {
            Second.Solid -> from.copy(gradient = false, second = null, mid = null, bias = 0.5)
            // Auto's one color is the middle of its gradient.
            Second.Auto -> from.copy(first = if (from.mode == Second.Custom) ColorWallpaper.color(from, from.bias) else from.first, gradient = true, second = null, mid = null, bias = 0.5)
            Second.Custom -> left?.takeIf { it.second == from.first }?.first?.let { from.copy(first = it.first, gradient = true, second = it.second, mid = it.mid, bias = it.bias) }
                ?: if (from.auto) from.chosen else from.copy(gradient = true, second = from.bottom)
        }
        if (from.mode == Second.Custom) left = from to next.first
        show(next, mode != Second.Auto)
    }
    // The wallpaper behind the sheet shows the color as it changes, and goes back to the kept one when the sheet closes unset.
    // A photo not chosen yet shows the kept wallpaper meanwhile.
    LaunchedEffect(look, photoMode, photo) { if (!photoMode) OwnWallpaper.tryColor(look) else OwnWallpaper.tryLook(photo?.let { look }, photo) }
    DisposableEffect(Unit) { onDispose { OwnWallpaper.tryColor(null) } }
    val window = with(LocalDensity.current) { LocalWindowInfo.current.containerSize.height.toDp() }
    val hero = (window - AROUND - if (photoMode) PHOTO_ROWS else if (spec.texture != null) TEXTURE_ROWS else 0.dp).coerceIn(HERO_LEAST, HERO)
    val choosePhoto = { editor.pick(WallpaperSource.Photos) }
    container({ editor.close() }) {
        // Nothing here stretches or glows at the end of a scroll: the sheet fits, and scrolls only in a window too short for it.
        CompositionLocalProvider(LocalOverscrollFactory provides null) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 24.dp).padding(top = 20.dp, bottom = 16.dp)) {
                // The menus at the left, and Cancel and Apply at the right.
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    SheetButton(R.drawable.wallpaper_ic_random, "Random colors", "color-random", on = false) { show(WallpaperPalettes.random(spec), false) }
                    Spacer(Modifier.width(4.dp))
                    ImageMenu(editor, photoMode && photo != null, spec.texture != null, { editor.removePhoto(); spec = spec.copy(texture = spec.texture ?: texture) }) {
                        if (photoMode) editor.removePhoto() else spec = spec.copy(texture = null)
                    }
                    AnimatedVisibility(photoMode && photo != null, Modifier.padding(start = 4.dp), enter = fadeIn(), exit = fadeOut()) {
                        BlendMenu(wash.blend) { blend ->
                            strengths[wash.blend] = wash.amount
                            wash = PhotoWash.Wash(blend, strengths[blend] ?: blend.amount)
                        }
                    }
                    AnimatedVisibility(!photoMode && spec.texture != null, Modifier.padding(start = 4.dp), enter = fadeIn(), exit = fadeOut()) {
                        TextureMenu(texture.kind) { kind -> spec = spec.copy(texture = texture.copy(kind = kind)) }
                    }
                    Spacer(Modifier.width(4.dp))
                    EffectsMenu()
                    Spacer(Modifier.weight(1f))
                    SheetButton(R.drawable.wallpaper_ic_close, "Cancel", "color-cancel", on = false) { editor.close() }
                    Spacer(Modifier.width(8.dp))
                    SheetButton(R.drawable.wallpaper_ic_check, "Apply", "color-set", on = true, enabled = !photoMode || photo != null, strong = true) { editor.keep(look, photoMode) }
                }
                Row(Modifier.padding(top = 16.dp).height(hero), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                    val preview = hero - THUMB - PICKER_GAP
                    Column(Modifier.width(IntrinsicSize.Min), verticalArrangement = Arrangement.spacedBy(PICKER_GAP)) {
                        Preview(look, bottom, middle, preview, photo.takeIf { photoMode }, photoMode, choosePhoto, ::showMiddle, ::bias, { show(spec.copy(mid = null, bias = 0.5), true) }) { show(spec, it) }
                        TypeMenu(spec.mode, Modifier.fillMaxWidth().height(THUMB), ::second)
                    }
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(PICKER_GAP)) {
                        Field(picker.pick, Modifier.weight(1f).fillMaxWidth()) { color -> move(Picker(picker.pick.h, ColorWallpaper.pick(color, picker.pick.h))) }
                        HueStrip(picker) { hue ->
                            val at = ColorWallpaper.hsv(picker.pick.color, picker.pick.h)
                            move(Picker(hue, ColorWallpaper.pick(ColorWallpaper.okhsv(hue, at.s, at.v), hue)))
                        }
                    }
                }
                AnimatedVisibility(photoMode, enter = expandVertically() + fadeIn(), exit = shrinkVertically() + fadeOut()) {
                    Column(Modifier.padding(top = 16.dp)) {
                        SliderRow("Strength", wash.amount, 0.0..1.0, "wash-amount") { wash = wash.copy(amount = it) }
                    }
                }
                AnimatedVisibility(!photoMode && spec.texture != null, enter = expandVertically() + fadeIn(), exit = shrinkVertically() + fadeOut()) {
                    Column(Modifier.padding(top = 16.dp)) {
                        SliderRow("Depth", texture.depth, 0.0..1.0, "texture-depth") { v -> spec = spec.copy(texture = spec.texture?.copy(depth = v)) }
                        SliderRow("Size", texture.size, WallpaperTexture.SIZE_MIN..WallpaperTexture.SIZE_MAX, "texture-size") { v -> spec = spec.copy(texture = spec.texture?.copy(size = v)) }
                    }
                }
            }
        }
    }
}

/** A slider under the picker, with its [name] at its left. */
@Composable
private fun SliderRow(name: String, value: Double, range: ClosedFloatingPointRange<Double>, tag: String, onChange: (Double) -> Unit) {
    Row(Modifier.padding(top = 4.dp).heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(name, Modifier.width(88.dp), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurface, maxLines = 1)
        Slider(
            value = value.toFloat(),
            onValueChange = { onChange(it.toDouble()) },
            modifier = Modifier.weight(1f).semantics { contentDescription = name }.testTag(tag),
            valueRange = range.start.toFloat()..range.endInclusive.toFloat(),
        )
    }
}

/** The sheet [WallpaperSheet] stands in by itself: whole at once, no handle, and nothing dimmed, so the wallpaper behind it shows as it is. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun PlainSheet(onDismiss: () -> Unit, content: @Composable ColumnScope.() -> Unit) =
    ModalBottomSheet(onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), scrimColor = Color.Transparent, dragHandle = null, content = content)

/**
 * The sheet's image button: a menu of what the colors can lie on, a photo
 * from one of its sources (Choose File, Choose Photo, Camera) or a
 * texture, each in the other's place, and Remove while there is a
 * [photo] or a [texture].
 */
@Composable
private fun ImageMenu(editor: WallpaperEditor, photo: Boolean, texture: Boolean, onTexture: () -> Unit, onRemove: () -> Unit) {
    var open by remember { mutableStateOf(false) }
    val colors = MaterialTheme.colorScheme
    Box {
        SheetButton(R.drawable.wallpaper_ic_photo_library, "Photo or texture", "wallpaper-photo", on = open) { open = true }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, shape = RoundedCornerShape(16.dp)) {
            listOf(WallpaperSource.Files to R.drawable.wallpaper_ic_folder, WallpaperSource.Photos to R.drawable.wallpaper_ic_photo, WallpaperSource.Camera to R.drawable.wallpaper_ic_camera).filter { it.first != WallpaperSource.Camera || OwnWallpaper.host.files != null }.forEach { (source, icon) ->
                DropdownMenuItem(
                    text = { Text(source.title) },
                    leadingIcon = { Icon(painterResource(icon), contentDescription = null) },
                    onClick = { open = false; editor.pick(source) },
                    modifier = Modifier.testTag("photo-${source.name.lowercase()}"),
                )
            }
            DropdownMenuItem(
                text = { Text("Add Texture") },
                leadingIcon = { Icon(painterResource(R.drawable.wallpaper_ic_texture), contentDescription = null) },
                trailingIcon = { if (texture) Icon(painterResource(R.drawable.wallpaper_ic_check), contentDescription = null) },
                onClick = { open = false; onTexture() },
                modifier = Modifier.testTag("photo-texture").semantics { selected = texture },
            )
            if (photo || texture) DropdownMenuItem(
                text = { Text("Remove", color = colors.error) },
                leadingIcon = { Icon(painterResource(R.drawable.wallpaper_ic_delete), contentDescription = null, tint = colors.error) },
                onClick = { open = false; onRemove() },
                modifier = Modifier.testTag("photo-remove"),
            )
        }
    }
}

/**
 * The sheet's Effects menu: a switch for each way the wallpaper moves or
 * is lit, kept as it changes. Tilt-lighting, on by default, has the
 * wallpaper follow the phone's tilt ([WallpaperMotion]); Parallax, on too,
 * has it move with the launcher's pages. The wake and zoom move it anyway.
 */
@Composable
private fun EffectsMenu() {
    val context = androidx.compose.ui.platform.LocalContext.current
    var open by remember { mutableStateOf(false) }
    var motion by remember { mutableStateOf(OwnWallpaper.motion(context)) }
    var parallax by remember { mutableStateOf(OwnWallpaper.parallax(context)) }
    Box {
        SheetButton(R.drawable.wallpaper_ic_effects, "Effects", "wallpaper-effects", on = false) { open = true }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, shape = RoundedCornerShape(16.dp)) {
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
    }
}

/**
 * How the colors lie over the photo: a menu of [BLENDS], the one in use
 * checked. Each blend keeps its own strength while another is tried.
 */
@Composable
private fun BlendMenu(selected: PhotoWash.Blend, onChoose: (PhotoWash.Blend) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        SheetButton(R.drawable.wallpaper_ic_blend, "Blend: ${selected.label}", "wallpaper-blend", on = open) { open = true }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, shape = RoundedCornerShape(16.dp)) {
            BLENDS.forEach { blend ->
                DropdownMenuItem(
                    text = { Text(blend.label) },
                    trailingIcon = { if (blend == selected) Icon(painterResource(R.drawable.wallpaper_ic_check), contentDescription = null) },
                    onClick = { open = false; onChoose(blend) },
                    modifier = Modifier.testTag("wash-${blend.key}").semantics { this.selected = blend == selected },
                )
            }
        }
    }
}

/** The surface the colors light, while there is one: a menu of [WallpaperTexture.Kind], the one in use checked. Another keeps its depth and size. */
@Composable
private fun TextureMenu(selected: WallpaperTexture.Kind, onChoose: (WallpaperTexture.Kind) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        SheetButton(R.drawable.wallpaper_ic_texture, "Texture: ${selected.label}", "wallpaper-texture", on = open) { open = true }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, shape = RoundedCornerShape(16.dp)) {
            WallpaperTexture.Kind.entries.forEach { kind ->
                DropdownMenuItem(
                    text = { Text(kind.label) },
                    trailingIcon = { if (kind == selected) Icon(painterResource(R.drawable.wallpaper_ic_check), contentDescription = null) },
                    onClick = { open = false; onChoose(kind) },
                    modifier = Modifier.testTag("texture-${kind.key}").semantics { this.selected = kind == selected },
                )
            }
        }
    }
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

/**
 * The gradient's type under its preview: a capsule as tall as the hue
 * strip beside it, with a menu of the bottom color's three ways.
 */
@Composable
private fun TypeMenu(selected: Second, modifier: Modifier, onChoose: (Second) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val colors = MaterialTheme.colorScheme
    Box(modifier) {
        Row(
            Modifier.fillMaxSize().clip(CircleShape).background(colors.onSurface.copy(alpha = 0.08f))
                .clickable(role = Role.DropdownList, onClickLabel = "Change the bottom color") { open = true }
                .semantics { contentDescription = "Bottom color: ${selected.label}" }.testTag("color-type")
                .padding(start = 10.dp, end = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(selected.label, Modifier.weight(1f), color = colors.onSurface, fontSize = 13.sp, lineHeight = 16.sp, fontWeight = FontWeight.Medium, maxLines = 1)
            Icon(painterResource(R.drawable.wallpaper_ic_expand), contentDescription = null, tint = colors.onSurfaceVariant, modifier = Modifier.size(18.dp))
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, shape = RoundedCornerShape(16.dp)) {
            Second.entries.forEach { mode ->
                DropdownMenuItem(
                    text = { Text(mode.label) },
                    trailingIcon = { if (mode == selected) Icon(painterResource(R.drawable.wallpaper_ic_check), contentDescription = null) },
                    onClick = { open = false; onChoose(mode) },
                    modifier = Modifier.testTag(mode.tag).semantics { this.selected = mode == selected },
                )
            }
        }
    }
}

/**
 * The wallpaper in the screen's shape, [height] tall, drawn as the
 * wallpaper draws it: the colors, or in [photoMode] [photo] washed with
 * them. Its colors are dots at its top and bottom, the one the picker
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
    photoMode: Boolean,
    onPhoto: () -> Unit,
    onMiddle: () -> Unit,
    onBias: (Double) -> Unit,
    onRemoveMiddle: () -> Unit,
    onChoose: (Boolean) -> Unit,
) {
    val metrics = LocalContext.current.resources.displayMetrics
    val density = LocalDensity.current
    val width = (height * (metrics.widthPixels.toFloat() / metrics.heightPixels.coerceAtLeast(1))).coerceIn(72.dp, 168.dp)
    val wPx = with(density) { width.roundToPx() }
    val hPx = with(density) { height.roundToPx() }
    // A wash keeps the last picture while the next is drawn, so a drag doesn't flash the bare color.
    var last by remember { mutableStateOf<android.graphics.Bitmap?>(null) }
    val picture by produceState(last, spec, wPx, hPx, photo, photoMode) {
        value = withContext(Dispatchers.Default) {
            if (!photoMode) OwnWallpaper.render(spec, wPx, hPx, wPx * metrics.density.toDouble() / metrics.widthPixels.coerceAtLeast(1)) else photo?.let { OwnWallpaper.washed(it, spec, wPx, hPx) }
        }
        last = value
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
        picture?.let { Image(it.asImageBitmap(), contentDescription = null, contentScale = ContentScale.FillBounds, modifier = Modifier.fillMaxSize()) }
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
private fun Dot(color: Oklch, size: Dp, modifier: Modifier = Modifier, letter: String? = null) {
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
private fun Field(pick: Pick, modifier: Modifier, onChange: (Oklch) -> Unit) {
    val shape = RoundedCornerShape(14.dp)
    val picture = remember(pick.h) { OwnWallpaper.p3Bitmap(ColorWallpaper.field(pick.h, FIELD_COLS, FIELD_ROWS), FIELD_COLS, FIELD_ROWS).asImageBitmap() }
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
        Image(picture, contentDescription = null, contentScale = ContentScale.FillBounds, modifier = Modifier.fillMaxSize().clip(shape).border(1.dp, edge(), shape))
    }
}

private const val FIELD_COLS = 96
private const val FIELD_ROWS = 72

/** Every hue at one lightness and chroma, so no hue stands out; the thumb is the color itself. */
@Composable
private fun HueStrip(picker: Picker, onChange: (Double) -> Unit) {
    val hues = remember { (0..36).map { p3Color(Oklch(ColorWallpaper.STRIP_L, ColorWallpaper.STRIP_C, it * 10.0)) } }
    var held by remember { mutableStateOf(false) }
    val inset = THUMB / 2
    Thumbed(
        Modifier.fillMaxWidth().height(THUMB).testTag("color-hue").semantics {
            contentDescription = "Hue"
            progressBarRangeInfo = ProgressBarRangeInfo(picker.hue.toFloat(), 0f..360f)
            setProgress { onChange(it.toDouble().coerceIn(0.0, 360.0)); true }
        },
        x = (picker.hue / 360.0).toFloat(), y = 0.5f, color = picker.pick.color, inset = inset, keep = 0.dp,
        onHeld = { held = it }, held = held,
        onTouch = { x, _ -> onChange(x * 360.0) },
    ) {
        Canvas(Modifier.fillMaxSize().clip(CircleShape).border(1.dp, edge(), CircleShape)) {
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
 * larger while [held], and not drawn unless [shown].
 */
@Composable
private fun Thumbed(
    modifier: Modifier, x: Float, y: Float, color: Oklch, inset: Dp, keep: Dp, held: Boolean,
    onHeld: (Boolean) -> Unit, onTouch: (x: Float, y: Float) -> Unit, shown: Boolean = true, content: @Composable BoxScope.() -> Unit,
) {
    val touch by rememberUpdatedState(onTouch)
    val hold by rememberUpdatedState(onHeld)
    var size by remember { mutableStateOf(IntSize.Zero) }
    val insetPx = with(LocalDensity.current) { inset.toPx() }
    val thumb by animateDpAsState(if (held) THUMB + 10.dp else THUMB, label = "thumb")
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
        if (shown) Dot(color, thumb, Modifier.offset { IntOffset((cx - thumbPx / 2).roundToInt(), (cy - thumbPx / 2).roundToInt()) })
    }
}
