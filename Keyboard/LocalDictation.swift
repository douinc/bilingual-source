import AVFAudio
import UIKit

/// Lines about what the keyboard's own dictation did, kept in the App Group so they can be
/// read off the device: timings, memory and reasons, never what was said.
enum KeyboardLog {
    /// Under Library, which is the part of the container `devicectl` can copy from.
    static var url: URL? { AppGroup.containerURL?.appendingPathComponent("Library/Logs/keyboard.log") }

    static func write(_ message: String) {
        guard let url else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let line = Data("\(Date().formatted(date: .omitted, time: .standard)) \(message)\n".utf8)
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        if size < 64_000, let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        } else {
            try? line.write(to: url)
        }
    }
}

/// A file that exists only while a pass of the model runs. iOS ends a keyboard that goes
/// over its memory limit without a word to it, so a marker left behind is how the next
/// keyboard process learns that the last one died in a pass.
enum PassMarker {
    private static var url: URL? { AppGroup.containerURL?.appendingPathComponent("Library/Logs/keyboard-pass") }

    static func begin(_ note: String) {
        guard let url else { return }
        try? Data(note.utf8).write(to: url)
    }

    static func end() {
        guard let url else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// What the last process was doing when it died in a pass, if it did. Read once.
    static let left: String? = {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        try? FileManager.default.removeItem(at: url)
        return String(decoding: data, as: UTF8.self)
    }()
}

/// Dictation that runs in the keyboard alone, for when the app is not running: the
/// microphone through a hidden web view, and TinyASR or Cohere Transcribe 2 Nano loaded from
/// the files the app downloaded (`KeyboardSpeech`).
///
/// One for the whole process: iOS makes a new keyboard view controller again and again and
/// keeps old ones around, and each model in memory takes 50 to 60 MB of the 178 MB a
/// keyboard may use (measured on an iPhone 18 Pro) before the system ends it.
@MainActor
final class LocalDictation {
    static let shared = LocalDictation()

    enum State {
        case idle
        /// The microphone was asked for and has not delivered yet.
        case starting
        case recording
        case transcribing
    }

    enum Outcome {
        case text(String)
        case nothing
        case failed(String)
    }

    private(set) var state = State.idle
    /// Input level, 0...1.
    var level: Float { meter.level }
    private var meter = LevelMeter()
    /// The test clip, for the meter.
    private var injectedSamples: [Float] = []
    /// The text so far, while recording.
    private(set) var partial = ""
    var onChange: (() -> Void)?
    var onFinished: ((Outcome) -> Void)?

    private let capture = WebMicCapture()
    private let tiny = TinyKeyboardSpeech()
    private let nano = CohereRunner(model: .transcribe2Nano)
    private lazy var runner: KeyboardSpeech = nano
    /// The model used before, until its memory is given back.
    private var retired: KeyboardSpeech?
    private var samples: [Float] = []
    private var loadTask: Task<Void, Error>?
    private var liveTask: Task<Void, Never>?
    private var pressedAt = Date()
    private var recordingSince: Date?
    /// Counts dictations, so a result that comes after a cancel is dropped.
    private var generation = 0
    private var lastMemoryWarning: Date?
    /// The live pass that is running: the final pass waits for it, so two never run at once.
    private var livePass: Task<String??, Never>?
    /// Live passes of the running dictation, for the log.
    private var livePasses = 0
    private var liveSkipped = 0

    /// What the device gives a keyboard, in megabytes; nil on a simulator, which reports no
    /// limit (0).
    private static let limitMB: Double? = {
        let available = Memory.availableMB()
        return available == 0 ? nil : Memory.footprintMB() + available
    }()

    /// How long one dictation may be here. Short takes keep the passes few and the text they
    /// pile up small; the app's own session has no such limit.
    private var maxSeconds: Int { Self.limitMB.map(runner.maxSeconds) ?? 15 }
    private static let liveWindowSeconds = 28
    /// What a pass must have free on top of the model's `passMB`. A live pass only shows text, yet if it
    /// takes the keyboard over the limit the whole dictation is lost with it: so it needs a
    /// wide margin, and without one it is skipped. The final pass is the one that matters,
    /// and the microphone is off by then: it needs less, and makes room by loading the
    /// model anew.
    nonisolated private static let liveMarginMB = 16.0
    nonisolated private static let finalMarginMB = 6.0

    /// The last keyboard process died in a pass (see `PassMarker`): this one shows no text
    /// while speaking, so the dictation itself is safe.
    private static let careful = PassMarker.left != nil

    /// Whether a pass fits in what the keyboard has left. No limit is reported (0) on a
    /// simulator.
    nonisolated private static func hasRoom(for needed: Double) -> Bool {
        let available = Memory.availableMB()
        return available == 0 || available >= needed
    }

    /// Makes room for a pass if it can. On the speech queue.
    ///
    /// A live pass never lets go of a loaded model: loading it again takes a second of
    /// every core and a spike of memory while the microphone runs, for text that is only
    /// shown. The final pass lets go of the model and what has piled up around it, and
    /// loads it again.
    nonisolated private static func makeRoom(_ runner: KeyboardSpeech, live: Bool) async -> Bool {
        let needed = runner.passMB + (live ? liveMarginMB : finalMarginMB)
        if runner.isLoaded {
            if hasRoom(for: needed) { return true }
            if live { return false }
            let before = Memory.availableMB()
            runner.unload()
            // Core ML lets go of the model's memory when this step's autorelease pool is
            // drained (`SpeechExecutor`): measure after that.
            await Task.yield()
            KeyboardLog.write(String(format: "model reloaded for room: %.0f -> %.0f MB available", before, Memory.availableMB()))
        }
        guard hasRoom(for: needed + runner.modelMB) else { return false }
        return (try? await runner.prepare(warmUp: false)) != nil
    }

    /// Runs one pass with a marker left for the next process in case this one dies in it.
    nonisolated private static func pass<T>(_ kind: String, _ work: () async throws -> T) async rethrows -> T {
        PassMarker.begin(String(
            format: "%@ pass, footprint %.0f MB, available %.0f MB", kind, Memory.footprintMB(), Memory.availableMB()))
        defer { PassMarker.end() }
        return try await work()
    }

    private init() {
        if let left = PassMarker.left {
            KeyboardLog.write("the last keyboard process ended during a \(left); no text while speaking in this one")
        }
        capture.onStarted = { [weak self] in self?.captureStarted() }
        capture.onAudio = { [weak self] samples, rms in self?.received(samples, rms: rms) }
        capture.onFailed = { [weak self] reason in self?.captureFailed(reason) }
    }

    func attach(to view: UIView) {
        capture.attach(to: view)
    }

    private var injectedClip: URL? {
        guard let name = SharedSettings.injectedClip else { return nil }
        // The keyboard is inside the app: Bilingual.app/PlugIns/Keyboard.appex.
        let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        let url = app.appendingPathComponent(name + ".wav")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Why the keyboard cannot dictate on its own right now; `nil` when it can. Needs Full
    /// Access, which the caller has checked.
    func unavailableReason() -> String? {
        guard SharedSettings.inKeyboardDictation else { return "turned off" }
        choose()
        guard maxSeconds > 0 else { return "this device gives a keyboard too little memory" }
        guard runner.isDownloaded else { return "model not downloaded" }
        if injectedClip != nil { return nil }
        guard AVAudioApplication.shared.recordPermission == .granted else { return "microphone not allowed" }
        // With the model loaded, room can still be made by loading it anew.
        if !Self.hasRoom(for: runner.passMB + Self.finalMarginMB), !(runner.isLoaded || retired != nil) || state != .idle {
            return String(format: "memory: %.0f MB left", Memory.availableMB())
        }
        return nil
    }

    /// Takes the model the user chose, or the other one while only that is downloaded. The
    /// app may have changed both since the last dictation.
    private func choose() {
        guard state == .idle, loadTask == nil else { return }
        let order: [KeyboardSpeech] = SharedSettings.tinyInKeyboard ? [tiny, nano] : [nano, tiny]
        guard let next = order.first(where: { $0.isDownloaded && (Self.limitMB.map($0.maxSeconds) ?? 1) > 0 }),
            next !== runner
        else { return }
        KeyboardLog.write("model: \(next.name)")
        if runner.isLoaded { retired = runner }
        runner = next
    }

    /// Loads the model and the microphone's page ahead of the first dictation.
    func preload() {
        if injectedClip == nil { capture.prepare() }
        choose()
        guard !runner.isLoaded, loadTask == nil else { return }
        let runner = runner
        let old = retired
        retired = nil
        let before = (Memory.footprintMB(), Memory.availableMB())
        loadTask = Task.detached(priority: .userInitiated) {
            if let old { await SpeechExecutor.run { old.unload() } }
            try await SpeechExecutor.run {
                // The first, slow prediction is spent here only if it fits.
                let warmUp = Self.hasRoom(for: runner.passMB + Self.finalMarginMB + runner.modelMB)
                let took = try await Self.pass("load") { try await runner.prepare(warmUp: warmUp) }
                KeyboardLog.write(String(
                    format: "model loaded in %.2fs + %.2fs; footprint %.0f -> %.0f MB, available %.0f -> %.0f MB",
                    took.load, took.warmUp, before.0, Memory.footprintMB(), before.1, Memory.availableMB()))
            }
        }
        Task { [weak self] in
            do {
                try await self?.loadTask?.value
            } catch {
                KeyboardLog.write("model load failed: \(error.localizedDescription)")
            }
            self?.loadTask = nil
        }
    }

    func start() {
        guard state == .idle else { return }
        generation += 1
        samples = []
        partial = ""
        pressedAt = Date()
        recordingSince = nil
        preload()
        meter.reset()
        if let clip = injectedClip {
            injectedSamples = (try? WavFile.read(clip)) ?? []
            state = .recording
            recordingSince = Date()
        } else {
            state = .starting
            capture.start()
        }
        startLiveText()
        onChange?()
    }

    /// Stops recording and transcribes.
    func finish() {
        guard state == .starting || state == .recording else { return }
        capture.stop()
        liveTask?.cancel()
        if let clip = injectedClip, let read = try? WavFile.read(clip) { samples = read }
        let audio = samples
        samples = []
        let seconds = Double(audio.count) / Double(Audio.sampleRate)
        if let heard = meter.range {
            KeyboardLog.write(String(format: "loudness %.0f to %.0f dBFS", heard.low, heard.high))
        }
        if livePasses + liveSkipped > 0 {
            KeyboardLog.write("live passes: \(livePasses) run, \(liveSkipped) skipped for memory")
        }
        guard audio.count >= Audio.sampleRate / 5 else {
            KeyboardLog.write(String(format: "too short: %.2fs of audio, state %@", seconds, "\(state)"))
            let wasStarting = state == .starting
            generation += 1
            state = .idle
            onFinished?(wasStarting ? .failed(UIStrings.text("ui_the_microphone_was_still_starting_try_again")) : .nothing)
            return
        }
        state = .transcribing
        onChange?()
        let current = generation
        let runner = runner
        let load = loadTask
        let language = SharedSettings.languageMode
        let pair = SharedSettings.languages
        let clean = SharedSettings.cleanTranscript
        let lexicon = Lexicon.current
        let live = livePass
        Task { [weak self] in
            _ = await live?.value
            let started = Date()
            var outcome: Outcome
            let sampler = PeakSampler()
            do {
                try? await load?.value
                let before = Memory.availableMB()
                let raw = try await SpeechExecutor.run { () -> String? in
                    guard await Self.makeRoom(runner, live: false) else { return nil }
                    return try await Self.pass("final") {
                        try await runner.transcribe(audio, language: language, pair: pair, clean: clean, isLive: false)
                    }
                }
                if let raw {
                    let text = lexicon.apply(TextCleanup.finish(raw))
                    outcome = text.isEmpty ? .nothing : .text(text)
                    KeyboardLog.write(String(
                        format: "transcribed %.1fs of audio in %.2fs, %d characters; available %.0f MB before, %.0f MB after, footprint at most %.0f MB",
                        seconds, Date().timeIntervalSince(started), text.count, before, Memory.availableMB(), sampler.stop()))
                } else {
                    _ = sampler.stop()
                    outcome = .failed(UIStrings.text("ui_not_enough_memory_to_transcribe_here_open"))
                    KeyboardLog.write(String(
                        format: "no room to transcribe %.1fs of audio: %.0f MB available", seconds, Memory.availableMB()))
                }
            } catch {
                _ = sampler.stop()
                outcome = .failed(UIStrings.text("ui_could_not_transcribe_here"))
                KeyboardLog.write("transcription failed: \(error.localizedDescription)")
            }
            // Each dictation starts from a clean model: what the passes left behind goes
            // with the old one.
            await SpeechExecutor.run { runner.unload() }
            guard let self else { return }
            self.loadTask = nil
            guard self.generation == current, self.state == .transcribing else { return }
            self.state = .idle
            self.partial = ""
            self.onFinished?(outcome)
            self.preload()
        }
    }

    func cancel() {
        guard state != .idle else { return }
        generation += 1
        capture.stop()
        liveTask?.cancel()
        samples = []
        partial = ""
        meter.reset()
        state = .idle
        // The live passes of the cancelled take leave their memory behind too.
        let runner = runner
        let live = livePass
        Task {
            _ = await live?.value
            await SpeechExecutor.run { runner.unload() }
        }
        onChange?()
    }

    /// iOS warns whenever a pass is running, since a pass takes most of what a keyboard may
    /// use, and the memory is back when the pass ends. So a warning is only noted; room is
    /// checked before each pass instead.
    func memoryWarning() {
        if let last = lastMemoryWarning, Date().timeIntervalSince(last) < 5 { return }
        lastMemoryWarning = Date()
        KeyboardLog.write(String(
            format: "memory warning; footprint %.0f MB, available %.0f MB, state %@", Memory.footprintMB(),
            Memory.availableMB(), "\(state)"))
    }

    // MARK: - Microphone

    private func captureStarted() {
        guard state == .starting else { return }
        KeyboardLog.write(String(format: "microphone started %.2fs after the press", Date().timeIntervalSince(pressedAt)))
        state = .recording
        recordingSince = Date()
        onChange?()
    }

    /// Seconds left of the running dictation.
    var remainingSeconds: Int {
        guard let since = recordingSince, state == .recording else { return maxSeconds }
        return max(Int((Double(maxSeconds) - Date().timeIntervalSince(since)).rounded(.up)), 0)
    }

    /// Called several times a second while the keyboard is up: ends a dictation whose time
    /// is over, and transcribes it.
    func tick() {
        if state == .recording, remainingSeconds == 0 { finish() }
        // The test clip moves the meter as a voice would.
        if state == .recording, !injectedSamples.isEmpty, let since = recordingSince {
            let at = Int(Date().timeIntervalSince(since) * Double(Audio.sampleRate)) % injectedSamples.count
            let window = injectedSamples[at..<min(at + Audio.sampleRate / 12, injectedSamples.count)]
            let rms = sqrt(window.reduce(0) { $0 + $1 * $1 } / Float(max(window.count, 1)))
            meter.add(rms: rms, seconds: 0.08)
        }
    }

    private func received(_ chunk: [Float], rms: Float) {
        guard state == .recording || state == .starting else { return }
        samples.append(contentsOf: chunk)
        meter.add(rms: rms, seconds: Double(chunk.count) / Double(Audio.sampleRate))
        if samples.count >= (maxSeconds + 1) * Audio.sampleRate { finish() }
    }

    private func captureFailed(_ reason: String) {
        let seconds = Double(samples.count) / Double(Audio.sampleRate)
        KeyboardLog.write(String(
            format: "microphone failed: %@ (state %@, %.1fs of audio, footprint %.0f MB, available %.0f MB)", reason,
            "\(state)", seconds, Memory.footprintMB(), Memory.availableMB()))
        guard state == .starting || state == .recording else { return }
        // A recording cut short still has what was said until then: that goes in, and the
        // next press tries the microphone again.
        if state == .recording, samples.count >= Audio.sampleRate / 2 {
            finish()
            return
        }
        generation += 1
        liveTask?.cancel()
        samples = []
        state = .idle
        onFinished?(.failed(UIStrings.text("ui_the_microphone_did_not_start_here")))
    }

    // MARK: - Text while speaking

    /// Transcribes what there is again and again while the dictation runs. Only shown: the
    /// text that gets inserted comes from the whole recording.
    private func startLiveText() {
        liveTask?.cancel()
        livePasses = 0
        liveSkipped = 0
        guard SharedSettings.liveText, !Self.careful else { return }
        let current = generation
        let runner = runner
        let language = SharedSettings.languageMode
        let pair = SharedSettings.languages
        let clean = SharedSettings.cleanTranscript
        let lexicon = Lexicon.current
        let clip = injectedClip.flatMap { try? WavFile.read($0) }
        let began = Date()
        liveTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(600))
                guard let self, !Task.isCancelled, self.generation == current else { return }
                if self.state == .starting { continue }
                guard self.state == .recording else { return }
                var audio = Array(self.samples.suffix(Self.liveWindowSeconds * Audio.sampleRate))
                if let clip {
                    audio = Array(clip.prefix(Int(Date().timeIntervalSince(began) * Double(Audio.sampleRate))))
                }
                guard audio.count >= Audio.sampleRate else { continue }
                let snapshot = audio
                // Below the final pass and the microphone's page in priority, so a pass does
                // not starve WebKit of the CPU while it records.
                let pass = Task.detached(priority: .utility) {
                    await SpeechExecutor.run { () -> String?? in
                        // Without room the text simply does not move on.
                        guard await Self.makeRoom(runner, live: true) else { return .none }
                        return await Self.pass("live") {
                            try? await runner.transcribe(snapshot, language: language, pair: pair, clean: clean, isLive: true)
                        }
                    }
                }
                self.livePass = pass
                let ran = await pass.value
                if ran == nil { self.liveSkipped += 1 } else { self.livePasses += 1 }
                let result = ran ?? nil
                guard var text = result.map(TextCleanup.tidy), !Task.isCancelled, self.generation == current,
                    self.state == .recording
                else { continue }
                // A first second of speech can be taken for another language: skip that.
                if language == .mixed, CohereRunner.hasOtherScript(text, than: pair) { continue }
                // The model ends what it has heard with a full stop; the sentence goes on.
                while let last = text.last, ".。".contains(last) { text.removeLast() }
                text = lexicon.apply(text)
                if text != self.partial {
                    self.partial = text
                    self.onChange?()
                }
            }
        }
    }
}
