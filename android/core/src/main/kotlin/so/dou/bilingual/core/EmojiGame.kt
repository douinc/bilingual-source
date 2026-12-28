package so.dou.bilingual.core

import java.text.Normalizer
import java.time.LocalDate
import java.time.temporal.ChronoUnit

// Mirrors Shared/EmojiGame.swift.

/** The rules of the emoji games and the speed challenge. No views, no storage. */
object EmojiGame {
    private val firstDay = LocalDate.of(2026, 1, 1)

    /** The emoji of a text in order, without variation selectors. */
    fun emoji(text: String): List<String> {
        val found = ArrayList<String>()
        var index = 0
        while (index < text.length) {
            val code = text.codePointAt(index)
            var end = index + Character.charCount(code)
            if (!Lexicon.isEmoji(code) && !(code in KEYCAP_BASES && keycap(text, end))) {
                index = end
                continue
            }
            // A flag is two regional indicators.
            if (code in REGIONAL && end < text.length && text.codePointAt(end) in REGIONAL) end += 2
            while (end < text.length) {
                val next = text.codePointAt(end)
                end += when {
                    next == 0x200D && end + 1 < text.length -> 1 + Character.charCount(text.codePointAt(end + 1))
                    next == 0xFE0F || next == 0x20E3 || next in 0x1F3FB..0x1F3FF || next in 0xE0020..0xE007F ->
                        Character.charCount(next)
                    else -> break
                }
            }
            found.add(EmojiCatalog.plain(text.substring(index, end)))
            index = end
        }
        return found
    }

    /**
     * Whether a line of the dictionary writes nothing but emoji: such a line is listed with
     * the emoji, not with the words. "©" and "→" are signs unless written as emoji.
     */
    fun isEmoji(written: String): Boolean {
        val text = written.filterNot { it.isWhitespace() }
        if (text.isEmpty() || emoji(text).joinToString("") != EmojiCatalog.plain(text)) return false
        val first = text.codePointAt(0)
        val sign = first in SIGNS || first in 0x2194..0x21AA || first in 0x25AA..0x25FC
        return !sign || '\uFE0F' in text
    }

    private val SIGNS = setOf(0xA9, 0xAE, 0x2122, 0x2139, 0x203C, 0x2049, 0x24C2)
    private val REGIONAL = 0x1F1E6..0x1F1FF
    private val KEYCAP_BASES = setOf('#'.code, '*'.code) + ('0'.code..'9'.code)

    private fun keycap(text: String, index: Int): Boolean =
        text.startsWith("\u20E3", index) || text.startsWith("\uFE0F\u20E3", index)

    /**
     * The emoji a transcript names: what the dictionary writes for it, and for a guess the
     * bare name too ("melting face" for "melting face emoji").
     */
    fun named(transcript: String, lexicon: Lexicon, languages: List<Language>): List<String> {
        val text = TextCleanup.tidy(transcript)
        val found = emoji(lexicon.apply(text)).toMutableList()
        val bare = text.trim { it in ".。!?！？,，、 " }
        if (bare.isEmpty()) return found
        for (language in languages) {
            val table = EmojiCatalog.table(language)
            val words = Lexicon.normalize(EmojiCatalog.command(bare, language)).split(' ').filter { it.isNotEmpty() }
            val index = table.index(words) ?: continue
            val symbol = EmojiCatalog.plain(table.lines[index].symbol)
            if (symbol !in found) found.add(symbol)
        }
        return found
    }

    /**
     * Whether a transcript is a fair guess at `symbol`: its command, its name, or at least
     * half of its name ("beer" for "beer mug", "녹는" for "녹는 얼굴").
     */
    fun isGuess(transcript: String, symbol: String, lexicon: Lexicon, languages: List<Language>): Boolean {
        if (EmojiCatalog.plain(symbol) in named(transcript, lexicon, languages)) return true
        fun letters(text: String) = Lexicon.normalize(text).filter { it.isLetterOrDigit() }
        for (language in languages) {
            val affix = letters(EmojiCatalog.command("", language))
            val said = letters(transcript).replace(affix, "")
            val line = EmojiCatalog.table(language).line(symbol) ?: continue
            if (said.length < 2) continue
            for (phrase in line.spoken) {
                val name = letters(phrase).replace(affix, "")
                if (said in name && said.length * 2 >= name.length) return true
            }
        }
        return false
    }

    /** The language of a pair a guess was said in, by its script. */
    fun language(text: String, pair: List<Language>): Language =
        // Latin letters are in no one's way: a language that writes its own script is asked first.
        pair.firstOrNull { language ->
            language in OWN_SCRIPT && text.any { it.isLetter() && it.code > 0x7F && !Scripts.hasOtherScript(it.toString(), listOf(language)) }
        } ?: pair.firstOrNull { it !in OWN_SCRIPT } ?: pair.firstOrNull() ?: Language.ENGLISH

    private val OWN_SCRIPT = setOf(Language.KOREAN, Language.JAPANESE, Language.CHINESE, Language.ARABIC, Language.GREEK)

    /** How many emoji of `sequence` were said, from its start and in order. */
    fun lit(sequence: List<String>, said: List<String>): Int {
        var count = 0
        for (symbol in said) if (count < sequence.size && symbol == EmojiCatalog.plain(sequence[count])) count++
        return count
    }

    /** Days since 1 January 2026 where the user is: what Learnmoji counts in. */
    fun day(date: LocalDate = LocalDate.now()): Int = ChronoUnit.DAYS.between(firstDay, date).toInt()

    /** How much of `target` was said, 0...1: its letters found in order in `said`. */
    fun accuracy(target: String, said: String): Double {
        fun letters(text: String): IntArray =
            Normalizer.normalize(Lexicon.normalize(text), Normalizer.Form.NFC).codePoints()
                .filter { Character.isLetterOrDigit(it) }.toArray()
        val a = letters(target)
        val b = letters(said)
        if (a.isEmpty() || b.isEmpty()) return 0.0
        val row = IntArray(b.size + 1)
        for (x in a) {
            var diagonal = 0
            for (j in b.indices) {
                val above = row[j + 1]
                row[j + 1] = if (x == b[j]) diagonal + 1 else maxOf(above, row[j])
                diagonal = above
            }
        }
        return row[b.size].toDouble() / a.size
    }
}
