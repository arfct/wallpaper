package com.artifact.wallpaper

import android.os.Build
import android.view.HapticFeedbackConstants
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.awaitHorizontalTouchSlopOrCancellation
import androidx.compose.foundation.gestures.horizontalDrag
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.artifact.wallpaper.core.SliderStops
import kotlin.math.abs
import kotlin.math.ceil

private val THUMB = 22.dp
private val TRACK = 6.dp

/** How near the thumb a finger takes hold of it where it is. Farther away, the thumb goes to the finger. */
private val GRAB = 24.dp

/** [percent] as it is shown, with a minus as wide as a digit's plus. */
private fun shown(percent: Int): String = if (percent < 0) "\u2212${-percent}%" else "$percent%"

/** A curve's percent in words, since a minus says nothing of which way it bends. */
internal fun saysCurve(percent: Int): String = if (percent == 0) "Flat" else "${abs(percent)}% ${if (percent < 0) "concave" else "convex"}"

/**
 * How much of something there is, called [name], and beside it the value in
 * digits of one width. A finger near one of the [stops], which are marked on
 * the track, goes to it with a tick; a keyboard and a screen reader don't.
 *
 * [percent] is read where the slider is drawn, so a drag composes only the
 * value's text again. [says] is the value as a screen reader has it.
 */
@Composable
internal fun AmountSlider(
    name: String, percent: () -> Int, stops: SliderStops, tag: String,
    modifier: Modifier = Modifier, enabled: Boolean = true, says: (Int) -> String = { "$it%" }, onChange: (Int) -> Unit,
) {
    val value by rememberUpdatedState(percent)
    val change by rememberUpdatedState(onChange)
    val view = LocalView.current
    val focus = remember { MutableInteractionSource() }
    val focused by focus.collectIsFocusedAsState()
    val turned = LocalLayoutDirection.current == LayoutDirection.Rtl
    val fill = MaterialTheme.colorScheme.primary
    val mark = MaterialTheme.colorScheme.onPrimary
    fun step(to: Int): Boolean { change(stops.whole(to.toDouble())); return true }
    Row(modifier.alpha(if (enabled) 1f else 0.38f), verticalAlignment = Alignment.CenterVertically) {
        Canvas(
            Modifier.weight(1f).height(48.dp).testTag(tag)
                .semantics {
                    contentDescription = name
                    stateDescription = says(value())
                    progressBarRangeInfo = ProgressBarRangeInfo(value().toFloat(), stops.from.toFloat()..stops.to.toFloat())
                    if (enabled) setProgress { step(stops.whole(it.toDouble())) } else disabled()
                }
                .onKeyEvent {
                    if (!enabled || it.type != KeyEventType.KeyDown) return@onKeyEvent false
                    when (it.key) {
                        Key.DirectionLeft -> step(value() - if (turned) -1 else 1)
                        Key.DirectionRight -> step(value() + if (turned) -1 else 1)
                        Key.Minus -> step(value() - 1)
                        Key.Plus, Key.Equals -> step(value() + 1)
                        Key.PageDown -> step(value() - 10)
                        Key.PageUp -> step(value() + 10)
                        Key.MoveHome -> step(stops.from)
                        Key.MoveEnd -> step(stops.to)
                        else -> false
                    }
                }
                .focusable(enabled, focus)
                .pointerInput(stops, enabled, turned) {
                    if (!enabled) return@pointerInput
                    val inset = THUMB.toPx() / 2
                    awaitEachGesture {
                        val down = awaitFirstDown()
                        val length = (size.width - 2 * inset).coerceAtLeast(1f)
                        val along = stops.along(value().toDouble()).toFloat()
                        val thumb = inset + (if (turned) 1 - along else along) * length
                        val held = abs(down.position.x - thumb) <= GRAB.toPx()
                        val off = if (held) thumb - down.position.x else 0f
                        fun to(x: Float) {
                            val at = ((x + off - inset) / length).coerceIn(0f, 1f)
                            val was = value()
                            val next = stops.caught((if (turned) 1 - at else at).toDouble())
                            if (next == was) return
                            if (stops.enters(was, next)) view.performHapticFeedback(if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) HapticFeedbackConstants.SEGMENT_TICK else HapticFeedbackConstants.CLOCK_TICK)
                            change(next)
                        }
                        // Only a drag across is the slider's: one down it may be a scroll.
                        val drag = awaitHorizontalTouchSlopOrCancellation(down.id) { it, _ -> it.consume(); to(it.position.x) }
                        if (drag != null) horizontalDrag(drag.id) { it.consume(); to(it.position.x) }
                        else if (!held && currentEvent.changes.all { !it.pressed && !it.isConsumed }) to(down.position.x)
                    }
                },
        ) {
            val inset = THUMB.toPx() / 2
            val track = TRACK.toPx()
            val length = size.width - 2 * inset
            fun at(along: Double) = inset + (if (turned) 1 - along else along).toFloat() * length
            val x = at(stops.along(value().toDouble()))
            val round = CornerRadius(track / 2)
            val start = if (turned) size.width - inset + track / 2 else inset - track / 2
            drawRoundRect(fill.copy(alpha = 0.24f), Offset(inset - track / 2, center.y - track / 2), Size(length + track, track), round)
            drawRoundRect(fill, Offset(minOf(start, x), center.y - track / 2), Size(abs(x - start), track), round)
            for (stop in stops.stops) {
                val s = at(stops.along(stop.toDouble()))
                drawCircle(if (if (turned) s >= x else s <= x) mark.copy(alpha = 0.55f) else fill.copy(alpha = 0.8f), 1.75.dp.toPx(), Offset(s, center.y))
            }
            if (focused) drawCircle(fill, inset + 3.dp.toPx(), Offset(x, center.y), style = Stroke(2.dp.toPx()))
            drawCircle(Color.Black.copy(alpha = 0.2f), inset + 0.5.dp.toPx(), Offset(x, center.y + 0.5.dp.toPx()))
            drawCircle(fill, inset, Offset(x, center.y))
        }
        Value(value, stops)
    }
}

/** The value, as wide as its slider's widest, so nothing moves as it changes. */
@Composable
private fun Value(percent: () -> Int, stops: SliderStops) {
    val style = MaterialTheme.typography.bodyMedium.copy(fontFeatureSettings = "tnum", textAlign = TextAlign.End)
    val measure = rememberTextMeasurer()
    val density = LocalDensity.current
    val width = remember(style, stops, density) { with(density) { ceil(stops.stops.maxOf { measure.measure(shown(it), style, maxLines = 1).size.width } + 1f).toDp() } }
    Text(shown(percent()), Modifier.padding(start = 8.dp).width(width).clearAndSetSemantics {}, color = MaterialTheme.colorScheme.onSurface, style = style, maxLines = 1, softWrap = false)
}
