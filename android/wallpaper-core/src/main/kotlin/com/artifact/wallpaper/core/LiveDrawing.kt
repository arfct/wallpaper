package com.artifact.wallpaper.core

import java.util.concurrent.CancellationException
import java.util.concurrent.Executor

/**
 * Draws a look that changes faster than it can be drawn: rough at once, and
 * at every pixel once the changes pause.
 *
 * One rough drawing is under way at a time and one look waits, the newest.
 * A rough drawing under way finishes and is shown, since stopping each for
 * the next would show nothing until the finger stopped. A full drawing is
 * stopped by the next look, and a drawing that comes after a newer one is
 * dropped.
 *
 * [ask], [close] and [show] are on the thread [main] runs on. [rough] and
 * [sharp] are the threads that draw, and [later] runs something there after
 * some milliseconds. A drawing that can't be made is null.
 */
class LiveDrawing<Look : Any, Picture : Any>(
    private val main: Executor,
    private val rough: Executor,
    private val sharp: Executor,
    private val later: (Long, () -> Unit) -> Unit,
    /** Draws a look with so many times fewer pixels each way. */
    private val sketch: (Look, Int) -> Picture?,
    /** Draws a look at every pixel, or throws a [CancellationException] once it is stopped. */
    private val finish: (Look, stopped: () -> Boolean) -> Picture?,
    private val clock: () -> Long = { System.nanoTime() / 1_000_000 },
    private val show: (Picture) -> Unit,
) {
    private class Turn<Look>(val look: Look, val n: Int)

    /** The newest look's number. The full drawing reads it from its own thread. */
    @Volatile private var newest = 0
    private var waiting: Turn<Look>? = null
    private var sketching = false

    /** The number of the look on the screen. */
    private var shown = 0

    /** How many times fewer pixels a rough drawing has each way, as few as keep up. */
    private var coarse = COARSE_FIRST

    fun ask(look: Look) {
        val turn = Turn(look, ++newest)
        waiting = turn
        next()
        later(PAUSE) { if (newest == turn.n) sharpen(turn) }
    }

    /** Stops the full drawing and drops what waits or comes later. */
    fun close() { newest++; waiting = null; shown = newest }

    private fun next() {
        if (sketching) return
        val turn = waiting ?: return
        waiting = null
        sketching = true
        val coarse = coarse
        rough.execute {
            val began = clock()
            val picture = sketch(turn.look, coarse)
            val took = clock() - began
            main.execute {
                sketching = false
                if (took > SLOW) this.coarse = minOf(coarse + 1, COARSE_MOST) else if (took < FAST) this.coarse = maxOf(coarse - 1, 1)
                if (turn.n > shown) put(picture, turn.n)
                next()
            }
        }
    }

    private fun sharpen(turn: Turn<Look>) = sharp.execute {
        val stopped = { newest != turn.n }
        if (stopped()) return@execute
        val picture = try { finish(turn.look, stopped) } catch (_: CancellationException) { null }
        main.execute { if (newest == turn.n) put(picture, turn.n) }
    }

    private fun put(picture: Picture?, n: Int) {
        if (picture == null) return
        shown = n
        show(picture)
    }

    companion object {
        /** How long the changes pause before the look is drawn at every pixel, in milliseconds. */
        const val PAUSE = 150L

        const val COARSE_FIRST = 2
        const val COARSE_MOST = 4

        /** A rough drawing's milliseconds past which the next has fewer pixels, and under which it has more. */
        const val SLOW = 30L
        const val FAST = 8L
    }
}
