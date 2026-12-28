package so.dou.bilingual.core

/** With a line added. There is one for each way of saying it: the new one takes the old one's place. */
fun List<LexiconEntry>.saying(spoken: String, written: String): List<LexiconEntry> =
    filterNot { it.spoken.equals(spoken, ignoreCase = true) } + LexiconEntry(spoken, written)

/**
 * Filling the dictionary with the help of an assistant the user already has: the app hands
 * out a prompt, the assistant answers with lines, the user pastes them back.
 */
object LexiconImport {
    /**
     * What separates the heard form from the written one. The prompt asks for "->";
     * assistants also write the others.
     */
    private val separators = listOf("->", "→", "=>", "⇒")
    private val bullet = Regex("^([-*•]|\\d+[.)])\\s+")
    private val newline = Regex("\\R")
    const val MAX_LINES = 500

    /** The instruction to paste into an assistant, for the user's two languages. */
    fun prompt(languages: List<Language>): String {
        val names = languages.joinToString(" and ") { it.displayName }
        val korean = Language.KOREAN in languages
        val rules = mutableListOf<String>()
        if (korean) {
            rules +=
                listOf(
                    "The left side is the heard form, in the script of the language it sounds like. A Korean speaker saying \"Kubernetes\" is heard as 쿠버네티스, so: 쿠버네티스 -> Kubernetes",
                    "If a word can be heard in several ways, give each its own line (깃헙 -> GitHub and 깃허브 -> GitHub).",
                    "Include forms misheard in English too (kates -> k8s).",
                    "Left side: one to four words, no punctuation, and no particle or ending (쿠버네티스, not 쿠버네티스를). The app keeps the particle by itself.",
                )
        } else {
            rules +=
                listOf(
                    "The left side is the heard form: the ordinary words a speech model writes when it does not know the term (kates -> k8s, post gress -> Postgres).",
                    "If a word can be heard in several ways, give each its own line.",
                    "Left side: one to four words, no punctuation.",
                )
        }
        rules +=
            listOf(
                "Leave out terms a speech model already writes correctly, and left sides that are ordinary words I would also say with their usual meaning.",
                "Include explicit voice commands for emoji I use, in both languages. For example, rocket emoji -> 🚀. Preserve skin tones and joined emoji.",
                "Only whole words are replaced, so never give a part of a word.",
            )
        val examples =
            if (korean) "쿠버네티스 -> Kubernetes\n깃헙 -> GitHub\nkates -> k8s" else "kates -> k8s\npost gress -> Postgres"
        return listOf(
                "I use Bilingual, a dictation keyboard that transcribes my speech on my phone. I speak $names, often mixed in one sentence. It has a dictionary that replaces words after transcription, and I want you to fill it with the words a speech model gets wrong for me.",
                "",
                "List the names and terms I am likely to dictate that a speech model would misspell: people, companies, products, places, project names, technical terms, abbreviations. Use what you know about me and my work from our conversations, your memory and any files you can see. If you know too little about me, first ask me three short questions (my work, the tools I use, the names I mention often) and wait for my answers.",
                "",
                "For each term give the way a speech model writes it when it hears it, and the way I want it written:",
                "",
                rules.joinToString("\n") { "- $it" },
                "",
                "Answer with one code block and nothing but the lines in it, one term per line, at most 100 lines, in exactly this form:",
                "",
                "```",
                examples,
                "```",
            )
            .joinToString("\n")
    }

    /**
     * The lines of an assistant's answer. Whatever is not a line ("Here is your list",
     * code fences, empty lines) is passed over; a later line for the same heard form
     * takes the earlier one's place.
     */
    fun parse(text: String): List<LexiconEntry> {
        val entries = mutableListOf<LexiconEntry>()
        for (raw in text.split(newline)) {
            // "- ", "* ", "• " and "12. " in front of a line.
            val line = raw.trim().replaceFirst(bullet, "")
            val cut =
                separators.mapNotNull { s -> line.indexOf(s).takeIf { it >= 0 }?.let { it to s.length } }
                    .minByOrNull { it.first } ?: continue
            val spoken = unwrap(line.substring(0, cut.first))
            val written = unwrap(line.substring(cut.first + cut.second))
            if (spoken.isEmpty() || written.isEmpty() || spoken.length > 40 || written.length > 80) continue
            entries.removeAll { it.spoken.equals(spoken, ignoreCase = true) }
            entries += LexiconEntry(spoken, written)
            if (entries.size == MAX_LINES) break
        }
        return entries
    }

    /** Without the spaces, and without the backticks or quotation marks around it. */
    private fun unwrap(text: String): String {
        var out = text.trim()
        for ((open, close) in listOf("`" to "`", "\"" to "\"", "“" to "”", "'" to "'")) {
            if (out.length > 2 && out.startsWith(open) && out.endsWith(close)) {
                out = out.substring(1, out.length - 1).trim()
            }
        }
        return out
    }
}
