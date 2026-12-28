import SwiftUI

/// What the keyboard reads each time it appears: its two languages and how it types.
struct KeyboardSettingsView: View {
    @State private var first = SharedSettings.languages[0]
    @State private var second = SharedSettings.languages[1]
    @State private var haptics = SharedSettings.hapticStrength
    @State private var player = Haptics()
    @State private var clicks = SharedSettings.keyClicks
    @State private var autoCapitalize = SharedSettings.autoCapitalize
    @State private var periodShortcut = SharedSettings.periodShortcut
    @State private var inKeyboard = SharedSettings.inKeyboardDictation
    @State private var tiny = SharedSettings.tinyInKeyboard

    var body: some View {
        Form {
            Section {
                Picker(UIStrings.text("ui_primary"), selection: $first) {
                    ForEach(Language.allCases) { Text($0.name).tag($0) }
                }
                .accessibilityIdentifier("primaryLanguage")
                Picker(UIStrings.text("ui_secondary"), selection: $second) {
                    ForEach(Language.allCases) { Text($0.name).tag($0) }
                }
                .accessibilityIdentifier("secondaryLanguage")
            } header: {
                Text(UIStrings.text("ui_languages"))
            } footer: {
                Text([first, second].typingGuide + " " + UIStrings.text("ui_the_keyboard_remembers_the_last_language_you"))
            }

            Section {
                Picker(UIStrings.text("ui_haptic_feedback"), selection: $haptics) {
                    Text(UIStrings.text("ui_off")).tag(HapticStrength.off)
                    Text(UIStrings.text("ui_light")).tag(HapticStrength.light)
                    Text(UIStrings.text("ui_medium")).tag(HapticStrength.medium)
                    Text(UIStrings.text("ui_strong")).tag(HapticStrength.strong)
                }
                .accessibilityIdentifier("hapticStrength")
                Toggle(UIStrings.text("ui_key_sounds"), isOn: $clicks)
            } header: {
                Text(UIStrings.text("ui_feedback"))
            } footer: {
                Text(UIStrings.text("ui_key_sounds_also_follow_settings_sounds_haptics"))
            }

            Section {
                Toggle(UIStrings.text("ui_dictate_without_the_app"), isOn: $inKeyboard)
                    .accessibilityIdentifier("inKeyboardDictation")
                if inKeyboard {
                    Picker(UIStrings.text("ui_model"), selection: $tiny) {
                        Text(EngineID.tinyASR.title).tag(true)
                        Text("Nano").tag(false)
                    }
                    .accessibilityIdentifier("keyboardModel")
                }
            } header: {
                Text(UIStrings.text("ui_dictation"))
            } footer: {
                Text(UIStrings.text("ui_when_the_app_s_microphone_session_is"))
            }

            Section(UIStrings.text("ui_typing")) {
                Toggle(UIStrings.text("ui_capitalise_sentences"), isOn: $autoCapitalize)
                Toggle(UIStrings.text("ui_double_space_for_a_full_stop"), isOn: $periodShortcut)
            }

            Section {
                NavigationLink(UIStrings.text("ui_bar_buttons")) { BarButtonsView() }
                    .accessibilityIdentifier("barButtons")
                NavigationLink(UIStrings.text("ui_saved_phrases")) { PhrasesView() }
                    .accessibilityIdentifier("phrases")
            }

            Section {
            } footer: {
                Text(UIStrings.text("ui_key_help_ios"))
            }
        }
        .gardenList()
        .navigationTitle(UIStrings.text("ui_keyboard"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: first) { old, new in
            // Choosing the other one's language swaps the two.
            if new == second { second = old }
            save()
        }
        .onChange(of: second) { old, new in
            if new == first { first = old }
            save()
        }
        .onChange(of: haptics) { _, value in
            SharedSettings.hapticStrength = value
            // Let the choice be felt.
            player.strength = value
            player.tap()
        }
        .onChange(of: clicks) { _, value in SharedSettings.keyClicks = value }
        .onChange(of: autoCapitalize) { _, value in SharedSettings.autoCapitalize = value }
        .onChange(of: periodShortcut) { _, value in SharedSettings.periodShortcut = value }
        .onChange(of: inKeyboard) { _, value in SharedSettings.inKeyboardDictation = value }
        .onChange(of: tiny) { _, value in SharedSettings.tinyInKeyboard = value }
    }

    private func save() {
        guard first != second else { return }
        SharedSettings.languages = [first, second]
        // TinyASR may need another model for them.
        Task { await EngineManager.shared.refresh() }
    }
}
