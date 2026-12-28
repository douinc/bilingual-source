package so.dou.bilingual.core

/**
 * A misheard word in the text field that the user is about to write correctly: what the
 * keyboard's "Add to dictionary" button works on.
 */
data class Correction(
    /** The word as it was heard, without the marks around it. */
    val heard: String,
    /** The marks and spaces around it, which stay. */
    val lead: String,
    val tail: String,
    /** The user selected it; otherwise it is the last word before the cursor. */
    val isSelection: Boolean,
) {
    /** All of it, as it stands in the field. */
    val original get() = lead + heard + tail

    /**
     * The line for the dictionary, or null if nothing was corrected. A particle on both sides
     * ("쿠버네티스를", "Kubernetes를") is left out: the dictionary keeps it by itself.
     */
    fun entry(written: String): LexiconEntry? {
        val right = written.trim()
        if (right.isEmpty() || right == heard) return null
        val particle = Lexicon.PARTICLES.firstOrNull { heard.endsWith(it) && right.endsWith(it) }
        if (particle != null && heard.length > particle.length + 1 && right.length > particle.length) {
            return LexiconEntry(heard.removeSuffix(particle), right.removeSuffix(particle))
        }
        return LexiconEntry(heard, right)
    }

    companion object {
        const val MAX_LENGTH = 40

        /**
         * The selected text, or the word before the cursor. Null where there is no word, more
         * than a line of the dictionary holds, or where words run together without spaces.
         */
        fun of(selected: String?, before: String?): Correction? {
            val isSelection = !selected.isNullOrEmpty()
            val text =
                if (isSelection) selected.orEmpty()
                else {
                    val all = before.orEmpty()
                    val end = all.indexOfLast(::isWordPart)
                    if (end < 0) return null
                    all.substring(all.substring(0, end).indexOfLast(Char::isWhitespace) + 1)
                }
            val first = text.indexOfFirst(::isWordPart)
            if (first < 0 || text.any { it == '\n' || it == '\r' }) return null
            val last = text.indexOfLast(::isWordPart)
            val heard = text.substring(first, last + 1)
            if (heard.length > MAX_LENGTH || heard.split(' ').count { it.isNotEmpty() } > EmojiCatalog.MAX_WORDS) return null
            if (!isSelection && heard.any { it.isCJK }) return null
            return Correction(heard, text.substring(0, first), text.substring(last + 1), isSelection)
        }

        /** Letters, digits, and the accents some languages write as characters of their own. */
        private fun isWordPart(char: Char) =
            char.isLetterOrDigit() || char in "+#" || Character.getType(char) == Character.NON_SPACING_MARK.toInt()
    }
}
