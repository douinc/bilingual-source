import SwiftUI

/// One dictation through the app's session, for the games: tap to speak, tap to finish.
struct VoiceButton: View {
    @EnvironmentObject private var session: DictationSession
    @EnvironmentObject private var engines: EngineManager
    var title = UIStrings.text("ui_say_it")
    let heard: (DictationResult) -> Void
    /// This button started the dictation that is running.
    @State private var mine = false

    var body: some View {
        VStack(spacing: 8) {
            if engines.state(engines.selected).isUsable {
                let recording = mine && session.phase == .recording
                let busy = mine && session.phase == .transcribing
                Button(action: tapped) {
                    HStack(spacing: 8) {
                        if recording {
                            Image(systemName: "stop.fill")
                            Text(UIStrings.text("ui_stop"))
                        } else if busy {
                            ProgressView().tint(.white)
                            Text(UIStrings.text("ui_working"))
                        } else {
                            Image(systemName: "mic.fill")
                            Text(title)
                        }
                    }
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(recording ? Color(red: 0.68, green: 0.23, blue: 0.15) : Color.forest, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(busy || (!mine && (session.phase == .recording || session.phase == .transcribing)))
                .accessibilityIdentifier("voiceButton")
                if let error = session.lastError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                }
            } else {
                Text(UIStrings.text("ui_download_model_first"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .onChange(of: session.phase) { _, phase in
            guard mine, phase == .idle || phase == .off else { return }
            mine = false
            if let result = session.lastResult, result.error == nil, !result.text.isEmpty { heard(result) }
        }
        .onDisappear {
            if mine, session.phase == .recording { session.cancelRecording() }
            mine = false
        }
    }

    private func tapped() {
        switch session.phase {
        case .off:
            Task {
                await session.start()
                begin()
            }
        case .idle: begin()
        case .recording: if mine { session.finishRecording() }
        case .transcribing: break
        }
    }

    private func begin() {
        guard session.phase == .idle else { return }
        session.beginRecording()
        mine = session.phase == .recording
    }
}
