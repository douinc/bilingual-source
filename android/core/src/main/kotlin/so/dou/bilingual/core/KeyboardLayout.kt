package so.dou.bilingual.core

enum class KeyPage { LETTERS, NUMBERS, SYMBOLS }

enum class ShiftState {
    OFF,

    /** For the next letter only. */
    ONCE,
    LOCKED,
}

sealed class KeyAction {
    data class Character(val text: String) : KeyAction()
    data object Shift : KeyAction()
    data object Delete : KeyAction()
    data object Space : KeyAction()
    data object Enter : KeyAction()

    /** Switches between the two languages' letters, in place. */
    data object SwitchLanguage : KeyAction()

    data class Page(val page: KeyPage) : KeyAction()
}

/** A drawing to show on a key instead of its label. */
enum class KeyIcon { SHIFT, SHIFT_ON, CAPS_LOCK, DELETE, RETURN }

data class Key(
    val action: KeyAction,
    val label: String,
    val icon: KeyIcon? = null,
    /** Width in letter keys. */
    val units: Float = 1f,
    /** Takes the room the other keys of its row leave. */
    val fills: Boolean = false,
    /** What holding the key offers, as é on e. */
    val alternates: List<String> = emptyList(),
) {
    val isCharacter: Boolean get() = action is KeyAction.Character

    companion object {
        fun character(text: String, units: Float = 1f, alternates: List<String> = emptyList()) =
            Key(KeyAction.Character(text), text, units = units, alternates = alternates)
    }
}

/** One row: keys at the left edge, keys in the middle, keys at the right edge. */
data class KeyRow(
    val leading: List<Key> = emptyList(),
    val center: List<Key>,
    val trailing: List<Key> = emptyList(),
)

/** The letters a held key offers. */
object Alternates {
    private val latin =
        mapOf(
            'a' to "àáâäæãåā", 'c' to "çćč", 'e' to "èéêëēėę", 'i' to "îïíīįì", 'l' to "ł", 'n' to "ñń",
            'o' to "ôöòóœøōõ", 's' to "ßśš", 'u' to "ûüùúū", 'y' to "ÿ", 'z' to "žźż",
        )

    /** The ones a language uses, which come first. */
    private val preferred =
        mapOf(
            Language.SPANISH to "áéíóúüñ", Language.FRENCH to "éèêëàâçîïôœùûüÿæ", Language.GERMAN to "äöüß",
            Language.ITALIAN to "àèéìòù", Language.PORTUGUESE to "ãõáâàçéêíóôú", Language.DUTCH to "éëèïóöüá", Language.POLISH to "ąćęłńóśźż",
        )
    private val variants = mapOf(
        Language.POLISH to mapOf('a' to "ąàáâäæãå"),
        Language.GREEK to mapOf(
            'α' to "ά", 'ε' to "έ", 'η' to "ή", 'ι' to "ίϊΐ", 'ο' to "ό",
            'υ' to "ύϋΰ", 'ω' to "ώ"
        ),
        Language.ARABIC to mapOf(
            'ا' to "أإآٱ", 'ب' to "پ", 'ت' to "ة", 'ج' to "چ", 'ك' to "گ",
            'ي' to "ىئ", 'و' to "ؤ", 'ر' to "ز", 'ه' to "ة", 'ف' to "ڤ",
            'س' to "ش"
        ),
        Language.VIETNAMESE to mapOf(
            'a' to "áàảãạ", 'ă' to "ắằẳẵặ", 'â' to "ấầẩẫậ", 'e' to "éèẻẽẹ", 'ê' to "ếềểễệ",
            'i' to "íìỉĩị", 'o' to "óòỏõọ", 'ô' to "ốồổỗộ", 'ơ' to "ớờởỡợ", 'u' to "úùủũụ",
            'ư' to "ứừửữự", 'y' to "ýỳỷỹỵ"
        ),
        Language.JAPANESE to mapOf(
            'あ' to "ぁ", 'い' to "ぃ", 'う' to "ぅゔ", 'え' to "ぇ", 'お' to "ぉ",
            'か' to "が", 'き' to "ぎ", 'く' to "ぐ", 'け' to "げ", 'こ' to "ご",
            'さ' to "ざ", 'し' to "じ", 'す' to "ず", 'せ' to "ぜ", 'そ' to "ぞ",
            'た' to "だ", 'ち' to "ぢ", 'つ' to "っづ", 'て' to "で", 'と' to "ど",
            'な' to "にぬねの", 'ば' to "びぶべぼ", 'ぱ' to "ぴぷぺぽ", 'は' to "ひふへほ", 'ま' to "みむめも", 'や' to "ゆよゃゅょ", 'ら' to "りるれろ",
            'わ' to "をゎ", 'ん' to "、。", 'ー' to "・「」"
        ),
    )

    fun katakana(letter: Char): String =
        (if (letter in 'ぁ'..'ゖ') letter + 0x60 else letter).toString()

    private val symbols =
        mapOf(
            '?' to "¿", '!' to "¡", '\'' to "’‘`", '"' to "”“„«»", '-' to "–—•", '.' to "…", '/' to "\\",
            '&' to "§", '%' to "‰", '0' to "°", '$' to "₩€£¥", '₩' to "$€£¥", '€' to "$₩£¥",
        )
    val korean =
        mapOf('ㅂ' to 'ㅃ', 'ㅈ' to 'ㅉ', 'ㄷ' to 'ㄸ', 'ㄱ' to 'ㄲ', 'ㅅ' to 'ㅆ', 'ㅐ' to 'ㅒ', 'ㅔ' to 'ㅖ')

    fun letters(character: Char, language: Language, shifted: Boolean): List<String> {
        if (language == Language.KOREAN) {
            val double = korean[character]
            return if (!shifted && double != null) listOf(double.toString()) else emptyList()
        }
        val all = variants[language]?.get(character) ?: latin[character] ?: return emptyList()
        if (language == Language.JAPANESE) return all.map { if (shifted) katakana(it) else it.toString() }
        val first = (preferred[language] ?: "").filter { it in all }
        val ordered = first + all.filter { it !in first }
        return ordered.map { letter ->
            val upper = letter.toString().uppercase()
            if (shifted && upper.length == 1) upper else letter.toString()
        }
    }

    fun symbol(character: Char): List<String> = (symbols[character] ?: "").map { it.toString() }
}

object KeyboardLayout {
    private val qwerty = listOf("qwertyuiop", "asdfghjkl", "zxcvbnm")

    private fun letterRows(language: Language): List<String> =
        when (language) {
            Language.KOREAN -> listOf("ㅂㅈㄷㄱㅅㅛㅕㅑㅐㅔ", "ㅁㄴㅇㄹㅎㅗㅓㅏㅣ", "ㅋㅌㅊㅍㅠㅜㅡ")
            Language.GREEK -> listOf("ςερτυθιοπ", "ασδφγηξκλ", "ζχψωβνμ")
            Language.ARABIC -> listOf("ضصثقفغعهخحجد", "شسيبلاتنمكطذ", "ئءؤرىةوزظ")
            Language.VIETNAMESE -> listOf("qwertyuiopươ", "asdfghjklđăâ", "zxcvbnmêô")
            Language.JAPANESE -> listOf("あいうえおかきくけこば", "さしすせそたちつてとぱ", "なはまやらわんー")
            Language.SPANISH -> listOf("qwertyuiop", "asdfghjklñ", "zxcvbnm")
            Language.FRENCH -> listOf("azertyuiop", "qsdfghjklm", "wxcvbn'")
            Language.GERMAN -> listOf("qwertzuiopü", "asdfghjklöä", "yxcvbnm")
            else -> qwerty
        }

    private fun currency(language: Language): Char =
        when (language) {
            Language.KOREAN -> '₩'
            Language.ENGLISH -> '$'
            Language.JAPANESE, Language.CHINESE -> '¥'
            Language.VIETNAMESE -> '₫'
            Language.ARABIC -> '﷼'
            else -> '€'
        }

    private fun symbolKeys(text: String, units: Float = 1f): List<Key> =
        text.map { Key.character(it.toString(), units, Alternates.symbol(it)) }

    fun rows(
        language: Language,
        page: KeyPage,
        shift: ShiftState,
        switchLabel: String,
        returnLabel: String?,
    ): List<KeyRow> {
        val delete = Key(KeyAction.Delete, "delete", KeyIcon.DELETE, units = 1.3f)
        val punctuation = when (language) {
            Language.ARABIC -> ".،؟!'"
            Language.CHINESE -> "。，？！'"
            Language.JAPANESE -> "。、？！'"
            else -> ".,?!'"
        }
        val rows = mutableListOf<KeyRow>()
        when (page) {
            KeyPage.LETTERS -> {
                val shifted = shift != ShiftState.OFF
                val letters =
                    letterRows(language).map { row ->
                        row.map { character ->
                            var text = character.toString()
                            if (shifted) {
                                if (language == Language.KOREAN) {
                                    text = (Alternates.korean[character] ?: character).toString()
                                } else if (language == Language.ARABIC) {
                                    text = Alternates.letters(character, language, false).firstOrNull() ?: text
                                } else if (language == Language.JAPANESE) {
                                    text = Alternates.katakana(character)
                                } else if (text.uppercase().length == 1) {
                                    text = text.uppercase()
                                }
                            }
                            Key.character(
                                text,
                                alternates =
                                    if (character.isLetter()) Alternates.letters(character, language, shifted)
                                    else Alternates.symbol(character),
                            )
                        }
                    }
                val shiftIcon =
                    when (shift) {
                        ShiftState.LOCKED -> KeyIcon.CAPS_LOCK
                        ShiftState.ONCE -> KeyIcon.SHIFT_ON
                        ShiftState.OFF -> KeyIcon.SHIFT
                    }
                rows += KeyRow(center = letters[0])
                rows += KeyRow(center = letters[1])
                rows +=
                    KeyRow(
                        leading = listOf(Key(KeyAction.Shift, "shift", shiftIcon, units = 1.3f)),
                        center = letters[2],
                        trailing = listOf(delete),
                    )
            }
            KeyPage.NUMBERS -> {
                rows += KeyRow(center = symbolKeys("1234567890"))
                rows += KeyRow(center = symbolKeys("-/:;()" + currency(language) + "&@\""))
                rows +=
                    KeyRow(
                        leading = listOf(Key(KeyAction.Page(KeyPage.SYMBOLS), "#+=", units = 1.3f)),
                        center = symbolKeys(punctuation, 1.4f),
                        trailing = listOf(delete),
                    )
            }
            KeyPage.SYMBOLS -> {
                val others = "$₩€¥".filter { it != currency(language) }.take(3)
                rows += KeyRow(center = symbolKeys("[]{}#%^*+="))
                rows += KeyRow(center = symbolKeys("_\\|~<>$others•"))
                rows +=
                    KeyRow(
                        leading = listOf(Key(KeyAction.Page(KeyPage.NUMBERS), "123", units = 1.3f)),
                        center = symbolKeys(punctuation, 1.4f),
                        trailing = listOf(delete),
                    )
            }
        }

        val lettersLabel = language.lettersLabel
        val leading =
            listOf(
                if (page == KeyPage.LETTERS) Key(KeyAction.Page(KeyPage.NUMBERS), "123", units = 1.25f)
                else Key(KeyAction.Page(KeyPage.LETTERS), lettersLabel, units = 1.25f),
                Key(KeyAction.SwitchLanguage, switchLabel, units = 1.25f),
            )
        val enter =
            Key(KeyAction.Enter, returnLabel ?: "return", if (returnLabel == null) KeyIcon.RETURN else null, units = 2.5f)
        rows +=
            KeyRow(
                leading = leading,
                center = listOf(Key(KeyAction.Space, language.displayName, fills = true)),
                trailing = listOf(enter),
            )
        return rows
    }

    enum class ReturnKind { GO, SEARCH, SEND, DONE, NEXT, JOIN }

    /** The word on the return key for what the field does with it. */
    fun returnLabel(kind: ReturnKind, language: Language): String {
        val words =
            when (language) {
                Language.KOREAN -> listOf("이동", "검색", "보내기", "완료", "다음", "가입")
                Language.ENGLISH -> listOf("go", "search", "send", "done", "next", "join")
                Language.SPANISH -> listOf("ir", "buscar", "enviar", "listo", "siguiente", "unirse")
                Language.FRENCH -> listOf("accéder", "rechercher", "envoyer", "terminé", "suivant", "rejoindre")
                Language.GERMAN -> listOf("Öffnen", "Suchen", "Senden", "Fertig", "Weiter", "Verbinden")
                Language.ITALIAN -> listOf("vai", "cerca", "invia", "fine", "avanti", "accedi")
                Language.PORTUGUESE -> listOf("ir", "buscar", "enviar", "ok", "seguinte", "entrar")
                Language.DUTCH -> listOf("ga", "zoek", "stuur", "gereed", "volgende", "deelnemen")
                Language.ARABIC -> listOf("انتقال", "بحث", "إرسال", "تم", "التالي", "انضمام")
                Language.GREEK -> listOf("Μετάβαση", "Αναζήτηση", "Αποστολή", "Τέλος", "Επόμενο", "Σύνδεση")
                Language.POLISH -> listOf("Idź", "Szukaj", "Wyślij", "Gotowe", "Dalej", "Dołącz")
                Language.VIETNAMESE -> listOf("Đi", "Tìm", "Gửi", "Xong", "Tiếp", "Tham gia")
                Language.JAPANESE -> listOf("移動", "検索", "送信", "完了", "次へ", "参加")
                Language.CHINESE -> listOf("前往", "搜索", "发送", "完成", "下一步", "加入")
            }
        return words[kind.ordinal]
    }
}
