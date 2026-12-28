package so.dou.bilingual.core

import java.text.Normalizer
import java.util.Locale
import java.util.UUID

/** One line of the user's dictionary: said like this, written like that. */
data class LexiconEntry(
    val spoken: String,
    val written: String,
    val id: String = UUID.randomUUID().toString(),
)

/** A line the app brings along for a language. The user can turn it off. */
data class LexiconPreset(
    val language: Language,
    /** The ways to say it; the first is the one shown. */
    val spoken: List<String>,
    val written: String,
    /** `null`: worked out from what is written. */
    val joining: Lexicon.Joining? = null,
) {
    val id: String get() = "${language.code}:${spoken[0]}"
}

/**
 * The dictionary: words of a transcript that are written as something else ("느낌표" as
 * "!", "크크" as "ㅋㅋ", "쿠버네티스" as "Kubernetes"). Applied to what the speech model
 * wrote; it runs no model and needs no memory to speak of.
 *
 * Only whole words are replaced: "느낌표를 붙여" stays as it is. A word of the user's own
 * keeps a Korean particle ("쿠버네티스를" becomes "Kubernetes를").
 *
 * `changed`: lines of the app the user rewrote, by `LexiconPreset.id`. Such a line is said
 * the user's way only.
 */
class Lexicon(
    languages: List<Language>,
    entries: List<LexiconEntry> = emptyList(),
    disabled: Set<String> = emptySet(),
    changed: Map<String, LexiconEntry> = emptyMap(),
) {
    /** How what is written sits between its neighbours. */
    enum class Joining {
        /** A word: a space on both sides. */
        WORD,

        /** Word spacing, without matching Korean particles. */
        EMOJI,

        /** "(": nothing between it and the next word. */
        OPEN,

        /** "!" or ")": nothing between it and the word before. */
        CLOSE,

        /** "@" or a new line: nothing on either side. */
        BOTH,

        /** A straight quotation mark: opens, then closes, in turns. */
        QUOTE,
    }

    private data class Rule(val written: String, val joining: Joining)

    private data class Match(val rule: Rule, val span: Int, val particle: String = "", val tail: String = "")

    /** By the words as said, lower case and without accents, one space between them. */
    private val exact = HashMap<String, Rule>()

    /**
     * Korean ones again without their spaces: the model writes "괄호 열고" or "괄호열고",
     * "크크크" or "크 크 크".
     */
    private val loose = HashMap<String, Rule>()

    /** The most words of a transcript one line can take up. */
    private var maxSpan = 1

    /** Their voice emoji (`EmojiCatalog`) are looked up where they are, not copied here. */
    private val languages = languages.toList()

    /** Voice emoji that are turned off or rewritten, by `LexiconPreset.id`. */
    private val emojiOff = HashSet(disabled)

    init {
        if (languages.isNotEmpty()) maxSpan = EmojiCatalog.MAX_WORDS
        for (preset in languages.flatMap(::wordPresets)) {
            if (preset.id in disabled) continue
            val mine = changed[preset.id]
            if (mine != null) {
                add(mine.spoken, mine.written, if (mine.written == preset.written) preset.joining else null)
            } else {
                for (spoken in preset.spoken) add(spoken, preset.written, preset.joining)
            }
        }
        // A voice emoji the user rewrote is said their way only.
        for ((id, mine) in changed) {
            if (id in disabled) continue
            val language = languages.firstOrNull { id.startsWith(it.code + ":") } ?: continue
            val preset = EmojiCatalog.table(language).presetById(id) ?: continue
            emojiOff.add(id)
            add(mine.spoken, mine.written, if (mine.written == preset.written) Joining.EMOJI else null)
        }
        // The user's own lines come last and win.
        for (entry in entries) add(entry.spoken, entry.written, null)
    }

    val isEmpty: Boolean get() = exact.isEmpty() && languages.isEmpty()

    private fun add(spoken: String, written: String, joining: Joining?) {
        val words = normalize(spoken).split(whitespace).filter { it.isNotEmpty() }
        if (words.isEmpty() || written.isEmpty()) return
        val rule = Rule(written, joining ?: joining(written))
        exact[words.joinToString(" ")] = rule
        var span = words.size
        val joined = words.joinToString("")
        if (joined.any(::isHangul)) {
            loose[joined] = rule
            span = joined.length
        }
        maxSpan = maxOf(maxSpan, minOf(span, EmojiCatalog.MAX_WORDS))
    }

    /** `text` has single spaces between its words (`TextCleanup.tidy`). */
    fun apply(text: String): String {
        if (isEmpty) return text
        val tokens = text.split(' ').filter { it.isNotEmpty() }
        val out = StringBuilder()
        // No space before the next piece.
        var glued = true
        var quoteOpen = false
        var index = 0
        while (index < tokens.size) {
            val match = match(tokens, index)
            if (match == null) {
                if (!glued) out.append(' ')
                val token = tokens[index]
                if (token.last() in ".。" && endsInEmoji(token, token.length - 1)) {
                    out.append(token, 0, token.length - 1)
                } else {
                    out.append(token)
                }
                glued = false
                index += 1
                continue
            }
            index += match.span
            val written = match.rule.written
            var joining = match.rule.joining
            if (joining == Joining.QUOTE) {
                joining = if (quoteOpen) Joining.CLOSE else Joining.OPEN
                quoteOpen = !quoteOpen
            }
            when (joining) {
                Joining.WORD, Joining.EMOJI -> {
                    if (!glued) out.append(' ')
                    out.append(written).append(match.particle)
                    // Spoken punctuation commands and literal custom text stay intact.
                    if (match.particle.isEmpty() && (joining == Joining.EMOJI || endsInEmoji(written))) {
                        val next = tokens.getOrNull(index)
                        if (match.tail.isEmpty() && (next == "." || next == "。")) {
                            index++
                        } else if (match.tail != "." && match.tail != "。") {
                            out.append(match.tail)
                        }
                    } else {
                        out.append(match.tail)
                    }
                    glued = false
                }
                Joining.OPEN -> {
                    if (!glued) out.append(' ')
                    out.append(written)
                    glued = true
                }
                Joining.CLOSE -> {
                    // "좋아요. 느낌표." is "좋아요!": the model's own full stops give way to a
                    // mark that ends the sentence. After ")" or "%" its full stop stays.
                    val ends = written.firstOrNull { !it.isWhitespace() }?.let { it in "!?.,…！？。，、؟،" } ?: false
                    if (ends) {
                        if (out.isNotEmpty() && out.last() in ".,。" && !out.endsWith("..")) {
                            out.deleteCharAt(out.length - 1)
                        }
                        out.append(written)
                    } else {
                        out.append(written).append(match.tail)
                    }
                    glued = false
                }
                Joining.BOTH, Joining.QUOTE -> {
                    out.append(written)
                    glued = true
                }
            }
        }
        return out.toString()
    }

    /** The longest run of words from `index` on that is a line of the dictionary. */
    private fun match(tokens: List<String>, index: Int): Match? {
        for (span in minOf(maxSpan, tokens.size - index) downTo 1) {
            val words = tokens.subList(index, index + span).toMutableList()
            // What the model put behind the last word ("느낌표.") is not part of it.
            var end = words[span - 1]
            var tail = ""
            while (end.isNotEmpty() && end.last() in TRAILING) {
                tail = end.last() + tail
                end = end.dropLast(1)
            }
            words[span - 1] = end
            for (i in words.indices) words[i] = normalize(words[i])
            if (words[span - 1].isEmpty()) continue
            rule(words)?.let { return Match(it, span, tail = tail) }
            // "쿠버네티스를", "deployment가": a word with a particle, not a mark.
            val last = words[span - 1]
            for (particle in PARTICLES) {
                if (last.length <= particle.length || !last.endsWith(particle)) continue
                words[span - 1] = last.dropLast(particle.length)
                val rule = rule(words)
                if (rule != null && rule.joining == Joining.WORD) return Match(rule, span, particle, tail)
            }
        }
        return null
    }

    private fun rule(words: List<String>): Rule? {
        (exact[words.joinToString(" ")] ?: loose[words.joinToString("")])?.let { return it }
        for (language in languages) {
            val table = EmojiCatalog.table(language)
            val index = table.index(words) ?: continue
            if (table.presets[index].id !in emojiOff) return Rule(table.lines[index].symbol, Joining.EMOJI)
        }
        return null
    }

    companion object {
        private val whitespace = Regex("\\s+")
        private val marks = Regex("\\p{Mn}+")
        private const val TRAILING = ".,!?…。;:！？、，؟،"
        private const val CLOSERS = "!?.,;:！？。、，؟،)]}>%~…  "
        private const val OPENERS = "([{<¿¡"
        private const val JOINERS = "@/_"

        /** Longest first, so "에서" is not taken for "서" behind an "에". */
        internal val PARTICLES =
            listOf(
                "에서는", "으로는", "입니다", "이에요", "에서", "에게", "으로", "이랑", "까지", "부터", "처럼", "보다", "한테",
                "에는", "에도", "이나", "예요", "은", "는", "이", "가", "을", "를", "에", "의", "로", "도", "만", "와", "과", "랑",
            )

        // Android's minimum API and the JVM test runtime lack Character.isEmoji.
        // Unicode Emoji property from Swift Unicode.Scalar.Properties.isEmoji,
        // excluding bare ASCII keycap bases. Handle variation, flags and keycaps.
        private fun endsInEmoji(text: String, end: Int = text.length): Boolean {
            if (end == 0) return false
            val last = text.codePointBefore(end)
            if (last == 0xFE0F) return end > 1 && isEmoji(text.codePointBefore(end - 1))
            return last == 0x20E3 || last == 0xE007F || isEmoji(last)
        }

        internal fun isEmoji(code: Int): Boolean =
            when (code) {
                0xA9, 0xAE, 0x203C, 0x2049, 0x2122,
                0x2139, in 0x2194..0x2199, in 0x21A9..0x21AA, in 0x231A..0x231B, 0x2328,
                0x23CF, in 0x23E9..0x23F3, in 0x23F8..0x23FA, 0x24C2, in 0x25AA..0x25AB,
                0x25B6, 0x25C0, in 0x25FB..0x25FE, in 0x2600..0x2604, 0x260E,
                0x2611, in 0x2614..0x2615, 0x2618, 0x261D, 0x2620,
                in 0x2622..0x2623, 0x2626, 0x262A, in 0x262E..0x262F, in 0x2638..0x263A,
                0x2640, 0x2642, in 0x2648..0x2653, in 0x265F..0x2660, 0x2663,
                in 0x2665..0x2666, 0x2668, 0x267B, in 0x267E..0x267F, in 0x2692..0x2697,
                0x2699, in 0x269B..0x269C, in 0x26A0..0x26A1, 0x26A7, in 0x26AA..0x26AB,
                in 0x26B0..0x26B1, in 0x26BD..0x26BE, in 0x26C4..0x26C5, 0x26C8, in 0x26CE..0x26CF,
                0x26D1, in 0x26D3..0x26D4, in 0x26E9..0x26EA, in 0x26F0..0x26F5, in 0x26F7..0x26FA,
                0x26FD, 0x2702, 0x2705, in 0x2708..0x270D, 0x270F,
                0x2712, 0x2714, 0x2716, 0x271D, 0x2721,
                0x2728, in 0x2733..0x2734, 0x2744, 0x2747, 0x274C,
                0x274E, in 0x2753..0x2755, 0x2757, in 0x2763..0x2764, in 0x2795..0x2797,
                0x27A1, 0x27B0, 0x27BF, in 0x2934..0x2935, in 0x2B05..0x2B07,
                in 0x2B1B..0x2B1C, 0x2B50, 0x2B55, 0x3030, 0x303D,
                0x3297, 0x3299, 0x1F004, 0x1F0CF, in 0x1F170..0x1F171,
                in 0x1F17E..0x1F17F, 0x1F18E, in 0x1F191..0x1F19A, in 0x1F1E6..0x1F1FF, in 0x1F201..0x1F202,
                0x1F21A, 0x1F22F, in 0x1F232..0x1F23A, in 0x1F250..0x1F251, in 0x1F300..0x1F321,
                in 0x1F324..0x1F393, in 0x1F396..0x1F397, in 0x1F399..0x1F39B, in 0x1F39E..0x1F3F0, in 0x1F3F3..0x1F3F5,
                in 0x1F3F7..0x1F4FD, in 0x1F4FF..0x1F53D, in 0x1F549..0x1F54E, in 0x1F550..0x1F567, in 0x1F56F..0x1F570,
                in 0x1F573..0x1F57A, 0x1F587, in 0x1F58A..0x1F58D, 0x1F590, in 0x1F595..0x1F596,
                in 0x1F5A4..0x1F5A5, 0x1F5A8, in 0x1F5B1..0x1F5B2, 0x1F5BC, in 0x1F5C2..0x1F5C4,
                in 0x1F5D1..0x1F5D3, in 0x1F5DC..0x1F5DE, 0x1F5E1, 0x1F5E3, 0x1F5E8,
                0x1F5EF, 0x1F5F3, in 0x1F5FA..0x1F64F, in 0x1F680..0x1F6C5, in 0x1F6CB..0x1F6D2,
                in 0x1F6D5..0x1F6D8, in 0x1F6DC..0x1F6E5, 0x1F6E9, in 0x1F6EB..0x1F6EC, 0x1F6F0,
                in 0x1F6F3..0x1F6FC, in 0x1F7E0..0x1F7EB, 0x1F7F0, in 0x1F90C..0x1F93A, in 0x1F93C..0x1F945,
                in 0x1F947..0x1F9FF, in 0x1FA70..0x1FA7C, in 0x1FA80..0x1FA8A, in 0x1FA8E..0x1FAC6, 0x1FAC8,
                in 0x1FACD..0x1FADC, in 0x1FADF..0x1FAEA, in 0x1FAEF..0x1FAF8,
                -> true
                else -> false
            }

        internal fun isHangul(character: Char): Boolean =
            character.code in 0xAC00..0xD7AF || character.code in 0x3130..0x318F

        private fun isNewline(character: Char): Boolean =
            character == '\n' || character == '\r' || character == ' ' || character == ' '

        /** Lower case, without accents, composed: "Signo de exclamación" is "signo de exclamacion". */
        fun normalize(text: String): String {
            val plain = StringBuilder(text.length)
            for (character in text) {
                plain.append(
                    when (character) {
                        '’' -> '\''
                        // Full-width forms count as their plain ones.
                        in '！'..'～' -> (character.code - 0xFEE0).toChar()
                        else -> character
                    }
                )
            }
            val stripped = Normalizer.normalize(plain, Normalizer.Form.NFD).replace(marks, "")
            return Normalizer.normalize(stripped.lowercase(Locale.ROOT), Normalizer.Form.NFC)
        }

        fun joining(written: String): Joining =
            when {
                written.all { it.isWhitespace() } -> Joining.BOTH
                written == "\"" -> Joining.QUOTE
                written.all { it in JOINERS } -> Joining.BOTH
                written.all { it in OPENERS } -> Joining.OPEN
                written.all { it in CLOSERS } -> Joining.CLOSE
                else -> Joining.WORD
            }

        /** Dictated text that starts with this follows what is in the field without a space. */
        fun joinsToPrevious(character: Char): Boolean =
            character in CLOSERS || character in JOINERS || isNewline(character)

        /** Dictated text follows this in the field without a space. */
        fun joinsToNext(character: Char): Boolean =
            character in OPENERS || character in JOINERS || character.isWhitespace()

        /** What is written, for a list: a new line would not show. */
        fun display(written: String): String = if (written == "\n") "↵" else written.trim()

        fun wordPresets(language: Language): List<LexiconPreset> {
            fun line(vararg spoken: String, to: String, joining: Joining? = null) =
                LexiconPreset(language, spoken.toList(), to, joining)
            return when (language) {
                Language.KOREAN ->
                    listOf(
                        line("느낌표", to = "!"),
                        line("물음표", to = "?"),
                        line("마침표", to = "."),
                        line("쉼표", to = ","),
                        line("쩜쩜쩜", "점점점", to = "..."),
                        // Not "점점": that is a word.
                        line("쩜쩜", to = ".."),
                        line("크크", to = "ㅋㅋ"),
                        line("크크크", to = "ㅋㅋㅋ"),
                        line("하하", to = "ㅎㅎ"),
                        line("하하하", to = "ㅎㅎㅎ"),
                        line("괄호 열고", to = "("),
                        line("괄호 닫고", to = ")"),
                        line("대괄호 열고", to = "["),
                        line("대괄호 닫고", to = "]"),
                        line("꺽새 열고", "꺾쇠 열고", "꺽쇠 열고", "꺾새 열고", to = "<"),
                        line("꺽새 닫고", "꺾쇠 닫고", "꺽쇠 닫고", "꺾새 닫고", to = ">"),
                        line("퍼센트", to = "%"),
                        line("따옴표", to = "\""),
                        line("골뱅이", to = "@"),
                        line("물결", "물결표", to = "~"),
                        line("줄 바꿈", to = "\n"),
                    )
                Language.ENGLISH ->
                    listOf(
                        line("exclamation mark", "exclamation point", to = "!"),
                        line("question mark", to = "?"),
                        line("comma", to = ","),
                        line("full stop", to = "."),
                        line("dot dot dot", "ellipsis", to = "..."),
                        line("open parenthesis", "open paren", to = "("),
                        line("close parenthesis", "close paren", to = ")"),
                        line("open bracket", to = "["),
                        line("close bracket", to = "]"),
                        line("open angle bracket", to = "<"),
                        line("close angle bracket", to = ">"),
                        line("percent sign", to = "%"),
                        line("open quote", to = "\"", joining = Joining.OPEN),
                        line("close quote", to = "\"", joining = Joining.CLOSE),
                        line("at sign", to = "@"),
                        line("tilde", to = "~"),
                        line("new line", "newline", to = "\n"),
                    )
                Language.SPANISH ->
                    listOf(
                        line("signo de exclamación", to = "!"),
                        line("signo de interrogación", to = "?"),
                        line("coma", to = ","),
                        line("puntos suspensivos", to = "..."),
                        line("abrir paréntesis", to = "("),
                        line("cerrar paréntesis", to = ")"),
                        line("arroba", to = "@"),
                        line("nueva línea", to = "\n"),
                    )
                Language.FRENCH ->
                    // French sets a narrow space before "!" and "?".
                    listOf(
                        line("point d'exclamation", to = " !"),
                        line("point d'interrogation", to = " ?"),
                        line("virgule", to = ","),
                        line("points de suspension", to = "..."),
                        line("ouvrir la parenthèse", to = "("),
                        line("fermer la parenthèse", to = ")"),
                        line("arobase", to = "@"),
                        line("nouvelle ligne", "à la ligne", to = "\n"),
                    )
                Language.GERMAN ->
                    listOf(
                        line("Ausrufezeichen", to = "!"),
                        line("Fragezeichen", to = "?"),
                        line("Komma", to = ","),
                        line("Punkt Punkt Punkt", to = "..."),
                        line("Klammer auf", to = "("),
                        line("Klammer zu", to = ")"),
                        line("At-Zeichen", to = "@"),
                        line("neue Zeile", to = "\n"),
                    )
                Language.ITALIAN ->
                    listOf(
                        line("punto esclamativo", to = "!"),
                        line("punto interrogativo", to = "?"),
                        line("virgola", to = ","),
                        line("puntini di sospensione", to = "..."),
                        line("apri parentesi", to = "("),
                        line("chiudi parentesi", to = ")"),
                        line("chiocciola", to = "@"),
                        line("nuova riga", "a capo", to = "\n"),
                    )
                Language.PORTUGUESE ->
                    listOf(
                        line("ponto de exclamação", to = "!"),
                        line("ponto de interrogação", to = "?"),
                        line("vírgula", to = ","),
                        line("reticências", to = "..."),
                        line("abrir parênteses", to = "("),
                        line("fechar parênteses", to = ")"),
                        line("arroba", to = "@"),
                        line("nova linha", to = "\n"),
                    )
                Language.ARABIC -> listOf(
                    line("علامة تعجب", to = "!"),
                    line("علامة استفهام", to = "؟"),
                    line("نقطة", to = "."),
                    line("فاصلة", to = "،"),
                    line("سطر جديد", to = "\n"),
                )
                Language.GREEK -> listOf(
                    line("θαυμαστικό", to = "!"),
                    line("ερωτηματικό", to = ";"),
                    line("τελεία", to = "."),
                    line("κόμμα", to = ","),
                    line("νέα γραμμή", to = "\n"),
                )
                Language.POLISH -> listOf(
                    line("wykrzyknik", to = "!"),
                    line("znak zapytania", to = "?"),
                    line("kropka", to = "."),
                    line("przecinek", to = ","),
                    line("nowa linia", to = "\n"),
                )
                Language.VIETNAMESE -> listOf(
                    line("dấu chấm than", to = "!"),
                    line("dấu hỏi", to = "?"),
                    line("dấu chấm", to = "."),
                    line("dấu phẩy", to = ","),
                    line("xuống dòng", to = "\n"),
                )
                Language.JAPANESE -> listOf(
                    line("感嘆符", to = "！"),
                    line("疑問符", to = "？"),
                    line("句点", to = "。"),
                    line("読点", to = "、"),
                    line("改行", to = "\n"),
                )
                Language.CHINESE -> listOf(
                    line("感叹号", to = "！"),
                    line("问号", to = "？"),
                    line("句号", to = "。"),
                    line("逗号", to = "，"),
                    line("换行", to = "\n"),
                )
                Language.DUTCH ->
                    listOf(
                        line("uitroepteken", to = "!"),
                        line("vraagteken", to = "?"),
                        line("komma", to = ","),
                        line("puntje puntje puntje", to = "..."),
                        line("haakje openen", to = "("),
                        line("haakje sluiten", to = ")"),
                        line("apenstaartje", to = "@"),
                        line("nieuwe regel", to = "\n"),
                    )
            }
        }
    }
}
