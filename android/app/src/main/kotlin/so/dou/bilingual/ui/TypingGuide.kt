package so.dou.bilingual.ui

import so.dou.bilingual.R
import so.dou.bilingual.core.Language
import so.dou.bilingual.core.switchLabel
import so.dou.bilingual.uiText

val List<Language>.typingGuide: String
    get() = buildString {
        append(uiText(R.string.ui_dictate_in_either_language_switch_layouts_with) + " " + switchLabel)
        if (Language.JAPANESE in this@typingGuide) append(" " + uiText(R.string.ui_hold_kana_for_variants_use_shift_for))
        if (Language.CHINESE in this@typingGuide) append(" " + uiText(R.string.ui_dictate_chinese_characters_the_chinese_layout_types))
        if (Language.VIETNAMESE in this@typingGuide) append(" " + uiText(R.string.ui_hold_a_vowel_for_tone_marks))
    }
