import SwiftUI

/// What to say for an emoji, in each of the user's languages.
private struct EmojiAnswer: View {
    let symbol: String
    let languages: [Language]

    var body: some View {
        VStack(spacing: 8) {
            ForEach(languages) { language in
                if let line = EmojiCatalog.table(for: language).line(for: symbol) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(language.name).font(.caption).foregroundStyle(.secondary)
                        Text(line.spoken[0]).font(.headline)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.botanical.opacity(0.09), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
    }
}

private struct Verdict: View {
    let right: Bool

    var body: some View {
        Label(right ? UIStrings.text("ui_you_got_it") : UIStrings.text("ui_now_you_know"),
              systemImage: right ? "checkmark.circle.fill" : "lightbulb.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(right ? Color.botanical : Color(red: 0.68, green: 0.33, blue: 0.15))
            .accessibilityIdentifier("emojiVerdict")
    }
}

// MARK: - Learnmoji

/// A few emoji a day to name aloud: the ones that are due again, then new ones. One emoji
/// and one thing to do at a time; `EmojiDeck` decides when each comes back.
struct EmojiLearnView: View {
    @Environment(\.dismiss) private var dismiss
    private let languages = SharedSettings.languages
    @State private var queue: [String] = []
    @State private var index = 0
    @State private var revealed = false
    @State private var guess = ""
    @State private var right = false
    @State private var savedWords = false
    @State private var deck = EmojiStore.deck

    var body: some View {
        VStack(spacing: 16) {
            if index < queue.count {
                ProgressView(value: Double(index), total: Double(queue.count))
                    .tint(Color.botanical)
                ScrollView {
                    question(queue[index]).frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                actions(queue[index])
            } else {
                finished
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.gardenBackground)
        .navigationTitle(UIStrings.text("ui_learnmoji"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if queue.isEmpty { queue = EmojiStore.queue() } }
    }

    @ViewBuilder
    private func question(_ symbol: String) -> some View {
        VStack(spacing: 14) {
            Text(symbol)
                .font(.system(size: 120))
                .padding(.top, 24)
                .accessibilityIdentifier("learnSymbol")
            if revealed {
                Verdict(right: right)
                if !guess.isEmpty {
                    Text(UIStrings.text("ui_heard") + " " + guess).font(.footnote).foregroundStyle(.secondary)
                }
                EmojiAnswer(symbol: symbol, languages: languages)
                if savedWords {
                    Label(UIStrings.text("ui_saved"), systemImage: "checkmark").font(.subheadline)
                } else if let mine = ownCommand {
                    Button(UIStrings.text("ui_use_my_words") + " “\(mine)”") {
                        SharedSettings.lexiconEntries = SharedSettings.lexiconEntries.saying(mine, writes: symbol)
                        savedWords = true
                    }
                    .font(.subheadline)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("learnUseMyWords")
                }
            } else {
                Text(UIStrings.text("ui_how_would_you_say_it"))
                    .font(.system(.title2, design: .serif, weight: .semibold))
                Text(UIStrings.text("ui_guess_in_either_language"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    @ViewBuilder
    private func actions(_ symbol: String) -> some View {
        if revealed {
            wideButton(UIStrings.text("ui_next")) { next(symbol) }
                .accessibilityIdentifier("learnNext")
        } else {
            VoiceButton { result in
                guess = result.text
                right = EmojiGame.isGuess(result.text, for: symbol, lexicon: Lexicon.current, languages: languages)
                revealed = true
            }
            Button(UIStrings.text("ui_show_answer")) { revealed = true }
                .frame(minHeight: 44)
                .accessibilityIdentifier("learnShow")
        }
    }

    /// A wrong guess as a command of the user's own: "puppy eyes" is "puppy eyes emoji".
    private var ownCommand: String? {
        let bare = guess.trimmingCharacters(in: CharacterSet(charactersIn: ".。!?！？,，、 "))
        guard !right, !bare.isEmpty, EmojiGame.emoji(in: bare).isEmpty else { return nil }
        let language = EmojiGame.language(of: bare, in: languages)
        let affix = Lexicon.normalize(EmojiCatalog.command("", in: language)).trimmingCharacters(in: .whitespaces)
        return Lexicon.normalize(bare).contains(affix) ? bare : EmojiCatalog.command(bare, in: language)
    }

    private var finished: some View {
        VStack(spacing: 14) {
            Spacer()
            Text("🌱").font(.system(size: 72))
            Text(UIStrings.text("ui_done_for_today"))
                .font(.system(.title, design: .serif, weight: .semibold))
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("learnFinished")
            Text(UIStrings.text("ui_streak") + " \(deck.streak(on: EmojiGame.day()))").font(.headline).monospacedDigit()
            Text(UIStrings.text("ui_emoji_you_know") + " \(deck.known)").font(.headline).monospacedDigit()
            Text(UIStrings.text("ui_learnmoji_how"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
            wideButton(UIStrings.text("ui_done")) { dismiss() }
            Button(UIStrings.text("ui_learn_more")) {
                queue = EmojiStore.queue(more: true)
                index = 0
            }
            .frame(minHeight: 44)
            .accessibilityIdentifier("learnMore")
        }
    }

    private func wideButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Color.forest, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func next(_ symbol: String) {
        let day = EmojiGame.day()
        // Their own words for it now write it: that is knowing it.
        let knows = right || savedWords
        deck.answer(symbol, right: knows, day: day)
        // A miss is asked once more before the day is done.
        if !knows { queue.append(symbol) }
        index += 1
        if index >= queue.count { deck.finish(day: day) }
        EmojiStore.deck = deck
        revealed = false
        guess = ""
        right = false
        savedWords = false
    }
}

// MARK: - Read aloud

/// A row of emoji to dictate in order. Each one is grey until it is said, then it lights up.
struct EmojiRiddleView: View {
    @EnvironmentObject private var session: DictationSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let languages = SharedSettings.languages
    @State private var index = EmojiStore.riddle
    @State private var lit = 0
    /// How many were lit when the dictation that is running began.
    @State private var base = 0
    @State private var hint = false
    @State private var clock = RiddleClock()

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if index < EmojiCatalog.riddles.count {
                    let sequence = EmojiCatalog.riddles[index]
                    Text("\(index + 1)/\(EmojiCatalog.riddles.count)")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    if lit < sequence.count {
                        HStack(spacing: 8) {
                            ForEach(Array(sequence.enumerated()), id: \.offset) { position, symbol in
                                let on = position < lit
                                Text(symbol)
                                    .font(.system(size: sequence.count > 4 ? 46 : 58))
                                    .saturation(on ? 1 : 0)
                                    .opacity(on ? 1 : 0.3)
                                    .scaleEffect(on ? 1 : 0.86)
                                    .animation(reduceMotion ? nil : .spring(duration: 0.35), value: lit)
                                    .accessibilityLabel(symbol)
                                    .accessibilityValue(on ? UIStrings.text("ui_you_got_it") : "")
                                    .accessibilityIdentifier("riddle-\(position)-\(on ? "on" : "off")")
                            }
                        }
                        .padding(.vertical, 18)
                        .frame(maxWidth: .infinity)
                        .gardenPanel(radius: 26)
                        RunningTime(seconds: { clock.seconds($0) }, running: session.phase == .recording)
                        Text(UIStrings.text("ui_riddle_intro"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    if lit >= sequence.count {
                        Verdict(right: true)
                        ReplayCard(replay: replay(sequence), message: message(sequence))
                        Button(UIStrings.text("ui_next")) { next() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .accessibilityIdentifier("riddleNext")
                    } else {
                        VoiceButton { result in hear(result.text, sequence) }
                        Button(UIStrings.text("ui_skip")) { next() }
                            .frame(minHeight: 44)
                    }
                    DisclosureGroup(UIStrings.text("ui_how_to_say_it"), isExpanded: $hint) {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(languages) { language in
                                Text(sequence.compactMap { EmojiCatalog.table(for: language).line(for: $0)?.spoken.first }
                                    .joined(separator: " · "))
                                    .font(.subheadline)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(.top, 6)
                    }
                    .padding(16)
                    .gardenPanel()
                    .accessibilityIdentifier("riddleHint")
                } else {
                    Text("🎉").font(.system(size: 80))
                    Text(UIStrings.text("ui_all_riddles_done"))
                        .font(.system(.title2, design: .serif, weight: .semibold))
                        .multilineTextAlignment(.center)
                    Button(UIStrings.text("ui_start_over")) {
                        index = 0
                        EmojiStore.riddle = 0
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .background(Color.gardenBackground)
        .navigationTitle(UIStrings.text("ui_read_aloud"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: session.phase) { _, phase in
            if phase == .recording {
                base = lit
                clock.start()
            } else {
                clock.stop()
            }
        }
        // The text shown while speaking has been through the dictionary: emoji light up live.
        .onChange(of: session.partialText) { _, text in
            guard index < EmojiCatalog.riddles.count, !text.isEmpty else { return }
            hear(text, EmojiCatalog.riddles[index])
        }
    }

    /// From the start in one go, or on from where the last try stopped.
    private func hear(_ text: String, _ sequence: [String]) {
        let said = EmojiGame.emoji(in: text)
        let start = min(base, sequence.count)
        lit = max(lit, EmojiGame.lit(sequence, said: said), start + EmojiGame.lit(Array(sequence[start...]), said: said))
        clock.light(lit)
    }

    private func replay(_ sequence: [String]) -> Replay {
        let table = EmojiCatalog.table(for: languages.first ?? .english)
        return Replay(game: .emoji(symbols: sequence, phrases: sequence.map { table.line(for: $0)?.spoken.first ?? $0 }, lit: clock.lit),
                      labels: Replay.Labels(title: UIStrings.text("ui_read_aloud"), verdict: UIStrings.text("ui_you_got_it")))
    }

    private func message(_ sequence: [String]) -> String {
        [sequence.joined() + " " + Replay.milliseconds(clock.lit.last ?? 0) + " s",
         "https://bilingual.dou.so"].joined(separator: "\n")
    }

    private func next() {
        index += 1
        EmojiStore.riddle = index
        lit = 0
        base = 0
        hint = false
        clock = RiddleClock()
    }
}

// MARK: - Speed challenge

/// Say a few lines of literature, then type them: how much faster the user's voice is than their thumbs.
struct SpeedChallengeView: View {
    @EnvironmentObject private var session: DictationSession
    private let languages = SharedSettings.languages
    /// Other lines each day.
    @State private var number = max(0, EmojiGame.day())
    @State private var spoken: DictationResult?
    @State private var typed = ""
    @State private var typingBegan: Date?
    @State private var typedSeconds: Double?
    /// How much was typed when, for the replay.
    @State private var steps: [Replay.Step] = []
    @State private var speakingBegan: Date?
    @FocusState private var typing: Bool

    private var passage: Passage {
        let all = Passage.all(for: languages)
        return all[number % all.count]
    }
    private var sentence: String { passage.text }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let spoken, let typedSeconds {
                    result(spoken.audioSeconds, typedSeconds)
                    stat(UIStrings.text("ui_speaking"), spoken.audioSeconds,
                         accuracy: EmojiGame.accuracy(target: sentence, said: spoken.text))
                    stat(UIStrings.text("ui_typing"), typedSeconds, accuracy: EmojiGame.accuracy(target: sentence, said: typed))
                } else {
                    Text(spoken == nil ? UIStrings.text("ui_speed_intro") : UIStrings.text("ui_now_type_it"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    VStack(alignment: .leading, spacing: 12) {
                        lines
                            .font(.system(.title3, design: .monospaced, weight: .medium))
                            .lineSpacing(6)
                            .accessibilityIdentifier("speedSentence")
                        Text(passage.source)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                    .gardenPanel()
                    if spoken != nil {
                        RunningTime(seconds: { now in typingBegan.map { now.timeIntervalSince($0) } ?? 0 }, running: typingBegan != nil)
                        TextField(UIStrings.text("ui_type_the_sentence"), text: $typed, axis: .vertical)
                            .lineLimit(3...6)
                            .autocorrectionDisabled()
                            .focused($typing)
                            .padding(14)
                            .gardenPanel()
                            .accessibilityIdentifier("speedField")
                        HStack {
                            Button(UIStrings.text("ui_try_again")) { restart() }
                            Spacer()
                            Button(UIStrings.text("ui_done")) { finishTyping() }
                                .disabled(typed.isEmpty)
                                .accessibilityIdentifier("speedDone")
                        }
                        .frame(minHeight: 44)
                    } else {
                        RunningTime(seconds: { now in speakingBegan.map { now.timeIntervalSince($0) } ?? 0 }, running: speakingBegan != nil)
                        VoiceButton { result in
                            spoken = result
                            typing = true
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.gardenBackground)
        .navigationTitle(UIStrings.text("ui_speed_challenge"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: session.phase) { _, phase in
            speakingBegan = phase == .recording && spoken == nil ? Date() : nil
        }
        .onChange(of: typed) { _, text in
            if typingBegan == nil, !text.isEmpty { typingBegan = Date() }
            if typedSeconds == nil, let typingBegan {
                steps.append(Replay.Step(time: Date().timeIntervalSince(typingBegan), count: min(text.count, sentence.count)))
            }
            // The whole sentence is there: stop the clock without waiting for Done.
            if typedSeconds == nil, EmojiGame.accuracy(target: sentence, said: text) >= 0.97 { finishTyping() }
        }
    }

    /// The lines, lit as far as they are typed.
    private var lines: Text {
        guard spoken != nil else { return Text(sentence) }
        let done = min(typed.count, sentence.count)
        var text = AttributedString(sentence)
        let end = text.index(text.startIndex, offsetByCharacters: done)
        text[end...].foregroundColor = .secondary.opacity(0.6)
        return Text(text)
    }

    private func stat(_ label: String, _ seconds: Double, accuracy: Double) -> some View {
        HStack {
            Text(label).font(.headline)
            Spacer()
            Text(Replay.milliseconds(seconds) + " s · \(Int((accuracy * 100).rounded()))%")
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .gardenPanel()
    }

    @ViewBuilder
    private func result(_ speaking: Double, _ typing: Double) -> some View {
        let byVoice = typing >= speaking
        let ratio = byVoice ? typing / max(speaking, 0.1) : speaking / max(typing, 0.1)
        let headline = String(format: "%.1f×", ratio)
        let label = byVoice ? UIStrings.text("ui_faster_by_voice") : UIStrings.text("ui_faster_by_typing")
        let detail = [UIStrings.text("ui_speaking"), Replay.milliseconds(speaking), "s ·",
                      UIStrings.text("ui_typing"), Replay.milliseconds(typing), "s"].joined(separator: " ")
        ReplayCard(
            replay: Replay(
                game: .speed(passage: sentence, source: passage.source, speaking: speaking, typing: typing, typed: steps),
                labels: Replay.Labels(title: UIStrings.text("ui_speed_challenge"), speaking: UIStrings.text("ui_speaking"),
                                      typing: UIStrings.text("ui_typing"), headline: headline, verdict: label)),
            message: ["Bilingual · " + UIStrings.text("ui_speed_challenge"), headline + " " + label, detail,
                      "https://bilingual.dou.so"].joined(separator: "\n"))
        Button(UIStrings.text("ui_try_another")) {
            number += 1
            restart()
        }
        .frame(minHeight: 44)
        .accessibilityIdentifier("speedAnother")
    }

    private func finishTyping() {
        guard typedSeconds == nil, let began = typingBegan else { return }
        let seconds = max(Date().timeIntervalSince(began), 0.1)
        // All there but for a mark or two: the replay ends with every letter lit.
        let whole = EmojiGame.accuracy(target: sentence, said: typed) >= 0.97
        steps.append(Replay.Step(time: seconds, count: whole ? sentence.count : min(typed.count, sentence.count)))
        typedSeconds = seconds
        typing = false
    }

    private func restart() {
        spoken = nil
        typed = ""
        typingBegan = nil
        typedSeconds = nil
        steps = []
    }
}
