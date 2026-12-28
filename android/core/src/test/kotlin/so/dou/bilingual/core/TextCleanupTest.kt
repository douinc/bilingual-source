package so.dou.bilingual.core

import kotlin.test.Test
import kotlin.test.assertEquals

class TextCleanupTest {
    @Test
    fun dropsOnlyTheLastFullStop() {
        assertEquals("응 알겠어. 내일 봐", TextCleanup.dropFinalStop("응 알겠어. 내일 봐."))
        assertEquals("See you tomorrow", TextCleanup.dropFinalStop("See you tomorrow."))
        assertEquals("じゃあね", TextCleanup.dropFinalStop("じゃあね。"))
        assertEquals("진짜?", TextCleanup.dropFinalStop("진짜?"))
        assertEquals("음...", TextCleanup.dropFinalStop("음..."))
        assertEquals("", TextCleanup.dropFinalStop(""))
    }

    @Test
    fun keepsTheFullStopWhenAsked() {
        assertEquals("내일 봐.", TextCleanup.finish(" 내일  봐. ", fullStop = true))
        assertEquals("내일 봐", TextCleanup.finish(" 내일  봐. ", fullStop = false))
    }

    @Test
    fun aSpokenFullStopStillWrites() {
        val lexicon = Lexicon(listOf(Language.KOREAN, Language.ENGLISH))
        assertEquals("네.", lexicon.apply(TextCleanup.finish("네 마침표.", fullStop = false)))
    }
}
