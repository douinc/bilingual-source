package so.dou.bilingual.core

import kotlin.test.Test
import kotlin.test.assertEquals

class HangulTest {
    /** Types the keys and returns the text, the way the keyboard applies each step. "<" is delete. */
    private fun type(keys: String): String {
        val composer = HangulComposer()
        var text = ""
        for (key in keys) {
            if (key == '<') {
                val step = composer.backspace()
                if (step != null) {
                    text = text.dropLast(1) + step.composing
                } else if (text.isNotEmpty()) {
                    text = text.dropLast(1)
                }
                continue
            }
            if (!HangulComposer.isJamo(key)) {
                composer.reset()
                text += key
                continue
            }
            val before = composer.composing
            val step = composer.input(key)
            text = text.dropLast(before.length) + step.committed + step.composing
        }
        return text
    }

    private fun check(keys: String, want: String) = assertEquals(want, type(keys), keys)

    @Test
    fun syllables() {
        check("ㅇㅏㄴㄴㅕㅇㅎㅏㅅㅔㅇㅛ", "안녕하세요")
        check("ㄱㅏㄱㅏ", "가가")
        check("ㄱㅏㄱㄱㅏ", "각가")
        check("ㄷㅏㄹㄱ", "닭")
        check("ㄷㅏㄹㄱㅏ", "달가")
        check("ㄷㅏㄹㄱㅇㅣ", "닭이")
        check("ㅇㅗㅏ", "와")
        check("ㅇㅜㅓㄴ", "원")
        check("ㅇㅡㅣㅅㅏ", "의사")
        check("ㄱㄱ", "ㄱㄱ")
        check("ㅋㅋㅋ", "ㅋㅋㅋ")
        check("ㅏㅏ", "ㅏㅏ")
        check("ㅗㅏ", "ㅘ")
        check("ㄲㅏㄲ", "깎")
        check("ㅇㅣㅆㄷㅏ", "있다")
        check("ㄱㅏㅃ", "가ㅃ")
        check("ㅇㅓㅂㅅㅇㅓ", "없어")
        check("ㅇㅓㅂㅅㄷㅏ", "없다")
        check("ㅎㅏㄴ ㄱㅡㄹ", "한 글")
        check("ㅁㅣㅌㅣㅇ", "미팅")
        check("ㄷㅏㄹㄱ<", "달")
        check("ㄷㅏㄹㄱ<<", "다")
        check("ㄷㅏㄹㄱ<<<", "ㄷ")
        check("ㄷㅏㄹㄱ<<<<", "")
        check("ㅇㅗㅏ<", "오")
        check("ㄱㅏㄴㅏ<", "가ㄴ")
        check("ㄱㅏㄴㅏ<<", "가")
        check("ㄱㅏ ㄴ<<", "가")
        check("ㅇㅙ", "왜")
        check("ㄱㅗㅐㄴ", "괜")
        check("ㅂㅞㄹㄱ", "뷁")
    }
}
