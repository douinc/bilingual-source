package so.dou.bilingual.core

/** The 14 dictation languages shared by the Cohere models. */
enum class Language(
    /** ISO 639-1, as the speech models name it. */
    val code: String,
    val localeTag: String,
    /** In the language itself. */
    val displayName: String,
) {
    KOREAN("ko", "ko-KR", "한국어"),
    ENGLISH("en", "en-US", "English"),
    SPANISH("es", "es-ES", "Español"),
    FRENCH("fr", "fr-FR", "Français"),
    GERMAN("de", "de-DE", "Deutsch"),
    ITALIAN("it", "it-IT", "Italiano"),
    PORTUGUESE("pt", "pt-BR", "Português"),
    DUTCH("nl", "nl-NL", "Nederlands"),
    ARABIC("ar", "ar-SA", "العربية"),
    GREEK("el", "el-GR", "Ελληνικά"),
    POLISH("pl", "pl-PL", "Polski"),
    VIETNAMESE("vi", "vi-VN", "Tiếng Việt"),
    JAPANESE("ja", "ja-JP", "日本語"),
    CHINESE("zh", "zh-CN", "中文");

    /** As it is stored; the same names the iOS app stores. */
    val rawValue: String get() = name.lowercase()

    /** For a key. */
    val shortLabel: String get() = if (this == KOREAN) "한" else code.uppercase()

    val lettersLabel: String
        get() = when (this) {
            KOREAN -> "한글"
            JAPANESE -> "かな"
            ARABIC -> "أبج"
            GREEK -> "ΑΒΓ"
            else -> "ABC"
        }

    val hasCase: Boolean get() = this != KOREAN && this != ARABIC && this != JAPANESE
    val usesAccents: Boolean get() = hasCase && this != ENGLISH && this != GREEK
    val usesHan: Boolean get() = this == JAPANESE || this == CHINESE

    companion object {
        fun of(rawValue: String): Language? = entries.firstOrNull { it.rawValue == rawValue }

        val defaultPair = listOf(KOREAN, ENGLISH)

        fun preferredPair(tags: List<String>): List<Language> =
            (tags + listOf("en", "ko")).mapNotNull { tag ->
                val code = tag.substringBefore('-').substringBefore('_').lowercase()
                entries.firstOrNull { it.code == code }
            }.distinct().take(2)

        /** Two different languages, or the default pair. */
        fun pair(rawValues: List<String>, fallback: List<Language> = defaultPair): List<Language> {
            val stored = rawValues.mapNotNull(::of)
            return if (stored.size == 2 && stored[0] != stored[1]) stored else fallback
        }
    }
}

/** Compact requires a hint. English performed better on the Korean/English fixtures. */
val List<Language>.compactHint: Language
    get() = if (toSet() == setOf(Language.KOREAN, Language.ENGLISH)) Language.ENGLISH else first()

/** What the key that switches between the two shows. */
val List<Language>.switchLabel: String
    get() =
        if (toSet() == setOf(Language.KOREAN, Language.ENGLISH)) "한/영"
        else joinToString("/") { it.shortLabel }

/** What a dictation is taken to be spoken in. */
sealed class LanguageMode {
    /** Both of the user's languages, as they come. */
    data object Mixed : LanguageMode()

    data class Only(val language: Language) : LanguageMode()

    val rawValue: String
        get() =
            when (this) {
                Mixed -> "mixed"
                is Only -> language.rawValue
            }

    fun title(pair: List<Language>): String =
        when (this) {
            Mixed -> pair.joinToString(" + ") { it.displayName }
            is Only -> language.displayName
        }

    companion object {
        /** A language that is not one of `pair` counts as mixed. */
        fun of(rawValue: String, pair: List<Language>): LanguageMode {
            val language = Language.of(rawValue) ?: return Mixed
            return if (language in pair) Only(language) else Mixed
        }

        fun choices(pair: List<Language>): List<LanguageMode> = listOf(Mixed) + pair.map { Only(it) }
    }
}

val Char.isCJK: Boolean
    get() = code in 0x3000..0x30FF || code in 0x3400..0x9FFF || code in 0xFF01..0xFF9F
