import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var session: DictationSession
    @EnvironmentObject private var engines: EngineManager
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage(UIStrings.preference, store: AppGroup.defaults) private var interfaceLanguage = ""
    /// What Learnmoji asks next.
    @State private var nextEmoji: String?
    @State private var language = SharedSettings.languageMode
    @State private var replayOnboarding = false
    @State private var confirmClear = false
    @State private var tryText = ""
    @State private var micGranted = DictationSession.microphoneGranted()
    @State private var keyboardAdded = Setup.keyboardAdded
    @State private var fullAccess = KeyboardReport.hasFullAccess
    @State private var languages = SharedSettings.languages
    @FocusState private var tryFocused: Bool
    @State private var cleanTranscript = SharedSettings.cleanTranscript
    @State private var liveText = SharedSettings.liveText
    @State private var finalFullStop = SharedSettings.finalFullStop
    @AppStorage("idleTimeoutMinutes") private var idleTimeout = 5

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Bilingual")
                        .font(.system(.largeTitle, design: .serif, weight: .semibold))
                        .foregroundStyle(Color.botanical)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    NavigationLink {
                        preferences
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.title3)
                            .frame(width: 44, height: 44)
                            .gardenPanel()
                    }
                    .accessibilityLabel(UIStrings.text("ui_settings"))
                }
                .padding(.vertical, 6)

                VStack(spacing: 0) {
                    HStack {
                        NavigationLink {
                            KeyboardSettingsView()
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "globe")
                                Text(languages.map(\.name).joined(separator: " · "))
                                Image(systemName: "chevron.right").font(.caption2.bold())
                            }
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.botanical.opacity(0.09), in: Capsule())
                            .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("keyboardSettings")
                        Spacer()
                        if tryFocused {
                            Button(UIStrings.text("ui_done")) { tryFocused = false }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                    TextField(
                        UIStrings.text("ui_write_or_dictate_here"), text: $tryText,
                        prompt: Text(UIStrings.text("ui_write_or_dictate_here")).foregroundColor(.primary.opacity(0.6)),
                        axis: .vertical
                    )
                    .font(.title2)
                    .lineLimit(3...8)
                    .focused($tryFocused)
                    .accessibilityIdentifier("tryField")
                    .padding(20)

                    if !tryText.isEmpty {
                        draftActions
                            .padding(.horizontal, 20)
                            .padding(.bottom, 12)
                    } else if !tryFocused {
                        Meadow()
                    }

                    Divider()
                    DictationCard()
                        .padding(16)
                }
                .gardenPanel(radius: 26)

                VStack(spacing: 0) {
                    NavigationLink {
                        LexiconView()
                    } label: {
                        destination("book", UIStrings.text("ui_dictionary")) {
                            if let first = languages.first.flatMap({ Lexicon.wordPresets(for: $0).first }) {
                                Text("\(first.spoken[0]) → \(first.written)")
                            }
                        }
                    }
                    .accessibilityIdentifier("dictionary")
                    Divider().padding(.leading, 18)
                    NavigationLink {
                        EmojiView()
                    } label: {
                        destination("face.smiling", UIStrings.text("ui_emoji")) {
                            Text((nextEmoji.map { $0 + " " } ?? "") + UIStrings.text("ui_learnmoji"))
                                .onAppear { nextEmoji = EmojiStore.queue().first }
                        }
                    }
                    .accessibilityIdentifier("emoji")
                    Divider().padding(.leading, 18)
                    NavigationLink {
                        SpeedChallengeView()
                    } label: {
                        destination("bolt", UIStrings.text("ui_speed_challenge")) { EmptyView() }
                    }
                    .accessibilityIdentifier("speedChallenge")
                }
                .buttonStyle(.plain)
                .gardenPanel()

                if !(micGranted && keyboardAdded && fullAccess) {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(UIStrings.text("ui_set_up_your_keyboard"))
                            .font(.system(.title2, design: .serif, weight: .medium))
                        SetupRow(done: micGranted, title: UIStrings.text("ui_allow_the_microphone"), detail: UIStrings.text("ui_audio_stays_on_this_iphone")) {
                            Task {
                                micGranted = await DictationSession.requestMicrophone()
                                if !micGranted { Setup.openSettings() }
                            }
                        }
                        SetupRow(done: keyboardAdded, title: UIStrings.text("ui_add_the_keyboard"), detail: UIStrings.text("ui_in_settings_keyboards_enable_bilingual")) {
                            Setup.openSettings()
                        }
                        SetupRow(
                            done: fullAccess, title: UIStrings.text("ui_allow_full_access"),
                            detail: keyboardAdded
                                ? UIStrings.text("ui_turn_it_on_in_settings_keyboards_the")
                                : UIStrings.text("ui_lets_the_keyboard_use_dictation_and_your")
                        ) {
                            Setup.openSettings()
                        }
                    }
                    .padding(20)
                    .gardenPanel()
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.gardenBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            refreshSetup()
            // Only the keyboard itself can tell whether it has Full Access: bring it up.
            if keyboardAdded, !fullAccess { tryFocused = true }
            Task { await engines.refresh() }
        }
        .task {
            // Test hook: `-showKeyboard 6` brings the keyboard up for 6 s, again and again,
            // so its look can be captured from the Mac without UI Automation.
            let shown = UserDefaults.standard.integer(forKey: "showKeyboard")
            guard shown > 0 else { return }
            try? await Task.sleep(for: .seconds(1))
            while !Task.isCancelled {
                tryFocused = true
                try? await Task.sleep(for: .seconds(shown))
                tryFocused = false
                try? await Task.sleep(for: .seconds(2))
            }
        }
        .task {
            // The keyboard reports Full Access and a changed language while the app is open.
            while !Task.isCancelled {
                refreshSetup()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

extension HomeView {
    private func destination<Detail: View>(_ icon: String, _ title: String, @ViewBuilder detail: () -> Detail) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(Color.botanical)
                .frame(width: 26)
            Text(title).font(.headline)
            Spacer()
            detail()
                .font(.subheadline)
                .foregroundStyle(.primary.opacity(0.65))
                .lineLimit(1)
            Image(systemName: "chevron.right")
                .font(.footnote.bold())
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .contentShape(Rectangle())
    }

    private var draftActions: some View {
        HStack {
            Button(UIStrings.text("ui_copy"), systemImage: "doc.on.doc") {
                UIPasteboard.general.string = tryText
            }
            Spacer()
            Button(UIStrings.text("ui_new_note"), systemImage: "square.and.pencil") {
                confirmClear = true
            }
            .confirmationDialog(UIStrings.text("ui_clear_this_draft"), isPresented: $confirmClear, titleVisibility: .visible) {
                Button(UIStrings.text("ui_clear_draft"), role: .destructive) {
                    tryText = ""
                    tryFocused = true
                }
            }
        }
        .font(.subheadline)
    }

    private var preferences: some View {
        List {
            Section {
                Picker(UIStrings.text("ui_app_language"), selection: $interfaceLanguage) {
                    Text(UIStrings.text("ui_follow_device_language")).tag("")
                    ForEach(UIStrings.choices, id: \.self) { code in
                        Text(verbatim: UIStrings.name(code)).tag(code)
                    }
                }
                .accessibilityIdentifier("interfaceLanguage")
            }
            Section {
                NavigationLink {
                    KeyboardSettingsView()
                } label: {
                    LabeledContent(UIStrings.text("ui_keyboard")) {
                        Text(languages.map(\.name).joined(separator: " · "))
                    }
                }
                Button(UIStrings.text("ui_replay_onboarding"), systemImage: "arrow.counterclockwise") {
                    replayOnboarding = true
                }
                .accessibilityIdentifier("replayOnboarding")
                Link(UIStrings.text("ui_privacy_policy"), destination: URL(string: "https://bilingual.dou.so/privacy/")!)
                Link(UIStrings.text("ui_source_code_and_licenses"), destination: URL(string: "https://github.com/douinc/bilingual-source")!)
            }

            Section(UIStrings.text("ui_speech_model")) {
                NavigationLink {
                    ModelsView()
                } label: {
                    LabeledContent(UIStrings.text("ui_model")) {
                        Text(engines.selected.title)
                    }
                }
                Picker(UIStrings.text("ui_language"), selection: $language) {
                    ForEach(LanguageMode.choices(for: languages)) { mode in
                        Text(mode.title(for: languages)).tag(mode)
                    }
                }
                Toggle(UIStrings.text("ui_leave_out_filler_words"), isOn: $cleanTranscript)
                Toggle(UIStrings.text("ui_end_with_a_full_stop"), isOn: $finalFullStop)
                    .accessibilityIdentifier("finalFullStop")
                if engines.selected.supportsLiveText {
                    Toggle(UIStrings.text("ui_show_text_while_speaking"), isOn: $liveText)
                }
            }

            Section {
                Picker(UIStrings.text("ui_release_the_microphone_after"), selection: $idleTimeout) {
                    ForEach(DictationSession.timeoutChoices, id: \.self) { minutes in
                        Text(minutes == 60 ? UIStrings.text("ui_1_hour") : "\(minutes) " + UIStrings.text("ui_minutes")).tag(minutes)
                    }
                }
            } footer: {
                Text(UIStrings.text("ui_while_a_session_runs_the_microphone_stays"))
            }

            Section {
                NavigationLink(UIStrings.text("ui_check_models_on_this_iphone")) {
                    BenchView()
                }
            }
        }
        .gardenList()
        .onChange(of: language) { _, value in SharedSettings.languageMode = value }
        .onChange(of: cleanTranscript) { _, value in SharedSettings.cleanTranscript = value }
        .onChange(of: liveText) { _, value in SharedSettings.liveText = value }
        .onChange(of: finalFullStop) { _, value in SharedSettings.finalFullStop = value }
        .onAppear { refreshSetup() }
        .fullScreenCover(isPresented: $replayOnboarding, onDismiss: refreshSetup) {
            OnboardingView { replayOnboarding = false }
        }
        .navigationTitle(UIStrings.text("ui_settings"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func refreshSetup() {
        let granted = DictationSession.microphoneGranted()
        if granted != micGranted { micGranted = granted }
        let added = Setup.keyboardAdded
        if added != keyboardAdded { keyboardAdded = added }
        let access = KeyboardReport.hasFullAccess
        if access != fullAccess { fullAccess = access }
        let pair = SharedSettings.languages
        if pair != languages { languages = pair }
        let mode = SharedSettings.languageMode
        if mode != language { language = mode }
    }
}

enum Setup {
    /// The system lists the enabled keyboards in the app's own defaults.
    static var keyboardAdded: Bool {
        let keyboards = UserDefaults.standard.object(forKey: "AppleKeyboards") as? [String] ?? []
        return keyboards.contains(AppGroup.keyboardBundleID)
    }

    static func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

private struct SetupRow: View {
    let done: Bool
    let title: String
    let detail: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(done ? Color.botanical : Color.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.medium))
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if !done {
                    Image(systemName: "chevron.right")
                        .font(.footnote.bold())
                        .foregroundStyle(.secondary)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .multilineTextAlignment(.leading)
        .disabled(done)
    }
}

/// The session's state, the button that starts and ends it, and the last result.
private struct DictationCard: View {
    @EnvironmentObject private var session: DictationSession
    @EnvironmentObject private var engines: EngineManager

    var body: some View {
        VStack(spacing: 16) {
            if engines.state(engines.selected).isUsable {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        status.fixedSize()
                        Spacer()
                        sessionButton.fixedSize()
                    }
                    VStack(spacing: 10) {
                        status
                        sessionButton
                    }
                }
                if !session.isActive {
                    Text(session.keyboardWaiting ? UIStrings.text("ui_keyboard_is_waiting") : UIStrings.text("ui_use_this_if_keyboard_dictation_is_unavailable"))
                        .font(.footnote)
                        .foregroundStyle(session.keyboardWaiting ? AnyShapeStyle(Color.botanical) : AnyShapeStyle(.secondary))
                        .multilineTextAlignment(.center)
                }
            } else {
                if session.isActive { status }
                ModelDownload(id: engines.selected)
            }

            if session.phase == .recording, !session.partialText.isEmpty {
                Text(session.partialText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(.secondary)
                    .padding(12)
                    .background(Color.botanical.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityIdentifier("partialText")
            } else if let error = session.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("sessionError")
            } else if session.phase != .recording, session.phase != .transcribing,
                      let result = session.lastResult, !result.text.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(result.text)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("lastResult")
                    Text(String(format: UIStrings.text("ui_audio_duration") + " %.1f s · " + UIStrings.text("ui_processing_time") + " %.2f s", result.audioSeconds, result.processSeconds))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .padding(12)
                .background(Color.botanical.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private var status: some View {
        HStack(spacing: 6) {
            if session.phase == .recording {
                RecordingMeter(level: session.level)
            } else {
                Image(systemName: session.isActive ? "mic.fill" : "mic.slash")
                    .accessibilityHidden(true)
            }
            Text(statusText)
                .monospacedDigit()
                .accessibilityIdentifier("sessionStatus")
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(session.isActive ? Color.botanical : Color.primary.opacity(0.65))
    }

    private var statusText: String {
        switch session.phase {
        case .off: return UIStrings.text("ui_microphone_off")
        case .idle: return UIStrings.text("ui_session_running")
        case .recording: return String(format: UIStrings.text("ui_listening") + "  %.0f s", session.recordedSeconds)
        case .transcribing: return UIStrings.text("ui_transcribing")
        }
    }

    /// Starts the session the keyboard dictates through, or ends it and lets the microphone go.
    private var sessionButton: some View {
        Button {
            session.keyboardWaiting = false
            if session.isActive {
                session.end()
            } else {
                Task {
                    await session.start()
                    session.showReturnHint = session.phase == .idle
                }
            }
        } label: {
            Label(session.isActive ? UIStrings.text("ui_end_session") : UIStrings.text("ui_start_session"),
                  systemImage: session.isActive ? "stop.fill" : "keyboard")
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 22)
                .frame(minHeight: 48)
                .background(session.isActive ? Color(red: 0.68, green: 0.23, blue: 0.15) : Color.forest, in: Capsule())
        }
        .buttonStyle(.plain)
        .background {
            if session.keyboardWaiting, !session.isActive { SessionGlow() }
        }
        .accessibilityHint(session.keyboardWaiting && !session.isActive ? UIStrings.text("ui_keyboard_is_waiting") : "")
        .accessibilityIdentifier(session.isActive ? "endSession" : "startSession")
    }
}

/// A soft light that breathes behind the Start session button while the keyboard waits for it.
private struct SessionGlow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bright = false

    var body: some View {
        Capsule()
            .fill(Color.botanical)
            .blur(radius: bright ? 16 : 7)
            .opacity(bright ? 0.85 : 0.4)
            .scaleEffect(bright ? 1.12 : 1)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
            .onAppear {
                // Without motion it is simply lit.
                guard !reduceMotion else {
                    bright = true
                    return
                }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { bright = true }
            }
    }
}

private struct RecordingMeter: View {
    let level: Float
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<5) { index in
                let height = CGFloat(16 - abs(index - 2) * 5)
                Capsule()
                    .frame(width: 2, height: 3 + height * CGFloat(reduceMotion ? 0.7 : level))
            }
        }
        .frame(height: 20)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: level)
        .accessibilityHidden(true)
    }
}

/// Shown in place of the mic until the selected model is on the device.
private struct ModelDownload: View {
    @EnvironmentObject private var engines: EngineManager
    let id: EngineID

    var body: some View {
        VStack(spacing: 10) {
            switch engines.state(id) {
            case .downloading(let fraction):
                ProgressView(value: fraction)
                Text(UIStrings.text("ui_downloading") + " \(id.title)  \(Int(fraction * 100))%")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Text(UIStrings.text("ui_keep_the_app_open_until_it_finishes"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            case .failed(let message):
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                Button(UIStrings.text("ui_try_again")) { Task { await engines.download(id) } }
                    .buttonStyle(.borderedProminent)
            default:
                Text(UIStrings.text("ui_download_the_speech_model_once_to_dictate"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button(UIStrings.text("ui_download") + " \(id.title) (\(id.sizeLabel))") { Task { await engines.download(id) } }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .accessibilityIdentifier("downloadSelected")
            }
        }
        .padding(.vertical, 8)
    }
}
