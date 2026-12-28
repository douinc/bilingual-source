import AVFoundation
import Foundation
import UIKit

/// The microphone session the keyboard talks to.
///
/// While a session runs the app keeps the microphone open, also in the background, and
/// answers the keyboard's commands: start a dictation, stop and transcribe it, cancel it.
/// The session ends by itself after a while without a dictation.
@MainActor
final class DictationSession: ObservableObject {
    static let shared = DictationSession()

    @Published private(set) var phase: SessionPhase = .off
    @Published private(set) var level: Float = 0
    @Published private(set) var lastResult: DictationResult?
    @Published private(set) var lastError: String?
    @Published private(set) var recordedSeconds: Double = 0
    /// The text of the running dictation so far, when the model is fast enough for it.
    @Published private(set) var partialText = ""
    /// Show instructions after a manual keyboard session starts.
    @Published var showReturnHint = false
    /// The keyboard sent the user here for a session and none is running: the Start session
    /// button glows until it is tapped.
    @Published var keyboardWaiting = false

    /// Minutes without a dictation after which the microphone is released.
    static let timeoutChoices = [1, 5, 15, 60]
    static var idleTimeoutMinutes: Int {
        get { UserDefaults.standard.object(forKey: "idleTimeoutMinutes") as? Int ?? 5 }
        set { UserDefaults.standard.set(newValue, forKey: "idleTimeoutMinutes") }
    }
    /// A dictation is stopped and transcribed when it reaches this length.
    private static let maxRecordingSeconds = 300.0

    private let capture = AudioCapture()
    private let channel = StatusChannel()
    private var observers: [Any] = []
    private var ticker: DispatchSourceTimer?
    private var seq: UInt16
    private var idleSince = Date()
    private var partialSeq: UInt8 = 0
    private var partialTask: Task<Void, Never>?
    private var livePasses = 0
    /// Test hook: transcribe this bundled clip instead of what the microphone heard.
    private let injectedClip = UserDefaults.standard.string(forKey: "injectClip")
    private lazy var injectedSamples: [Float]? = injectedClip
        .flatMap { BenchClips.url(named: $0) }
        .flatMap { try? WavFile.read($0) }

    /// Whether to write the text while the user is still speaking.
    static var liveTextEnabled: Bool {
        SharedSettings.liveText
    }
    /// How much of the end of a long dictation a live pass looks at, in seconds.
    private static let liveWindowSeconds = 28

    private init() {
        seq = DictationResult.load()?.seq ?? 0
        publish(post: true)

        observers = [
            DarwinObserver(BridgeName.cmdStart) { [weak self] in self?.beginRecording() },
            DarwinObserver(BridgeName.cmdStop) { [weak self] in self?.finishRecording() },
            DarwinObserver(BridgeName.cmdCancel) { [weak self] in self?.cancelRecording() },
            DarwinObserver(BridgeName.cmdEnd) { [weak self] in self?.end() },
        ]
        let center = NotificationCenter.default
        observers.append(
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) {
                [weak self] note in
                let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                guard raw == AVAudioSession.InterruptionType.began.rawValue else { return }
                Task { @MainActor in self?.end() }
            })
        observers.append(
            center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) {
                [weak self] _ in
                Task { @MainActor in self?.end() }
            })
        observers.append(
            center.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) {
                [weak self] _ in
                Task { @MainActor in self?.end() }
            })
    }

    var isActive: Bool { phase != .off }

    static func microphoneGranted() -> Bool {
        AVAudioApplication.shared.recordPermission == .granted
    }

    static func requestMicrophone() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    /// Opens the microphone and starts answering the keyboard. Must be called while the
    /// app is in front: iOS does not let a background app begin recording.
    func start() async {
        guard phase == .off else { return }
        lastError = nil
        guard await Self.requestMicrophone() else {
            lastError = UIStrings.text("ui_microphone_access_is_off_turn_it_on")
            return
        }
        guard phase == .off else { return }
        do {
            try capture.start()
        } catch {
            // With an injected clip the test does not need the microphone, and a
            // Simulator may not have one.
            guard injectedClip != nil else {
                lastError = UIStrings.text("ui_microphone_unavailable") + " \(error.localizedDescription)"
                return
            }
        }
        idleSince = Date()
        phase = .idle
        startTicker()
        publish(post: true)
        // Have the model in memory before the first dictation ends.
        Task { try? await EngineManager.shared.ensureLoaded(EngineManager.shared.selected) }
    }

    func end() {
        guard phase != .off else { return }
        ticker?.cancel()
        ticker = nil
        partialTask?.cancel()
        capture.stop()
        phase = .off
        level = 0
        showReturnHint = false
        publish(post: true)
    }

    func beginRecording() {
        guard phase == .idle else { return }
        capture.begin()
        recordedSeconds = 0
        lastError = nil
        setPartial("")
        phase = .recording
        publish(post: true)
        startLiveText()
    }

    /// While the dictation runs, transcribes what there is of it again and again. The
    /// result is only shown; the text that gets inserted comes from the whole recording.
    private func startLiveText() {
        partialTask?.cancel()
        let engine = EngineManager.shared.selected
        guard Self.liveTextEnabled, engine.supportsLiveText else { return }
        let lexicon = Lexicon.current
        let began = Date()
        partialTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(600))
                guard let self, !Task.isCancelled, self.phase == .recording else { return }
                var samples = self.capture.snapshot(lastSeconds: Self.liveWindowSeconds)
                if let clip = self.injectedSamples {
                    samples = Array(clip.prefix(Int(Date().timeIntervalSince(began) * Double(Audio.sampleRate))))
                }
                guard samples.count >= Audio.sampleRate else { continue }
                guard let transcript = try? await EngineManager.shared.transcribe(samples, engine: engine, live: true)
                else { continue }
                guard !Task.isCancelled, self.phase == .recording else { return }
                // A first second of speech can be taken for another language: skip that.
                if SharedSettings.languageMode == .mixed,
                    CohereRunner.hasOtherScript(transcript.text, than: SharedSettings.languages)
                {
                    continue
                }
                // The model ends what it has heard with a full stop; the sentence goes on.
                var text = transcript.text
                while let last = text.last, ".。".contains(last) { text.removeLast() }
                self.livePasses += 1
                self.setPartial(lexicon.apply(text))
            }
        }
    }

    private func setPartial(_ text: String) {
        guard text != partialText || text.isEmpty else { return }
        partialText = text
        PartialText.save(text)
        partialSeq &+= 1
        publish(post: false)
    }

    func cancelRecording() {
        guard phase == .recording else { return }
        partialTask?.cancel()
        _ = capture.end()
        setPartial("")
        idleSince = Date()
        phase = .idle
        publish(post: true)
    }

    func finishRecording() {
        guard phase == .recording else { return }
        partialTask?.cancel()
        var samples = capture.end()
        if let injectedSamples { samples = injectedSamples }
        phase = .transcribing
        publish(post: true)

        Task {
            var result = DictationResult(
                seq: seq &+ 1, text: "", engine: EngineManager.shared.selected.rawValue,
                audioSeconds: Double(samples.count) / Double(Audio.sampleRate),
                processSeconds: 0, date: Date(), error: nil)
            // Background time for the case that the audio session is cut while the model runs.
            let background = UIApplication.shared.beginBackgroundTask(withName: "transcribe")
            defer { UIApplication.shared.endBackgroundTask(background) }
            do {
                if samples.count < Audio.sampleRate / 5 {
                    result.error = UIStrings.text("ui_that_was_too_short_to_transcribe")
                } else {
                    let transcript = try await EngineManager.shared.transcribe(samples)
                    // Here and not in the engines: the model check compares what a model wrote.
                    result.text = Lexicon.current.apply(
                        SharedSettings.finalFullStop ? transcript.text : TextCleanup.dropFinalStop(transcript.text))
                    result.processSeconds = transcript.processSeconds
                }
            } catch {
                result.error = error.localizedDescription
            }
            seq = result.seq
            result.save()
            log(String(
                format: "result seq=%d audio=%.1fs took=%.2fs live=%d footprint=%.0fMB failed=%d",
                Int(result.seq), result.audioSeconds, result.processSeconds, livePasses, Memory.footprintMB(),
                result.error == nil ? 0 : 1))
            livePasses = 0
            lastResult = result
            lastError = result.error
            setPartial("")
            idleSince = Date()
            if phase == .transcribing { phase = .idle }
            publish(post: true)
        }
    }

    private func startTicker() {
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .milliseconds(100))
        timer.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.resume()
        ticker = timer
    }

    private func tick() {
        guard phase != .off else { return }
        level = capture.level
        if phase == .recording {
            recordedSeconds = capture.recordedSeconds
            if recordedSeconds >= Self.maxRecordingSeconds { finishRecording() }
        }
        if phase == .idle, Date().timeIntervalSince(idleSince) > Double(Self.idleTimeoutMinutes) * 60 {
            end()
            return
        }
        publish(post: false)
    }

    private func publish(post: Bool) {
        var status = SessionStatus()
        status.phase = phase
        status.level = UInt8(min(max(level, 0), 1) * 255)
        status.seq = seq
        status.partial = partialSeq
        status.heartbeat = SessionStatus.heartbeat()
        channel.publish(status, post: post)
        if post { log("phase=\(phase) seq=\(seq) app=\(UIApplication.shared.applicationState.rawValue)") }
    }

    /// Lines for the console, to follow a session from a Mac (`scripts/device.sh`).
    private func log(_ message: String) {
        print("SESSION \(message)")
        fflush(stdout)
    }
}
