package so.dou.bilingual.core

/**
 * Builds Hangul syllables from the keys of the two-set (두벌식) layout.
 *
 * It holds the one syllable that is still open. Each key answers with the text that is now
 * finished and the new open syllable; the caller replaces what it showed for the old one.
 */
class HangulComposer {
    /** What a key changed. */
    data class Step(
        /** Text that no later key will change. */
        val committed: String,
        /** The open syllable after this key; empty when there is none. */
        val composing: String,
    )

    private var initial: Char? = null
    private var vowel: Char? = null
    private var final: Char? = null

    val isComposing: Boolean get() = initial != null || vowel != null

    /** The open syllable as it is shown. */
    val composing: String
        get() {
            val vowel = vowel ?: return initial?.toString() ?: ""
            val initial = initial ?: return vowel.toString()
            val i = INITIALS.indexOf(initial)
            val v = VOWELS.indexOf(vowel)
            if (i < 0 || v < 0) return "$initial$vowel"
            val f = final?.let { FINALS.indexOf(it) }?.takeIf { it >= 0 } ?: 0
            return (0xAC00 + (i * 21 + v) * 28 + f).toChar().toString()
        }

    fun reset() {
        initial = null
        vowel = null
        final = null
    }

    /** Types one jamo key. */
    fun input(jamo: Char): Step = if (jamo in VOWELS) inputVowel(jamo) else inputConsonant(jamo)

    /** Takes the last key of the open syllable back. `null` when no syllable is open. */
    fun backspace(): Step? {
        if (!isComposing) return null
        val f = final
        val v = vowel
        when {
            f != null -> final = FINAL_PAIRS.firstOrNull { it.joined == f }?.first
            v != null -> vowel = VOWEL_PAIRS.firstOrNull { it.joined == v }?.first
            else -> initial = null
        }
        return Step("", composing)
    }

    private fun inputConsonant(consonant: Char): Step {
        if (initial != null && vowel != null) {
            val current = final
            if (current != null) {
                val joined = FINAL_PAIRS.firstOrNull { it.first == current && it.second == consonant }?.joined
                if (joined != null) {
                    final = joined
                    return Step("", composing)
                }
            } else if (consonant in FINALS) {
                final = consonant
                return Step("", composing)
            }
        }
        // Nothing to join: the open syllable is finished and the consonant opens the next.
        val done = composing
        reset()
        initial = consonant
        return Step(done, composing)
    }

    private fun inputVowel(key: Char): Step {
        val current = vowel
        if (current == null) {
            // An initial alone takes the vowel; with nothing open the vowel stands alone.
            vowel = key
            return Step("", composing)
        }
        val last = final
        if (last != null) {
            // The final consonant, or the second half of a double one, moves on to open the
            // next syllable: 각 + ㅏ = 가가, 닭 + ㅏ = 달가.
            val pair = FINAL_PAIRS.firstOrNull { it.joined == last }
            final = pair?.first
            val done = composing
            reset()
            initial = pair?.second ?: last
            vowel = key
            return Step(done, composing)
        }
        val joined = VOWEL_PAIRS.firstOrNull { it.first == current && it.second == key }?.joined
        if (joined != null) {
            vowel = joined
            return Step("", composing)
        }
        val done = composing
        reset()
        vowel = key
        return Step(done, composing)
    }

    private data class Pair(val first: Char, val second: Char, val joined: Char)

    companion object {
        fun isJamo(character: Char): Boolean = character in INITIALS || character in VOWELS

        private const val INITIALS = "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"
        private const val VOWELS = "ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ"

        /** Index 0 is "no final consonant". */
        private const val FINALS = " ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ"

        private val VOWEL_PAIRS =
            listOf(
                Pair('ㅗ', 'ㅏ', 'ㅘ'), Pair('ㅗ', 'ㅐ', 'ㅙ'), Pair('ㅗ', 'ㅣ', 'ㅚ'), Pair('ㅜ', 'ㅓ', 'ㅝ'),
                Pair('ㅜ', 'ㅔ', 'ㅞ'), Pair('ㅜ', 'ㅣ', 'ㅟ'), Pair('ㅡ', 'ㅣ', 'ㅢ'),
            )
        private val FINAL_PAIRS =
            listOf(
                Pair('ㄱ', 'ㅅ', 'ㄳ'), Pair('ㄴ', 'ㅈ', 'ㄵ'), Pair('ㄴ', 'ㅎ', 'ㄶ'), Pair('ㄹ', 'ㄱ', 'ㄺ'),
                Pair('ㄹ', 'ㅁ', 'ㄻ'), Pair('ㄹ', 'ㅂ', 'ㄼ'), Pair('ㄹ', 'ㅅ', 'ㄽ'), Pair('ㄹ', 'ㅌ', 'ㄾ'),
                Pair('ㄹ', 'ㅍ', 'ㄿ'), Pair('ㄹ', 'ㅎ', 'ㅀ'), Pair('ㅂ', 'ㅅ', 'ㅄ'),
            )
    }
}
