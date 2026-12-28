import SwiftUI

struct OnboardingView: View {
    let finish: () -> Void

    private enum Step: Int, CaseIterable { case languages, dictionary, emoji, challenge, about }
    @State private var step = Step.languages
    @State private var pair = SharedSettings.languages
    /// How many of the emoji step's three are lit: they light up one by one, as when read aloud.
    @State private var lit = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var headingFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 24) {
                    switch step {
                    case .languages:
                        introduction(UIStrings.text("ui_choose_your_languages"),
                                     UIStrings.text("ui_choose_two_of_14_languages") + " " + pair.typingGuide)
                        VStack(spacing: 0) {
                            languagePicker(UIStrings.text("ui_primary"), index: 0)
                            Divider()
                            languagePicker(UIStrings.text("ui_secondary"), index: 1)
                        }
                        .padding(.horizontal, 20)
                        .gardenPanel()
                    case .dictionary:
                        let shortcut = EmojiCatalog.table(for: pair[0]).preset(for: "❤️") ?? Lexicon.emojiPresets(for: pair[0])[0]
                        introduction(UIStrings.text("ui_make_words_your_own"),
                                     UIStrings.text("ui_try_this_voice_emoji_in_your_first"))
                        HStack {
                            example(UIStrings.text("ui_when_i_say"), shortcut.spoken[0])
                            Spacer()
                            Image(systemName: "arrow.right").foregroundStyle(Color.botanical)
                            Spacer()
                            example(UIStrings.text("ui_write"), shortcut.written)
                        }
                        .padding(20)
                        .gardenPanel()
                        Text(UIStrings.text("ui_use_try_it_in_dictionary_to_check"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    case .emoji:
                        let sequence = EmojiCatalog.riddles[10]
                        introduction(UIStrings.text("ui_say_an_emoji"), UIStrings.text("ui_say_an_emoji_detail"))
                        VStack(spacing: 14) {
                            HStack(spacing: 14) {
                                ForEach(Array(sequence.enumerated()), id: \.offset) { position, symbol in
                                    Text(symbol)
                                        .font(.system(size: 52))
                                        .saturation(position < lit ? 1 : 0)
                                        .opacity(position < lit ? 1 : 0.3)
                                        .animation(reduceMotion ? nil : .spring(duration: 0.35), value: lit)
                                }
                            }
                            .accessibilityHidden(true)
                            Text(sequence.compactMap { EmojiCatalog.table(for: pair[0]).line(for: $0)?.spoken.first }
                                .joined(separator: " · "))
                                .font(.headline)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(20)
                        .gardenPanel()
                        .task {
                            // Shown lit to someone who asked for less motion.
                            lit = reduceMotion ? sequence.count : 0
                            while !reduceMotion, !Task.isCancelled {
                                try? await Task.sleep(for: .milliseconds(900))
                                lit = lit >= sequence.count ? 0 : lit + 1
                            }
                        }
                        Text(UIStrings.text("ui_emoji_games_hint"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    case .challenge:
                        introduction(UIStrings.text("ui_voice_is_faster"), UIStrings.text("ui_voice_is_faster_detail"))
                        VStack(alignment: .leading, spacing: 8) {
                            Label(UIStrings.text("ui_speed_challenge"), systemImage: "bolt")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.botanical)
                            Text(Passage.all(for: pair)[0].text)
                                .font(.headline)
                                .lineSpacing(3)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                        .gardenPanel()
                    case .about:
                        introduction(UIStrings.text("ui_offline_by_design"),
                                     UIStrings.text("ui_download_a_speech_model_once_then_dictate"))
                        VStack(spacing: 6) {
                            Text(UIStrings.text("ui_found_a_bug_or_need_help"))
                            Link(destination: URL(string: "mailto:team@dou.so")!) {
                                Label("team@dou.so", systemImage: "envelope")
                                    .font(.headline)
                                    .frame(minHeight: 44)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(16)
                        .gardenPanel()
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 28)
                .id(step)
                .transition(.asymmetric(insertion: .opacity.animation(.easeIn(duration: 0.18).delay(0.14)),
                                        removal: .opacity.animation(.easeOut(duration: 0.14))))
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .scrollBounceBehavior(.basedOnSize)

            Button(action: advance) {
                Text(step == .about ? UIStrings.text("ui_get_started") : UIStrings.text("ui_continue"))
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .foregroundStyle(Color.gardenBackground)
                    .background(Color.botanical, in: Capsule())
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            Meadow(showFerns: step != .languages, showFlowers: step == .about)
        }
        .ignoresSafeArea(.container, edges: .bottom)
        .background(Color.gardenBackground.ignoresSafeArea())
        .onChange(of: step) { headingFocused = true }
    }

    private var header: some View {
        HStack {
            if step != .languages {
                Button(UIStrings.text("ui_back"), systemImage: "chevron.left") {
                    withAnimation(.easeInOut(duration: 0.4)) {
                        step = Step(rawValue: step.rawValue - 1) ?? .languages
                    }
                }
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
            }
            Spacer()
            Button(UIStrings.text("ui_skip")) {
                SharedSettings.languages = pair
                finish()
            }
            .frame(minWidth: 44, minHeight: 44)
        }
        .padding(.horizontal, 20)
        .overlay {
            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.self) { item in
                    Capsule().fill(Color.botanical.opacity(item.rawValue <= step.rawValue ? 1 : 0.16))
                        .frame(width: 26, height: 5)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(UIStrings.text("ui_step") + " \(step.rawValue + 1)/\(Step.allCases.count)")
        }
    }

    private func introduction(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Image("BilingualLeaves")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                Text("Bilingual").font(.headline)
            }
            Text(title)
                .font(.system(.largeTitle, design: .serif, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($headingFocused)
            Text(detail)
                .foregroundStyle(Color.primary.opacity(0.75))
                .lineSpacing(3)
        }
        .foregroundStyle(Color.botanical)
        .multilineTextAlignment(.center)
    }

    private func languagePicker(_ label: String, index: Int) -> some View {
        let selection = Binding(get: { pair[index] }, set: { language in
            if language == pair[1 - index] { pair.swapAt(0, 1) }
            else { pair[index] = language }
        })
        return HStack {
            Text(label).font(.headline)
            Spacer()
            Picker(label, selection: selection) {
                ForEach(Language.allCases) { Text($0.name).tag($0) }
            }
            .labelsHidden()
            .accessibilityIdentifier(index == 0 ? "Primary" : "Secondary")
        }
        .frame(minHeight: 64)
    }

    private func example(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.subheadline).foregroundStyle(.secondary)
            Text(value).font(.headline)
        }
    }

    private func advance() {
        withAnimation(.easeInOut(duration: 0.4)) {
            switch step {
            case .languages:
                SharedSettings.languages = pair
                step = .dictionary
            case .dictionary: step = .emoji
            case .emoji: step = .challenge
            case .challenge: step = .about
            case .about: finish()
            }
        }
    }
}
