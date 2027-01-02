package com.artifact.wallpaper.core

import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.pow

/**
 * How the wallpaper moves: where its gradient's center
 * and brightness stand, or its picture's scale and place, for the moment
 * of a wake, Android's zoom and the phone's tilt.
 *
 * - A wake slides it up and brings it to full brightness over [WAKE_MS].
 * - Android's zoom (the shade or an app opening) dims it and sinks it.
 * - Tilt, with Tilt-lighting on, moves the gradient's center toward
 *   the side tipped down and brightens it as the top tips toward the
 *   person, its top color reaching further down; a picture shifts
 *   against the tilt, its parallax.
 * - A swipe between Home's pages, with Parallax on, moves it the way the
 *   pages go and less far ([turn]): a gradient by its center, a picture
 *   by its place ([place]). On Home itself it stands where it was set.
 *
 * A gradient's colors never move: its center and brightness do, so its
 * noise stays where it is and nothing shimmers.
 */
object WallpaperMotion {
    const val WAKE_MS = 900L

    /** How far a picture is scaled up, with Tilt-lighting on, to have room to shift. */
    const val TILT_ROOM = 0.05

    /** How many pages to either side of Home Android's wallpaper offset has room for. */
    const val PAGES = 5

    /** The offset's step from one page to the next, of its 0 to 1. */
    const val PAGE_STEP = 1.0 / (2 * PAGES)

    /** Android's wallpaper offset for [page] pages to the right of Home (negative: left), Home in the middle. */
    fun offset(page: Double): Double = (0.5 + page * PAGE_STEP).coerceIn(0.0, 1.0)

    /** The pages from the middle that [offset] says, at [step] a page; 0 from a window that has set no step. */
    fun page(offset: Double, step: Double): Double = if (step <= 0.0 || step > 1.0) 0.0 else (offset - 0.5) / step

    /** How far the wallpaper has turned with [page] pages from Home, -1 to 1: half way on the first, and less with each one after. */
    fun turn(page: Double): Double = page / (1.0 + abs(page))

    /** How far a whole [turn] moves the gradient's center, in screen widths. */
    const val TURN_CENTER = 0.8

    /** How far a whole [turn] moves a picture, in screen widths: at least, scaled up for it, and at most, where the picture is wide enough. */
    const val TURN_LEAST = 0.06
    const val TURN_MOST = 0.12

    /** Where a picture is drawn: its [scale] from its own pixels, and its left and top on the screen. */
    data class Place(val scale: Double, val x: Double, val y: Double)

    /**
     * Where a picture [pictureW] by [pictureH] lies on a screen [w] by [h]
     * in [pose], turned [turn] with the pages, or null with Parallax off.
     * It covers the screen; with Parallax on it is also wide enough to turn
     * [TURN_LEAST] either way, so a picture wider than the screen is not
     * scaled up for it.
     */
    fun place(pose: Pose, turn: Double?, w: Double, h: Double, pictureW: Double, pictureH: Double): Place {
        var scale = max(w / pictureW, h / pictureH) * pose.scale
        if (turn != null) scale = max(scale, w * (pose.scale + 2 * TURN_LEAST) / pictureW)
        // What the pose's own scale makes room for is the tilt's.
        val spare = (pictureW * scale / w - pose.scale) / 2
        val dx = pose.dx - if (turn != null) turn * spare.coerceIn(TURN_LEAST, TURN_MOST) else 0.0
        return Place(scale, (w - pictureW * scale) / 2 + dx * w, (h - pictureH * scale) / 2 + pose.dy * h)
    }

    /** A picture made ready to slide: [scale] from its own pixels, cut to [width] by [height] around its middle. */
    data class Fit(val scale: Double, val width: Int, val height: Int)

    /**
     * How to scale and cut a picture [pictureW] by [pictureH] once, for a
     * screen [w] by [h], so that [place] then draws it pixel for pixel
     * while nothing but the pages and the tilt move it: a swipe slides it
     * and scales nothing. It keeps the width [TURN_MOST] can show and no
     * more; [turning] is Parallax, [tilting] Tilt-lighting. A picture put
     * near a side by its [at] has less to turn to there, and one with none
     * is [TURN_LEAST] further in than it was put.
     */
    fun fit(turning: Boolean, tilting: Boolean, w: Double, h: Double, pictureW: Double, pictureH: Double, at: PhotoPlace = PhotoPlace()): Fit {
        val still = pose(1.0, 0.0, 0.0, 0.0, tilting).scale
        val down = h * still
        val whole = at.copy(zoom = 1.0)
        val cover = whole.scale(pictureW, pictureH, w * still, down)
        val scale = max(cover * at.zoom, whole.scale(pictureW, pictureH, w * (still + if (turning) 2 * TURN_LEAST else 0.0), down))
        if (!turning) return Fit(scale, ceil(w * still - 1e-6).toInt(), ceil(down - 1e-6).toInt())
        val put = at.copy(zoom = scale / cover).fitted(pictureW, pictureH, w * still, down)
        // How wide a level strip around its place can be before a corner of it is off the photo, which may be turned.
        val (cos, sin) = at.bearing.let { (c, s) -> abs(c) to abs(s) }
        val sides = if (cos == 0.0) Double.MAX_VALUE else (2 * minOf(put.x, 1 - put.x) * pictureW * scale - sin * down) / cos
        val ends = if (sin == 0.0) Double.MAX_VALUE else (2 * minOf(put.y, 1 - put.y) * pictureH * scale - cos * down) / sin
        val spare = ((minOf(sides, ends) / w - still) / 2).coerceIn(TURN_LEAST, TURN_MOST)
        return Fit(scale, ceil(w * (still + 2 * spare) - 1e-6).toInt(), ceil(down - 1e-6).toInt())
    }

    /**
     * Where the gradient or picture stands. [center] is the gradient
     * circle's middle across, 0.5 the screen's; [shift] moves the gradient
     * toward its bottom color (negative: down the screen); [bright]
     * multiplies its channels. [scale] and [dx], [dy] (of the screen's
     * width and height, positive right and down) are the picture's.
     * [glint] (0 to 1) is the specular highlight's strength, at [glintX],
     * [glintY] (of the screen's width and height).
     */
    data class Pose(
        val center: Double = 0.5,
        val shift: Double = 0.0,
        val bright: Double = 1.0,
        val scale: Double = 1.0,
        val dx: Double = 0.0,
        val dy: Double = 0.0,
        val glint: Double = 0.0,
        val glintX: Double = 0.5,
        val glintY: Double = 0.3,
    )

    /**
     * The tilt, from the way the phone has been held, at which a light
     * above and to the left of the person catches the screen: left side
     * down a little, top toward them. [glint] is strongest there and
     * fades to nothing [GLINT_REACH] away; held still, the tilt returns to 0 and the
     * glint goes, so it shows only as the phone is tipped that way.
     */
    const val GLINT_X = -0.45
    const val GLINT_Y = 0.55
    const val GLINT_REACH = 0.5

    /** The specular highlight at tilt [tx], [ty]: its strength, and where it is as the tilt passes the light. */
    fun glint(tx: Double, ty: Double): Triple<Double, Double, Double> {
        val ex = tx - GLINT_X; val ey = ty - GLINT_Y
        val strength = (1.0 - (ex * ex + ey * ey) / (GLINT_REACH * GLINT_REACH)).coerceAtLeast(0.0).pow(2)
        return Triple(strength, 0.42 - 0.9 * ex, 0.32 + 0.7 * ey)
    }

    /** The wake's progress, 0 to 1, eased: fast at first, settling at the end. */
    fun ease(p: Double): Double = 1.0 - (1.0 - p.coerceIn(0.0, 1.0)).pow(3)

    /**
     * The pose at wake progress [wake] (0 asleep, 1 settled), Android's
     * [zoom] (0 to 1) and tilt [tiltX], [tiltY] (-1 to 1: right side down,
     * top toward the person), with Tilt-lighting [tilting] or not, turned
     * [turn] with Home's pages.
     */
    fun pose(wake: Double, zoom: Double, tiltX: Double, tiltY: Double, tilting: Boolean, turn: Double = 0.0): Pose {
        val e = ease(wake)
        val z = zoom.coerceIn(0.0, 1.0)
        val tx = if (tilting) tiltX.coerceIn(-1.0, 1.0) else 0.0
        val ty = if (tilting) tiltY.coerceIn(-1.0, 1.0) else 0.0
        val bright = ((0.55 + 0.45 * e) * (1.0 - 0.25 * z) * (1.0 + 0.14 * ty)).coerceIn(0.0, 1.14)
        val (g, gx, gy) = glint(tx, ty)
        return Pose(
            center = 0.5 + 0.7 * tx - TURN_CENTER * turn.coerceIn(-1.0, 1.0),
            // Below its place at first, so the wake moves it up.
            shift = -0.22 * (1.0 - e) - 0.05 * z - 0.14 * ty,
            bright = bright,
            scale = 1.0 + 0.08 * (1.0 - e) + 0.04 * z + if (tilting) TILT_ROOM else 0.0,
            dx = -0.02 * tx,
            dy = 0.04 * (1.0 - e) + 0.02 * ty,
            glint = if (tilting) g * e * (1.0 - z) else 0.0,
            glintX = gx,
            glintY = gy,
        )
    }
}
