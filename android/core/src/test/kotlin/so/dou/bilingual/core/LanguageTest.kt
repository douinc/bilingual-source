package so.dou.bilingual.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class LanguageTest {
    @Test
    fun preferencesRespectOrderAndSavedChoices() {
        val tags = listOf("ru", "zh-Hant-TW", "zh_CN", "ja-JP", "en-US")
        val pair = Language.preferredPair(tags)
        assertEquals(listOf(Language.CHINESE, Language.JAPANESE), pair)
        assertEquals(listOf(Language.PORTUGUESE, Language.ENGLISH), Language.preferredPair(listOf("pt-BR")))
        assertEquals(listOf(Language.ENGLISH, Language.KOREAN), Language.preferredPair(emptyList()))
        assertEquals(listOf(Language.SPANISH, Language.FRENCH), Language.pair(listOf("spanish", "french"), pair))
        assertEquals(pair, Language.pair(listOf("korean", "korean"), pair))
        assertEquals(Language.ENGLISH, Language.defaultPair.compactHint)
        assertEquals(Language.JAPANESE, listOf(Language.JAPANESE, Language.ENGLISH).compactHint)
    }

    @Test
    fun modelLanguagesHaveLayoutsAndAcceptTheirScripts() {
        val codes = "ar de el en es fr it ja ko nl pl pt vi zh".split(" ")
        assertEquals(codes, Language.entries.map { it.code }.sorted())
        val samples = "العربية Über Ελληνικά hello España français città 日本語 한국어 één Łódź coração Việt 中文".split(" ")
        for ((code, sample) in codes.zip(samples)) {
            val language = Language.entries.single { it.code == code }
            assertFalse(Scripts.hasOtherScript(sample, listOf(language)), sample)
            val rows = KeyboardLayout.rows(language, KeyPage.LETTERS, ShiftState.OFF, "A/B", null)
            assertEquals(4, rows.size)
            assertEquals(KeyAction.SwitchLanguage, rows.last().leading.last().action)
            val keys = rows.take(3).flatMap { it.center }.flatMap { it.alternates + it.label }
            val required = mapOf("ar" to "أضظة", "el" to "άςω", "pl" to "ąćęłńóśźż", "vi" to "đắệởữ", "ja" to "あがっんぴ")
            for (letter in required[code].orEmpty()) assertTrue(letter.toString() in keys, "$code $letter")
        }
        assertTrue(Scripts.hasOtherScript("かな", listOf(Language.CHINESE)))
        assertTrue(Scripts.hasOtherScript("漢字", Language.defaultPair))
        assertTrue(Scripts.hasOtherScript("العربية", Language.defaultPair))
        assertEquals("ア", Alternates.katakana('あ'))
    }
}
