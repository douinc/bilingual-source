import SwiftUI

struct RootView: View {
    @EnvironmentObject private var session: DictationSession

    @AppStorage("completedOnboarding") private var completedOnboarding = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if completedOnboarding {
                home
            } else {
                OnboardingView { completedOnboarding = true }
            }
        }
        .tint(Color.botanical)
        .onOpenURL { url in
            guard url == AppLink.startSession, completedOnboarding else { return }
            Task { await startSessionFromKeyboard() }
        }
        // The user came over by hand after the keyboard's bar asked for a session.
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { noteKeyboardRequest() }
        }
        .onChange(of: session.isActive) { _, active in
            if active {
                session.keyboardWaiting = false
                SharedSettings.sessionRequested = nil
            }
        }
    }

    /// The keyboard's bar opened the app: start the session it asked for.
    private func startSessionFromKeyboard() async {
        // The link can arrive before the app is in front, and only there may it record.
        for _ in 0..<20 where UIApplication.shared.applicationState != .active {
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard !session.isActive else { return }
        await session.start()
        session.showReturnHint = session.phase == .idle
        // It did not start (the microphone was busy, say): point at the button.
        session.keyboardWaiting = !session.isActive
    }

    /// A request from the keyboard in the last two minutes that no session answered.
    private func noteKeyboardRequest() {
        guard let asked = SharedSettings.sessionRequested else { return }
        if session.isActive || Date().timeIntervalSince(asked) > 120 {
            SharedSettings.sessionRequested = nil
        } else {
            session.keyboardWaiting = true
        }
    }

    private var home: some View {
        NavigationStack {
            HomeView()
        }
        .overlay(alignment: .top) {
            if session.showReturnHint, session.isActive {
                ReturnBanner()
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: session.showReturnHint)
    }
}

/// Shown after starting a session manually.
private struct ReturnBanner: View {
    @EnvironmentObject private var session: DictationSession

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.uturn.backward.circle.fill")
                .font(.title)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(UIStrings.text("ui_microphone_is_ready"))
                    .font(.headline)
                Text(UIStrings.text("ui_go_back_to_your_app_and_tap"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button {
                session.showReturnHint = false
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(8)
            }
            .accessibilityLabel(UIStrings.text("ui_dismiss"))
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("returnBanner")
    }
}
