package so.dou.bilingual.core

import kotlin.math.log10
import kotlin.math.max
import kotlin.math.min

object Audio {
    /** What the speech models take: 16 kHz mono. */
    const val SAMPLE_RATE = 16_000
}

object TextCleanup {
    private val spaces = Regex("\\s+")

    /** Trims the text and collapses runs of spaces; the words are the model's. */
    fun tidy(text: String): String = text.replace(spaces, " ").trim()

    /**
     * Takes off the full stop the text ends with, for chat; an ellipsis, `?` and `!` stay.
     * Before the dictionary, so a spoken "마침표" still writes one.
     */
    fun dropFinalStop(text: String): String {
        if (text.isEmpty() || text.last() !in STOPS) return text
        if (text.length > 1 && text[text.length - 2] in STOPS) return text
        return text.dropLast(1).trimEnd()
    }

    /** The model's text as it is inserted, before the dictionary. */
    fun finish(text: String, fullStop: Boolean): String = tidy(text).let { if (fullStop) it else dropFinalStop(it) }

    private const val STOPS = ".。"
}

object Scripts {
    /** Whether the text has letters that none of `languages` is written with. */
    fun hasOtherScript(text: String, languages: List<Language>): Boolean {
        val accents = languages.any { it.usesAccents }
        val hangul = Language.KOREAN in languages
        return text.any { character ->
            when (character.code) {
                in 0x00C0..0x024F, in 0x1E00..0x1EFF -> !accents // accented Latin
                in 0x1100..0x11FF, in 0x3130..0x318F, in 0xAC00..0xD7AF -> !hangul
                in 0x0370..0x03FF, in 0x1F00..0x1FFF -> Language.GREEK !in languages
                in 0x0400..0x04FF -> true
                in 0x0600..0x06FF, in 0x0750..0x077F, in 0x08A0..0x08FF -> Language.ARABIC !in languages
                in 0x3040..0x30FF, in 0xFF66..0xFF9F -> Language.JAPANESE !in languages
                in 0x3400..0x4DBF, in 0x4E00..0x9FFF -> languages.none { it.usesHan }
                else -> false
            }
        }
    }
}

/**
 * Turns how loud audio buffers are into a 0...1 level for a meter.
 *
 * Microphones hand speech over at very different loudness, so a fixed scale leaves the meter
 * flat on some of them. The level is measured above the room's own noise instead.
 */
class LevelMeter {
    var level = 0f
        private set
    private var floor: Float? = null

    fun add(rms: Float, seconds: Double) {
        // All zeros is a muted microphone, not a quiet room.
        if (rms <= 0f) {
            level *= 0.7f
            return
        }
        val db = 20 * log10(rms)
        // The floor follows a quieter moment at once and creeps up otherwise, so a pause
        // between words sets it and a long sentence does not.
        val known = floor ?: min(db, -40f)
        val floor = min(max(if (db < known) db else known + (1.5 * seconds).toFloat(), -72f), -30f)
        this.floor = floor
        // Speech stands 10 to 30 dB above the room.
        val target = min(max((db - floor - 6) / 22, 0f), 1f)
        level += (target - level) * (if (target > level) 0.75f else 0.35f)
    }

    fun reset() {
        level = 0f
        floor = null
    }
}
