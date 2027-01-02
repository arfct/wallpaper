package com.artifact.wallpaper

import android.content.Context
import android.content.Intent
import android.os.Build
import android.view.RoundedCorner
import android.view.WindowManager
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.drag
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.toggleableState
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.DpRect
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.coerceAtLeast
import androidx.compose.ui.unit.coerceIn
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
import androidx.compose.ui.unit.max
import androidx.compose.ui.unit.min
import androidx.compose.ui.unit.size
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.width
import androidx.compose.ui.util.lerp
import com.artifact.wallpaper.EditorModel.Effect
import com.artifact.wallpaper.EditorModel.Stop
import com.artifact.wallpaper.core.ColorWallpaper
import com.artifact.wallpaper.core.ColorWallpaper.Oklch
import com.artifact.wallpaper.core.ColorWallpaper.Point
import com.artifact.wallpaper.core.PhotoPlace
import com.artifact.wallpaper.core.SliderStops
import com.artifact.wallpaper.core.WallpaperCurve
import com.artifact.wallpaper.core.WallpaperTexture
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.hypot
import kotlin.math.roundToInt

private val BUTTON = 48.dp
private val ROW = 48.dp
private val GAP = 12.dp

/** As wide as Material's switch, and the space before it. */
private val SWITCH = 60.dp

/** An effect's circle, and the space between it and its name. */
private val CIRCLE = 40.dp
private val UNDER = 4.dp

/** How far the sheet under the controls is from the window's edges, on a full preview. */
private val MARGIN = 12.dp

/** How far in from the preview's left the colors' dots are, to their centers. */
private val DOTS = 32.dp

private val BLUE = Color(0xFF0A84FF)

/** A button beside the preview that is on. */
private val LIT = Color(0xFF636366)

/** The display: its size, and its corners' radii from the top left clockwise. */
private data class Display(val size: DpSize, val radii: List<Dp>)

/**
 * Where the editor's parts are in a window [size] with [insets] taken by
 * the system's bars and cutouts, as the iPhone's `EditorLayout` has them. On
 * a phone the preview is at the left and the controls run from its left edge
 * to the buttons' right; in a wider window both are centered.
 *
 * [rows] is how many sliders are over the effects, whose names are [names]
 * tall. [full] has the preview fill the window, under the other parts.
 */
private class EditorLayout(size: DpSize, insets: DpRect, val display: Display, rows: Int, names: Dp, full: Boolean) {
    val preview: DpRect
    val radii: List<Dp>

    /** The wallpaper's size, of which the preview shows the middle. */
    val picture: DpSize
    val buttons: DpOffset
    val controls: DpRect
    val sheet: DpRect

    /** Where the end colors' dots are down the preview, to their centers, where the middle's goes, and the lowest the picker goes. */
    val top: Dp
    val bottom: Dp
    val middles: Pair<Dp, Dp>
    val foot: Dp

    init {
        val wide = size.width >= 600.dp
        val side = (if (size.width < 440.dp) 24.dp else 32.dp).let { max(it, insets.left + 12.dp) }
        val edge = max(24.dp, insets.right + 12.dp)
        val above = max(insets.top + 4.dp, if (size.width >= 440.dp) 32.dp else 24.dp)
        val tall = ROW * rows + GAP * 2 + 1.dp + CIRCLE + UNDER + names
        // On a full preview the controls are inside the sheet, clear of its corners.
        val under = size.height - tall - if (full) max(MARGIN, insets.bottom) + 16.dp else max(24.dp, insets.bottom + 8.dp)
        // Room for the buttons at the right, and as much at the left where the preview is centered.
        val room = if (wide) size.width - (max(side, edge) + BUTTON + 20.dp) * 2 else size.width - side - edge - BUTTON - 16.dp
        val shown = display.size
        val scale = minOf((under - 20.dp - above) / shown.height, room / shown.width).coerceAtLeast(0.05f)
        val drawn = DpSize(shown.width * scale, shown.height * scale)
        preview = if (full) DpRect(DpOffset.Zero, size) else DpRect(DpOffset(if (wide) (size.width - drawn.width) / 2 else side, above), drawn)
        val over = maxOf(preview.width / shown.width, preview.height / shown.height)
        picture = if (full) DpSize(shown.width * over, shown.height * over) else drawn
        radii = display.radii.map { if (full) 0.dp else max(it * scale, 8.dp) }
        val inset = if (preview.height < 300.dp) 24.dp else 44.dp
        // The controls of a wide window are clear of the dots.
        top = if (full) above + 20.dp else inset
        bottom = if (!full) preview.height - inset else if (wide) size.height - max(44.dp, insets.bottom + 24.dp) else under - 48.dp
        middles = if (full) top to bottom else 0.dp to preview.height
        foot = if (full) under - 28.dp else preview.height - 24.dp
        buttons = DpOffset(size.width - edge - BUTTON, above)
        val width = if (wide) min(440.dp, size.width - side * 2) else size.width - if (full) (MARGIN + 20.dp) * 2 else side + edge
        controls = DpRect(DpOffset(if (wide) (size.width - width) / 2 else if (full) MARGIN + 20.dp else side, under), DpSize(width, tall))
        sheet = DpRect(DpOffset(controls.left - 20.dp, under - 16.dp), DpSize(width + 40.dp, tall + 32.dp))
    }
}

/** The display the window is on, which the wallpaper fills. Corners it doesn't give are square. */
@Composable
private fun display(): Display {
    val context = LocalContext.current
    val view = LocalView.current
    // Asked again as the window turns, folds or gets its insets.
    val window = view.rootWindowInsets
    return with(LocalDensity.current) {
        val bounds = context.getSystemService(WindowManager::class.java).maximumWindowMetrics.bounds
        val corners = listOf(RoundedCorner.POSITION_TOP_LEFT, RoundedCorner.POSITION_TOP_RIGHT, RoundedCorner.POSITION_BOTTOM_RIGHT, RoundedCorner.POSITION_BOTTOM_LEFT)
        Display(DpSize(bounds.width().toDp(), bounds.height().toDp()), corners.map { if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) 0.dp else (window?.getRoundedCorner(it)?.radius ?: 0).toDp() })
    }
}

/**
 * The wallpaper drawn small in the display's own shape, with Cancel, Apply,
 * the full preview and More beside it, and the effects under it with a row
 * for the one selected. The preview can fill the window under them instead.
 * [WallpaperEditor.overlay] is over the wallpaper and under the dots, with a
 * button that hides it, and a tap that puts the picker away leaves it alone
 * there.
 *
 * It is up while [WallpaperEditor.start] is set, and covers the window, whose
 * bars should have light symbols. The kept wallpaper stays as it is until
 * Apply. A value is read where it is laid out or drawn, so a drag composes
 * only what shows it.
 */
@Composable
fun WallpaperEditorScreen(editor: WallpaperEditor) {
    val model = editor.model ?: return
    BackHandler { editor.close() }
    // A link or a reset brings another model, and nothing that remembers the one before it stays.
    key(model) { Editor(editor, model) }
}

@Composable
private fun Editor(editor: WallpaperEditor, model: EditorModel) {
    // Its parts have their places on the display, whichever way text runs.
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) { MaterialTheme(darkColorScheme(primary = Color.White, onPrimary = Color.Black, onSurface = Color.White), typography = MaterialTheme.typography) {
        BoxWithConstraints(Modifier.fillMaxSize().background(Color.Black).pointerInput(Unit) {}) {
            val density = LocalDensity.current
            val taken = WindowInsets.systemBars.union(WindowInsets.displayCutout)
            val insets = with(density) { DpRect(taken.getLeft(this, LayoutDirection.Ltr).toDp(), taken.getTop(this).toDp(), taken.getRight(this, LayoutDirection.Ltr).toDp(), taken.getBottom(this).toDp()) }
            val names = with(density) { 14.sp.toDp() }
            // A texture has its size too, a photo its blur, and the colors how they lie over a photo.
            val rows = if (model.selected == Effect.Texture || model.selected == Effect.Photo || model.selected == null && model.has(Effect.Photo)) 2 else 1
            val layout = EditorLayout(DpSize(maxWidth, maxHeight), insets, display(), rows, names, model.full)
            val overlay = editor.overlay?.takeIf { it.fits(layout.display.size) }
            Preview(editor, model, layout, overlay?.takeIf { model.overlaid })
            AnimatedVisibility(model.full, Modifier.at(layout.sheet), enter = fadeIn(), exit = fadeOut()) {
                Box(Modifier.fillMaxSize().clip(RoundedCornerShape(28.dp)).background(Color(0xB31C1C1E)).pointerInput(Unit) {})
            }
            Buttons(editor, model, overlay != null, Modifier.offset(layout.buttons.x, layout.buttons.y))
            Controls(editor, model, Modifier.at(layout.controls))
        }
    } }
}

/** Whether this is a picture of a display [size], which a fold or a turn changes. */
private fun ImageBitmap.fits(size: DpSize): Boolean = abs(width / height.toFloat() / (size.width / size.height) - 1) < 0.02f

/** At [rect] of the window. */
private fun Modifier.at(rect: DpRect) = offset(rect.left, rect.top).size(rect.width, rect.height)

@Composable
private fun Buttons(editor: WallpaperEditor, model: EditorModel, overlay: Boolean, modifier: Modifier) = Column(modifier, verticalArrangement = Arrangement.spacedBy(GAP)) {
    Round(R.drawable.wallpaper_ic_close, "Cancel", "editor-cancel", model.full) { editor.close() }
    Round(R.drawable.wallpaper_ic_check, "Apply", "editor-apply", model.full, BLUE, enabled = (!editor.photoMode || editor.photo != null) && !editor.keeping) { editor.keep(model.look, editor.photoMode) }
    Round(if (model.full) R.drawable.wallpaper_ic_inset else R.drawable.wallpaper_ic_fill, if (model.full) "Inset preview" else "Full screen preview", "editor-full", model.full) { model.full = !model.full }
    if (overlay) Round(R.drawable.wallpaper_ic_apps, if (model.overlaid) "Hide home screen" else "Show home screen", "editor-overlay", model.full, LIT.takeIf { model.overlaid }) { model.overlaid = !model.overlaid }
    val about = OwnWallpaper.host.about
    var open by remember { mutableStateOf(false) }
    var telling by remember { mutableStateOf(false) }
    val context = LocalContext.current
    Box {
        Round(R.drawable.wallpaper_ic_more, "More", "editor-more", model.full) { open = true }
        DropdownMenu(open, { open = false }, shape = RoundedCornerShape(16.dp)) {
            MotionItems()
            SaveItem()
            if (OwnWallpaper.host.links) DropdownMenuItem({ Text(if (model.leavesPhotoOut) "Share link without image" else "Share link") }, { open = false; share(context, model.link.write()) }, Modifier.testTag("editor-link"))
            DropdownMenuItem({ Text("Reset wallpaper") }, { open = false; editor.reset() }, Modifier.testTag("editor-reset"))
            if (about != null) DropdownMenuItem({ Text("About") }, { open = false; telling = true }, Modifier.testTag("editor-about"))
        }
        if (telling) about?.invoke { telling = false }
    }
}

/** A switch for saving what Apply keeps to the phone's photos. */
@Composable
private fun SaveItem() {
    val context = LocalContext.current
    var saves by remember { mutableStateOf(OwnWallpaper.savesToPhotos(context)) }
    DropdownMenuItem(
        text = { Text("Save to Photos on Apply") },
        trailingIcon = { Switch(checked = saves, onCheckedChange = null) },
        onClick = { saves = !saves; OwnWallpaper.setSavesToPhotos(context, saves) },
        modifier = Modifier.testTag("editor-saves").semantics { role = Role.Switch; toggleableState = ToggleableState(saves) },
    )
}

private fun share(context: Context, link: String) =
    context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, link), null))

/** One of the round buttons beside the preview, or [over] it. */
@Composable
private fun Round(icon: Int, label: String, tag: String, over: Boolean, fill: Color? = null, enabled: Boolean = true, onClick: () -> Unit) = Box(
    Modifier.size(BUTTON).alpha(if (enabled) 1f else 0.5f).clip(CircleShape).background(fill ?: if (over) Color(0x99262628) else Color(0xFF262628))
        .clickable(enabled, role = Role.Button, onClick = onClick).testTag(tag),
    contentAlignment = Alignment.Center,
) { Icon(painterResource(icon), contentDescription = label, tint = Color.White, modifier = Modifier.size(22.dp)) }

// The controls

/** The effects, and over them the row for the one selected: its kind, how much of it, and its switch. What is off is dimmed, all but the switch. */
@Composable
private fun Controls(editor: WallpaperEditor, model: EditorModel, modifier: Modifier) = Column(modifier) {
    when (model.selected) {
        null -> {
            Setting({ KindMenu("Gradient", "editor-gradient", Second.entries, model.second, { it.label }, { it.tag }, inset = 0.dp) { model.second = it } }, { Spacer(it) }) {
                Plain(R.drawable.wallpaper_ic_swap, "Swap colors", "color-swap", enabled = model.second != Second.Solid) { model.swap() }
                Plain(R.drawable.wallpaper_ic_random, "Random Colors", "color-random") { model.randomize() }
            }
            // A blend kept from before it left the menu is still there for its own wallpaper.
            if (model.has(Effect.Photo)) Setting({ KindMenu("Blend", "wallpaper-blend", if (model.blend in BLENDS) BLENDS else BLENDS + model.blend, model.blend, { it.label }, { "wash-${it.key}" }, inset = 0.dp) { model.blend = it } },
                { AmountSlider("Photo strength", { model.strength }, SliderStops.AMOUNT, "wash-amount", it) { p -> model.strength = p } }) { Spacer(Modifier.size(48.dp)) }
        }
        Effect.Photo -> {
            Row(Modifier.fillMaxWidth().height(ROW), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                BoxWithConstraints(Modifier.weight(1f)) {
                    // Three with their pictures don't fit on a narrow phone. Larger type can still run past the end, so they scroll.
                    val pictures = maxWidth >= 300.dp
                    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        photoSources().forEach { (source, icon) -> Choice(icon.takeIf { pictures }, source.name, source.title, "photo-${source.name.lowercase()}") { editor.pick(source) } }
                    }
                }
                Toggle(model, Effect.Photo)
            }
            // Only a texture blurs the photo.
            val textured = model.has(Effect.Texture) && model.has(Effect.Photo)
            Setting({ Name("Blur", textured) }, { AmountSlider("Image blur", { model.blur }, SliderStops.BLUR, "photo-blur", it, enabled = textured) { p -> model.blur = p } }) { Spacer(Modifier.width(SWITCH)) }
        }
        Effect.Texture -> {
            val on = model.has(Effect.Texture)
            Setting({ KindMenu("Texture", "wallpaper-texture", WallpaperTexture.Kind.entries, model.texture, { it.label }, { "texture-${it.key}" }, inset = 0.dp, enabled = on) { model.texture = it } },
                { AmountSlider("Texture depth", { model.depth }, SliderStops.AMOUNT, "texture-depth", it, enabled = on) { p -> model.depth = p } }) { Toggle(model, Effect.Texture) }
            Setting({ Name("Size", on) }, { AmountSlider("Texture size", { model.size }, SliderStops.SIZE, "texture-size", it, enabled = on) { p -> model.size = p } }) { Spacer(Modifier.width(SWITCH)) }
        }
        Effect.Curve -> {
            val on = model.has(Effect.Curve)
            Setting({ KindMenu("Curve", "wallpaper-curve", WallpaperCurve.Axis.entries, model.axis, { it.label }, { "curve-${it.key}" }, inset = 0.dp, enabled = on) { model.axis = it } },
                { AmountSlider("Curve amount", { model.bend }, SliderStops.CURVE, "curve-amount", it, enabled = on, says = ::saysCurve) { p -> model.bend = p } }) { Toggle(model, Effect.Curve) }
        }
        Effect.Highlight -> {
            val on = model.has(Effect.Highlight)
            Setting({ Name("Highlight", on) }, { AmountSlider("Highlight strength", { model.reflect }, SliderStops.AMOUNT, "highlight-amount", it, enabled = on) { p -> model.reflect = p } }) { Toggle(model, Effect.Highlight) }
        }
    }
    Spacer(Modifier.height(GAP))
    HorizontalDivider(color = Color.White.copy(alpha = 0.25f))
    Spacer(Modifier.height(GAP))
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        EffectButton("Color", R.drawable.wallpaper_ic_palette, "effect-color", model.selected == null, null) { model.select(null) }
        Effect.entries.forEach { effect ->
            Box {
                var open by remember { mutableStateOf(false) }
                val on = model.has(effect)
                EffectButton(effect.title, effect.icon, effect.tag, model.selected == effect, on, enabled = effect != Effect.Highlight || model.lights) {
                    // There is no photo until one is chosen. One turned off comes back.
                    if (effect == Effect.Photo && !model.holdsPhoto) open = true else model.select(effect)
                }
                if (effect == Effect.Photo) DropdownMenu(open, { open = false }, shape = RoundedCornerShape(16.dp)) { PhotoSources(editor) { open = false } }
            }
        }
    }
}

/** A row: what is set, its slider, and the buttons at its end. */
@Composable
private fun Setting(title: @Composable () -> Unit, slider: @Composable (Modifier) -> Unit, end: @Composable () -> Unit) = Row(Modifier.fillMaxWidth().height(ROW), verticalAlignment = Alignment.CenterVertically) {
    Box(Modifier.width(104.dp), contentAlignment = Alignment.CenterStart) { title() }
    slider(Modifier.weight(1f))
    end()
}

@Composable
private fun Name(name: String, enabled: Boolean = true) = Text(name, Modifier.alpha(if (enabled) 1f else 0.38f), style = MaterialTheme.typography.bodyLarge, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)

@Composable
private fun Toggle(model: EditorModel, effect: Effect) = Switch(model.has(effect), { model.turn(effect, it) }, Modifier.width(SWITCH).padding(start = 8.dp).semantics { contentDescription = effect.title }.testTag("effect-switch"))

/** A button with its name beside its picture. A screen reader says [says]. */
@Composable
private fun Choice(icon: Int?, name: String, says: String, tag: String, onClick: () -> Unit) = Row(
    Modifier.height(ROW).clickable(remember { MutableInteractionSource() }, indication = null, role = Role.Button, onClick = onClick).semantics { contentDescription = says }.testTag(tag).padding(vertical = 6.dp)
        .background(Color.White.copy(alpha = 0.22f), CircleShape).padding(horizontal = 12.dp),
    horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
) {
    if (icon != null) Icon(painterResource(icon), contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
    Text(name, Modifier.clearAndSetSemantics {}, color = Color.White, fontSize = 14.sp, maxLines = 1)
}

@Composable
private fun Plain(icon: Int, label: String, tag: String, enabled: Boolean = true, onClick: () -> Unit) = Box(
    Modifier.size(48.dp).alpha(if (enabled) 1f else 0.38f).clip(CircleShape).clickable(enabled, role = Role.Button, onClick = onClick).testTag(tag),
    contentAlignment = Alignment.Center,
) { Icon(painterResource(icon), contentDescription = label, tint = Color.White, modifier = Modifier.size(24.dp)) }

/** An effect, dimmed while the wallpaper doesn't have it. [on] is null for the colors, which there always are. */
@Composable
private fun EffectButton(name: String, icon: Int, tag: String, selected: Boolean, on: Boolean?, enabled: Boolean = true, onClick: () -> Unit) {
    val dim = if (on == false && !selected) 0.6f else 1f
    Column(
        Modifier.width(52.dp).alpha(if (enabled) 1f else 0.5f)
            .selectable(selected, remember { MutableInteractionSource() }, indication = null, enabled = enabled, role = Role.Tab, onClick = onClick)
            .semantics { contentDescription = name; if (on != null) stateDescription = if (on) "On" else "Off" }.testTag(tag),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(Modifier.size(CIRCLE).background(Color.White.copy(alpha = if (selected) 0.85f else if (on == false) 0.1f else 0.22f), CircleShape), contentAlignment = Alignment.Center) {
            Icon(painterResource(icon), contentDescription = null, tint = if (selected) Color.Black.copy(alpha = 0.85f) else Color.White.copy(alpha = dim), modifier = Modifier.size(22.dp))
        }
        Spacer(Modifier.height(UNDER))
        Text(name, Modifier.clearAndSetSemantics {}, color = Color.White.copy(alpha = dim), fontSize = 11.sp, lineHeight = 14.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, softWrap = false)
    }
}

// The preview

/** The wallpaper, [overlay] on it, and what changes it by touch: the colors' dots and their picker, or [PreviewTouch] for the effect selected. */
@Composable
private fun Preview(editor: WallpaperEditor, model: EditorModel, layout: EditorLayout, overlay: ImageBitmap?) {
    val density = LocalDensity.current
    val size = layout.preview.size
    val picture = with(density) { IntSize(layout.picture.width.roundToPx().coerceAtLeast(1), layout.picture.height.roundToPx().coerceAtLeast(1)) }
    LivePicture(model.picture) {
        val photo = editor.photo
        if (editor.photoMode && photo == null) null
        else Look(model.look, photo.takeIf { editor.photoMode }, model.place, picture.width, picture.height, picture.width / layout.display.size.width.value.toDouble())
    }
    // It goes from where it was to where it is by being drawn there, so nothing is laid out or drawn again on the way.
    val from = remember { arrayOf(layout.preview) }
    val moved = remember { Animatable(1f) }
    val was = remember(layout.preview) { from[0].also { from[0] = layout.preview } }
    LaunchedEffect(layout.preview) { if (was != layout.preview) { moved.snapTo(0f); moved.animateTo(1f, spring(stiffness = 500f)) } }
    val shape = layout.radii.let { RoundedCornerShape(it[0], it[1], it[2], it[3]) }
    Box(
        Modifier.at(layout.preview).graphicsLayer {
            val left = 1 - moved.value
            if (left == 0f) return@graphicsLayer
            transformOrigin = TransformOrigin(0f, 0f)
            scaleX = lerp(1f, was.width / layout.preview.width, left); scaleY = lerp(1f, was.height / layout.preview.height, left)
            translationX = (was.left - layout.preview.left).toPx() * left; translationY = (was.top - layout.preview.top).toPx() * left
        }.clip(shape).border(1.dp, Color.White.copy(alpha = 0.18f), shape).testTag("editor-preview"),
    ) {
        Canvas(Modifier.fillMaxSize()) {
            val image = model.picture.value ?: return@Canvas
            // One from before the window turned covers the new shape until the next is drawn. A rough one is off by less than a pixel of its own, and fills it.
            val across = picture.width / image.width.toFloat()
            val down = picture.height / image.height.toFloat()
            val turned = abs(across / down - 1) > 0.05f
            val drawn = if (turned) maxOf(across, down).let { IntSize((image.width * it).roundToInt(), (image.height * it).roundToInt()) } else picture
            drawImage(image, dstOffset = IntOffset(((this.size.width - drawn.width) / 2).roundToInt(), ((this.size.height - drawn.height) / 2).roundToInt()), dstSize = drawn, filterQuality = FilterQuality.Medium)
        }
        if (overlay != null) Canvas(Modifier.fillMaxSize().testTag("editor-overlaid")) {
            drawImage(overlay, dstOffset = IntOffset(((this.size.width - picture.width) / 2).roundToInt(), ((this.size.height - picture.height) / 2).roundToInt()), dstSize = picture, filterQuality = FilterQuality.Medium)
        }
        val selected = model.selected
        if (selected != null) { if (model.has(selected)) PreviewTouch(model, selected, picture) }
        else {
            Dots(model, layout, shown = overlay == null || model.picking)
            AnimatedVisibility(model.picking, enter = fadeIn(), exit = fadeOut()) { Panel(model, layout, size) }
        }
    }
}

/** The picker, on something pale, beside the dot of the color it moves. */
@Composable
private fun Panel(model: EditorModel, layout: EditorLayout, size: DpSize) {
    val width = min(216.dp, size.width - 58.dp - 11.dp).coerceAtLeast(80.dp)
    val height = min(216.dp, layout.foot - 12.dp).coerceAtLeast(80.dp)
    val dot = when (model.stop) {
        Stop.Top -> if (model.second == Second.Auto) size.height / 2 else layout.top
        Stop.Middle -> layout.middles.first + (layout.middles.second - layout.middles.first) * remember { derivedStateOf { model.spec.bias } }.value.toFloat()
        Stop.Bottom -> layout.bottom
    }
    val y by animateDpAsState((dot - height / 2).coerceIn(12.dp, (layout.foot - height).coerceAtLeast(12.dp)), label = "picker")
    Column(
        Modifier.offset { IntOffset(58.dp.roundToPx(), y.roundToPx()) }.size(width, height)
            .shadow(12.dp, RoundedCornerShape(18.dp)).background(Color(0xD9F2F2F2), RoundedCornerShape(18.dp)).pointerInput(Unit) {}.padding(8.dp).testTag("editor-picker"),
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Field(model.picker.pick, Modifier.weight(1f).fillMaxWidth()) { color -> model.picker.pick.h.let { model.move(Picker(it, ColorWallpaper.pick(color, it))) } }
        HueStrip(model.picker) { hue ->
            val pick = model.picker.pick
            val at = ColorWallpaper.hsv(pick.color, pick.h)
            model.move(Picker(hue, ColorWallpaper.pick(ColorWallpaper.okhsv(hue, at.s, at.v), hue)))
        }
    }
}

/** The colors' dots, while [shown]. A tap beside them puts the picker away or brings it back, and one on a dot brings it. */
@Composable
private fun Dots(model: EditorModel, layout: EditorLayout, shown: Boolean) = Box(Modifier.fillMaxSize()) {
    Box(
        Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, indication = null, role = Role.Button) { model.picking = !model.picking }
            .semantics { contentDescription = if (model.picking) "Hide color picker" else "Show color picker" }.testTag("editor-picking"),
    )
    if (!shown) return@Box
    val mode = model.second
    if (mode == Second.Auto) EndDot(model, Stop.Top, "Color", model.spec.first, null, layout.preview.height / 2)
    else {
        EndDot(model, Stop.Top, "Top color", model.spec.first, null, layout.top)
        EndDot(model, Stop.Bottom, "Bottom color", model.spec.below, mode.letter, layout.bottom)
    }
    if (mode == Second.Custom) MiddleDot(model, layout)
}

@Composable
private fun EndDot(model: EditorModel, stop: Stop, name: String, color: Oklch, letter: String?, down: Dp) {
    val size by animateDpAsState(if (model.stop == stop) 30.dp else 22.dp, label = "dot")
    Box(
        Modifier.offset(DOTS - 24.dp, down - 24.dp).size(48.dp)
            .selectable(model.stop == stop, remember { MutableInteractionSource() }, indication = null, role = Role.RadioButton) { model.choose(stop); model.picking = true }
            .semantics { contentDescription = name }.testTag("color-${stop.name.lowercase()}"),
        contentAlignment = Alignment.Center,
    ) { Dot(color, size, letter = letter) }
}

/** The middle color's dot: a tap chooses it, a drag up or down moves where the gradient passes through it, and a swipe sideways takes it off. */
@Composable
private fun MiddleDot(model: EditorModel, layout: EditorLayout) {
    val has = model.spec.middle != null
    val size by animateDpAsState(if (model.stop == Stop.Middle) 30.dp else if (has) 22.dp else 18.dp, label = "middle")
    var slide by remember { mutableStateOf(0f) }
    val (from, to) = layout.middles
    val lengthPx = with(LocalDensity.current) { (to - from).toPx() }
    Box(
        Modifier.offset {
            IntOffset(((DOTS - 24.dp).toPx() + slide).roundToInt(), (from.toPx() + model.spec.bias * lengthPx - 24.dp.toPx()).roundToInt())
        }.size(48.dp).graphicsLayer { alpha = 1 - (abs(slide) / 80.dp.toPx()).coerceAtMost(0.6f) }
            .pointerInput(lengthPx) {
                awaitEachGesture {
                    val down = awaitFirstDown()
                    down.consume()
                    var at = model.spec.bias
                    if (model.stop != Stop.Middle) model.choose(Stop.Middle)
                    var sideways: Boolean? = null
                    var travel = Offset.Zero
                    try {
                        val ended = drag(down.id) { change ->
                            val d = change.positionChange()
                            travel += d
                            if (sideways == null && travel.getDistance() > viewConfiguration.touchSlop) sideways = abs(travel.x) > abs(travel.y)
                            when (sideways) {
                                true -> slide += d.x
                                false -> {
                                    at = (at + d.y / lengthPx).coerceIn(ColorWallpaper.BIAS_MIN, ColorWallpaper.BIAS_MAX)
                                    model.bias((at * 100).roundToInt())
                                }
                                null -> {}
                            }
                            change.consume()
                        }
                        if (ended && sideways == true && abs(slide) > 40.dp.toPx()) model.removeMiddle()
                        if (ended && sideways == null) model.picking = true
                    } finally { slide = 0f }
                }
            }
            .semantics {
                contentDescription = if (has) "Middle color" else "Add a middle color"
                stateDescription = "${(model.spec.bias * 100).roundToInt()}% down"
                onClick { model.choose(Stop.Middle); model.picking = true; true }
                if (has) customActions = listOf(CustomAccessibilityAction("Remove middle color") { model.removeMiddle(); true })
            }.testTag("color-mid"),
        contentAlignment = Alignment.Center,
    ) { Dot(model.middleColor, size, letter = if (has) null else "+") }
}

/** What a drag or pinch began from. */
private class Start(model: EditorModel, val at: Offset, val far: Float = 0f, val way: Double = 0.0, val sideways: Boolean = false) {
    val texture = model.size
    val bend = model.bend
    val place: PhotoPlace = model.place
}

/**
 * Changes the effect selected with a finger or two on the preview: a
 * texture's size, a curve's bend, where the light is, and the photo's place,
 * size and turn. [picture] is the wallpaper's size, of which the preview shows the middle.
 */
@Composable
private fun PreviewTouch(model: EditorModel, effect: Effect, picture: IntSize) {
    val large by rememberUpdatedState(picture)
    fun light(x: Double, y: Double): Boolean { model.lamp = Point(model.lamp.x + x, model.lamp.y + y); return true }
    fun photo(x: Double, y: Double, times: Double = 1.0, by: Double = 0.0): Boolean { model.movePhoto(model.place, x * picture.width, y * picture.height, times, by, 0.0, 0.0, picture.width.toDouble(), picture.height.toDouble()); return true }
    fun moves(move: (Double, Double) -> Boolean) = listOf("Move left" to (-0.1 to 0.0), "Move right" to (0.1 to 0.0), "Move up" to (0.0 to -0.1), "Move down" to (0.0 to 0.1)).map { (name, by) -> CustomAccessibilityAction(name) { move(by.first, by.second) } }
    fun says(x: Double, y: Double) = "${(x * 100).roundToInt()}% across, ${(y * 100).roundToInt()}% down"
    Box(
        Modifier.fillMaxSize().testTag("editor-touch").semantics {
            when (effect) {
                // These have sliders.
                Effect.Texture, Effect.Curve -> contentDescription = "Preview"
                Effect.Highlight -> { contentDescription = "Light"; stateDescription = says(model.lamp.x, model.lamp.y); customActions = moves { x, y -> light(x, y) } }
                Effect.Photo -> {
                    contentDescription = "Photo position"
                    stateDescription = "${says(model.place.x, model.place.y)}, ${(model.place.zoom * 100).roundToInt()}% size" + model.place.turn.roundToInt().let { if (it == 0) "" else ", turned $it°" }
                    customActions = moves { x, y -> photo(x, y) } + CustomAccessibilityAction("Larger") { photo(0.0, 0.0, 1.1) } + CustomAccessibilityAction("Smaller") { photo(0.0, 0.0, 1 / 1.1) } +
                        CustomAccessibilityAction("Turn left") { photo(0.0, 0.0, by = -15.0) } + CustomAccessibilityAction("Turn right") { photo(0.0, 0.0, by = 15.0) }
                }
            }
        }.pointerInput(effect) {
            val middle = Offset(size.width / 2f, size.height / 2f)
            fun shine(at: Offset) { model.lamp = Point(0.5 + (at.x - middle.x) / large.width.toDouble(), 0.5 + (at.y - middle.y) / large.height.toDouble()) }
            // It grows from the middle, so away from there is larger.
            fun far(at: Offset) = (at - middle).getDistance().coerceAtLeast(40.dp.toPx())
            val pinches = effect == Effect.Texture || effect == Effect.Photo
            awaitEachGesture {
                val down = awaitFirstDown()
                var origin = down.position
                var slop = 6.dp.toPx()
                var drag: Start? = null
                var pinch: Start? = null
                if (effect == Effect.Highlight) shine(origin)
                while (true) {
                    val event = awaitPointerEvent()
                    val fingers = event.changes.filter { it.pressed }
                    if (fingers.isEmpty()) break
                    if (pinches && fingers.size >= 2) {
                        val (a, b) = fingers
                        val apart = hypot(a.position.x - b.position.x, a.position.y - b.position.y).coerceAtLeast(1f)
                        val at = (a.position + b.position) / 2f
                        val way = Math.toDegrees(atan2(b.position.y - a.position.y, b.position.x - a.position.x).toDouble())
                        drag = null
                        val start = pinch ?: Start(model, at, apart, way).also { pinch = it }
                        val times = apart / start.far.toDouble()
                        if (effect == Effect.Texture) model.size = (start.texture * times).roundToInt()
                        else (at - start.at).let { model.movePhoto(start.place, it.x.toDouble(), it.y.toDouble(), times, way - start.way, (start.at.x - middle.x).toDouble(), (start.at.y - middle.y).toDouble(), large.width.toDouble(), large.height.toDouble()) }
                    } else {
                        val at = fingers[0].position
                        // The drag begins again from where a pinch leaves off.
                        if (pinch != null) { pinch = null; origin = at; slop = 0f }
                        if (effect == Effect.Highlight) shine(at)
                        else {
                            val travel = at - origin
                            if (drag == null && travel.getDistance() >= slop) {
                                val sideways = abs(travel.x) > abs(travel.y)
                                val way = if (sideways) WallpaperCurve.Axis.Horizontal else WallpaperCurve.Axis.Vertical
                                // Another way of bending starts from flat. A ball and a pillow bend both ways, so stay as they are.
                                if (effect == Effect.Curve && model.axis != way && (model.axis == WallpaperCurve.Axis.Vertical || model.axis == WallpaperCurve.Axis.Horizontal)) { model.bend = 0; model.axis = way }
                                drag = Start(model, at, sideways = sideways)
                            }
                            val start = drag
                            if (start != null) {
                                val by = at - start.at
                                when (effect) {
                                    Effect.Texture -> model.size = (start.texture * far(at) / far(start.at)).roundToInt()
                                    Effect.Curve -> model.bend = start.bend + ((if (start.sideways) by.x / size.width else -by.y / size.height) * 200).roundToInt()
                                    else -> model.movePhoto(start.place, by.x.toDouble(), by.y.toDouble(), 1.0, 0.0, 0.0, 0.0, large.width.toDouble(), large.height.toDouble())
                                }
                            }
                        }
                    }
                    event.changes.forEach { it.consume() }
                }
            }
        },
    ) {
        if (effect == Effect.Highlight) BoxWithConstraints(Modifier.fillMaxSize()) {
            // Where the light is, or the edge it is past.
            Box(
                Modifier.offset {
                    val x = (constraints.maxWidth / 2 + (model.lamp.x - 0.5) * large.width).coerceIn(0.0, constraints.maxWidth.toDouble())
                    val y = (constraints.maxHeight / 2 + (model.lamp.y - 0.5) * large.height).coerceIn(0.0, constraints.maxHeight.toDouble())
                    IntOffset((x - 16.dp.toPx()).roundToInt(), (y - 16.dp.toPx()).roundToInt())
                }.size(32.dp).background(Color.White, CircleShape).border(0.5.dp, Color.Black.copy(alpha = 0.3f), CircleShape),
                contentAlignment = Alignment.Center,
            ) { Icon(painterResource(R.drawable.wallpaper_ic_light), contentDescription = null, tint = Color.Black, modifier = Modifier.size(18.dp)) }
        }
    }
}
