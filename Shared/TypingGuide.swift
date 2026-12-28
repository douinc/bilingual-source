extension Array where Element == Language {
    var typingGuide: String {
        var hints = [UIStrings.text("ui_dictate_in_either_language_switch_layouts_with") + " " + switchLabel]
        if contains(.japanese) { hints.append(UIStrings.text("ui_hold_kana_for_variants_use_shift_for")) }
        if contains(.chinese) { hints.append(UIStrings.text("ui_dictate_chinese_characters_the_chinese_layout_types")) }
        if contains(.vietnamese) { hints.append(UIStrings.text("ui_hold_a_vowel_for_tone_marks")) }
        return hints.joined(separator: " ")
    }
}
