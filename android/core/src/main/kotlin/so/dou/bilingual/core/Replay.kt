package so.dou.bilingual.core

import java.util.Locale
import kotlin.math.ceil

// Mirrors App/Replay.swift.

/**
 * A finished game, played back: what the shared GIF and the picture of it in the app show at
 * any moment. Only times and numbers; `ReplayPainter` draws it.
 */
data class Replay(val game: Game, val labels: Labels) {
    /** How far a game was at a time of its own clock, in seconds. */
    data class Step(val time: Double, val count: Int)

    sealed class Game {
        /** `typed` is the user's own rhythm: how many characters were there after each key. */
        data class Speed(
            val passage: String, val source: String, val speaking: Double, val typing: Double, val typed: List<Step>,
        ) : Game()

        /** `phrases` is what to say for each emoji, `lit` when each one lit up. */
        data class Emoji(val symbols: List<String>, val phrases: List<String>, val lit: List<Double>) : Game()
    }

    /** The words on it, in the user's language. */
    data class Labels(
        val title: String, val verdict: String, val speaking: String = "", val typing: String = "",
        /** "3.5×", or nothing for the emoji. */
        val headline: String = "",
    )

    /** One picture of the GIF: the moment it shows, and for how many hundredths of a second. */
    data class Frame(val moment: Double, val hundredths: Int)

    /** How long the game took. */
    val seconds: Double = when (game) {
        is Game.Speed -> maxOf(game.speaking, game.typing)
        is Game.Emoji -> game.lit.lastOrNull() ?: 0.0
    }
    private val playing = seconds.coerceIn(0.1, LONGEST)

    /** One round of the loop. */
    val length = LEAD + playing + HOLD

    /** The game's own clock at a moment of the loop. */
    fun clock(moment: Double): Double = ((moment - LEAD) / playing).coerceIn(0.0, 1.0) * seconds

    /** How far the result has faded in, 0...1. */
    fun result(moment: Double): Double = ((moment - LEAD - playing) / FADE).coerceIn(0.0, 1.0)

    /** How far emoji `index` has lit up, 0...1. */
    fun glow(index: Int, moment: Double): Double {
        if (game !is Game.Emoji || seconds <= 0) return 0.0
        return ((moment - LEAD - game.lit[index] / seconds * playing) / FADE).coerceIn(0.0, 1.0)
    }

    /**
     * The pictures of the GIF. The result comes first for an instant: apps that show a GIF as a
     * still picture show its first one, and in the loop it only goes on from the last.
     */
    val frames: List<Frame>
        get() {
            val moving = playing + FADE
            val count = ceil(moving / STEP).toInt()
            return listOf(Frame(length, 5), Frame(0.0, (LEAD * 100).toInt())) +
                (1..count).map { Frame(LEAD + minOf(it * STEP, moving), 5) } +
                Frame(length, ((HOLD - FADE) * 100).toInt())
        }

    companion object {
        const val LEAD = 0.4
        const val HOLD = 2.6
        const val FADE = 0.25

        /** A longer game plays faster than it was; its clock still counts the real milliseconds. */
        const val LONGEST = 6.0
        private const val STEP = 0.05

        /** How many characters had been typed at a time of the clock. */
        fun count(steps: List<Step>, time: Double): Int = steps.lastOrNull { it.time <= time }?.count ?: 0

        /** "12.345" */
        fun milliseconds(seconds: Double): String = String.format(Locale.US, "%.3f", seconds)
    }
}

/** When each emoji of a riddle lit up, on a clock that runs only while the user speaks. Times are milliseconds. */
class RiddleClock(lit: List<Double> = emptyList(), private var spent: Double = 0.0) {
    var lit = lit
        private set
    private var began: Long? = null

    fun seconds(now: Long): Double = spent + (began?.let { (now - it) / 1000.0 } ?: 0.0)

    fun start(now: Long) {
        began = began ?: now
    }

    fun stop(now: Long) {
        spent = seconds(now)
        began = null
    }

    /**
     * `count` emoji are lit now. Ones that were heard together are spread over the time since
     * the last, as they were said.
     */
    fun light(count: Int, now: Long) {
        val new = count - lit.size
        if (new <= 0) return
        val from = lit.lastOrNull() ?: 0.0
        val to = seconds(now)
        lit = lit + (1..new).map { from + (to - from) * it / new }
    }
}
