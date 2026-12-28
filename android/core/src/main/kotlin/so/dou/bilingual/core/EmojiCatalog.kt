package so.dou.bilingual.core

// Mirrors Shared/EmojiCatalog.swift. The data in resources/emoji is written by scripts/emoji.py.

/** One emoji of a language, with the ways to say it. The first is the one shown. */
class EmojiLine(val symbol: String, val spoken: List<String>, /** `EmojiCatalog.groups`. */ val group: Int)

/** The voice emoji of one language, read once. */
class EmojiTable internal constructor(val language: Language) {
    val lines: List<EmojiLine>

    /** The lines as the dictionary lists them; `LexiconPreset.id` is what an edit is saved under. */
    val presets: List<LexiconPreset>
    private val exact = HashMap<String, Int>()

    /** Korean ones again without their spaces. */
    private val loose = HashMap<String, Int>()
    private val bySymbol = HashMap<String, Int>()
    private val byId = HashMap<String, Int>()

    init {
        val lines = ArrayList<EmojiLine>()
        var group = 0
        for (row in EmojiCatalog.resource(language.code).lineSequence()) {
            if (row.startsWith("#")) {
                group = row.drop(1).toIntOrNull() ?: 0
                continue
            }
            val fields = row.split('\t')
            if (fields.size != 2) continue
            val line = EmojiLine(fields[0], fields[1].split('|'), group)
            for (phrase in line.spoken) {
                val words = Lexicon.normalize(phrase).split(' ').filter { it.isNotEmpty() }
                val key = words.joinToString(" ")
                exact.putIfAbsent(key, lines.size)
                // "Herz Emoji" is also written "Herz-Emoji".
                if (language == Language.GERMAN && key.endsWith(" emoji")) {
                    exact.putIfAbsent(key.dropLast(6) + "-emoji", lines.size)
                }
                val joined = words.joinToString("")
                if (joined.any(Lexicon::isHangul)) loose.putIfAbsent(joined, lines.size)
            }
            bySymbol[EmojiCatalog.plain(line.symbol)] = lines.size
            lines.add(line)
        }
        this.lines = lines
        presets = lines.map { LexiconPreset(language, it.spoken, it.symbol, Lexicon.Joining.EMOJI) }
        presets.forEachIndexed { index, preset -> byId.putIfAbsent(preset.id, index) }
    }

    /** The line said as these normalized words. */
    fun index(words: List<String>): Int? = exact[words.joinToString(" ")] ?: loose[words.joinToString("")]

    fun line(symbol: String): EmojiLine? = bySymbol[EmojiCatalog.plain(symbol)]?.let { lines[it] }

    fun preset(symbol: String): LexiconPreset? = bySymbol[EmojiCatalog.plain(symbol)]?.let { presets[it] }

    fun presetById(id: String): LexiconPreset? = byId[id]?.let { presets[it] }
}

object EmojiCatalog {
    /** A stand-in for each group of Unicode's list, in the order of `EmojiLine.group`. */
    val groups = listOf("😀", "👋", "🐻", "🍔", "✈️", "⚽", "💡", "🔣", "🏁")

    /** The most words a command takes up in a transcript. */
    const val MAX_WORDS = 10

    /** The emoji Learnmoji teaches first, most wanted first. */
    val popular: List<String> by lazy { resource("popular").trim().split(' ') }

    /** The sequences to read aloud, easy ones first. */
    val riddles: List<List<String>> by lazy {
        resource("riddles").lines().filter { it.isNotBlank() }.map { it.split(' ') }
    }

    private val tables = HashMap<Language, EmojiTable>()

    @Synchronized
    fun table(language: Language): EmojiTable = tables.getOrPut(language) { EmojiTable(language) }

    internal fun resource(name: String): String =
        requireNotNull(EmojiCatalog::class.java.getResourceAsStream("/emoji/$name.txt")) { name }
            .bufferedReader(Charsets.UTF_8).use { it.readText() }

    /** A name as the command for it: "fire" is "fire emoji", "fuego" is "emoji de fuego". */
    fun command(name: String, language: Language): String =
        when (language) {
            Language.KOREAN -> "$name 이모지"
            Language.ENGLISH, Language.DUTCH -> "$name emoji"
            Language.GERMAN -> "$name Emoji"
            Language.SPANISH, Language.PORTUGUESE -> "emoji de $name"
            Language.FRENCH -> "émoji $name"
            Language.ITALIAN, Language.GREEK, Language.POLISH, Language.VIETNAMESE -> "emoji $name"
            Language.ARABIC -> "إيموجي $name"
            Language.JAPANESE -> "${name}の絵文字"
            Language.CHINESE -> "${name}表情"
        }

    /** Without the variation selector: "❤️" and "❤" are one emoji. */
    fun plain(symbol: String): String = symbol.replace("\uFE0F", "")
}

fun emojiPresets(language: Language): List<LexiconPreset> = EmojiCatalog.table(language).presets
