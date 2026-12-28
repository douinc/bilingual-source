import CoreML
import FluidAudio
import Foundation
import os

enum Audio {
    /// What the speech models take: 16 kHz mono.
    static let sampleRate = 16_000
}

enum ModelStorage {
    /// Where downloaded models are kept: in the App Group's container, so the keyboard can
    /// run them too, and out of backups.
    static var root: URL {
        let base =
            AppGroup.containerURL?.appendingPathComponent("Library/Application Support", isDirectory: true)
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var url = base.appendingPathComponent("Models", isDirectory: true)
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
        }
        return url
    }

    /// Models used to be in the app's own container: move them over. For the app only.
    static func migrateFromAppContainer() {
        let files = FileManager.default
        let old = files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Models", isDirectory: true)
        guard AppGroup.containerURL != nil, old.path != root.path,
            let items = try? files.contentsOfDirectory(at: old, includingPropertiesForKeys: nil)
        else { return }
        for item in items {
            let target = root.appendingPathComponent(item.lastPathComponent)
            if files.fileExists(atPath: target.path) {
                try? files.removeItem(at: item)
            } else {
                try? files.moveItem(at: item, to: target)
            }
        }
        try? files.removeItem(at: old)
    }
}

enum TextCleanup {
    /// Trims the text and collapses runs of spaces; the words are the model's.
    static func tidy(_ text: String) -> String {
        text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Takes off the full stop the text ends with, for chat; an ellipsis, `?` and `!` stay.
    /// Before the dictionary, so a spoken "마침표" still writes one.
    static func dropFinalStop(_ text: String) -> String {
        guard let last = text.last, ".。".contains(last) else { return text }
        let rest = text.dropLast()
        if let before = rest.last, ".。".contains(before) { return text }
        return String(rest).trimmingCharacters(in: .whitespaces)
    }

    /// The model's text as it is inserted, before the dictionary.
    static func finish(_ text: String) -> String {
        let text = tidy(text)
        return SharedSettings.finalFullStop ? text : dropFinalStop(text)
    }
}

enum Memory {
    /// What the system charges to the process, in megabytes (Xcode's memory gauge).
    static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }

    /// What is left before the system ends the process; 0 where no limit is reported (a
    /// simulator).
    static func availableMB() -> Double {
        Double(os_proc_available_memory()) / 1_048_576
    }
}

/// Cohere Transcribe 2 (Nano or the 2B model) through FluidAudio's Core ML pipeline. The app
/// runs it, and so does the keyboard when it dictates on its own.
final class CohereRunner {
    let model: CohereAsrConfig.Model
    private let pipeline = CoherePipeline()
    private var session: EncoderSession?

    init(model: CohereAsrConfig.Model) {
        self.model = model
    }

    var directory: URL {
        ModelStorage.root.appendingPathComponent(model.repo.folderName, isDirectory: true)
    }

    /// Written after a download finished, so an interrupted one is not taken for a model.
    var marker: URL { directory.appendingPathComponent(".complete") }

    var isDownloaded: Bool { FileManager.default.fileExists(atPath: marker.path) }

    var isLoaded: Bool { session != nil }

    #if DEBUG
    // Explicit comparisons use a separate cache, independent of automatic routing.
    var hikeShortEncoder = false
    private var shortBenchmark: Bool {
        let args = ProcessInfo.processInfo.arguments
        guard model == .transcribe2Nano, args.contains("-autobench") else { return false }
        return args.contains("-benchHiKE") ? hikeShortEncoder : args.contains("-benchShort10")
    }

    private func benchmarkEncoder() async throws -> URL {
        let files = FileManager.default
        let package = URL.documentsDirectory.appendingPathComponent("Short10.mlpackage")
        let folder = URL.cachesDirectory.appendingPathComponent("Short10")
        let target = folder.appendingPathComponent("cohere_encoder.mlmodelc")
        if !files.fileExists(atPath: target.path) || ProcessInfo.processInfo.arguments.contains("-benchRecompile") {
            let compiled = try await MLModel.compileModel(at: package)
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            if files.fileExists(atPath: target.path) { try files.removeItem(at: target) }
            try files.moveItem(at: compiled, to: target)
        }
        return folder
    }
    #endif

    /// Loads the model from the files on the device; it never downloads. Returns the seconds
    /// the load and the first, slow prediction took.
    @discardableResult
    func load(encoder: MLComputeUnits = .cpuOnly, decoder: MLComputeUnits = .cpuOnly, warmUp: Bool = true)
        async throws -> (load: Double, warmUp: Double)
    {
        guard session == nil else { return (0, 0) }
        // Both models run on the CPU. Measured on an iPhone 18 Pro: Nano loads in 1.3 s and
        // takes 60 MB there; on the Neural Engine every launch of the app spends 27 s
        // compiling it and it takes 720 MB, to transcribe 8 s of speech in 0.21 s instead
        // of 0.35 s. The 2B model's encoder does not fit the Neural Engine at all: asked
        // for it, Core ML runs it on the CPU anyway, after a longer load.
        let started = Date()
        var automatic = model == .transcribe2Nano && encoder == .cpuOnly && decoder == .cpuOnly
        var primary = directory
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-autobench") && !args.contains("-benchRouting") {
            automatic = false
            if shortBenchmark { primary = try await benchmarkEncoder() }
        }
        #endif
        let current = EncoderSession(model: model, directory: directory, primary: primary,
                                     encoder: encoder, decoder: decoder, automatic: automatic)
        let (loaded, _) = try await current.select(short: true)
        let loadSeconds = Date().timeIntervalSince(started)
        // The first prediction after a load is slow; spend it here, not on a dictation.
        if warmUp {
            _ = try? await pipeline.transcribeLong(
                audio: [Float](repeating: 0, count: Audio.sampleRate), models: loaded, language: .english)
        }
        session = current
        return (loadSeconds, Date().timeIntervalSince(started) - loadSeconds)
    }

    func unload() {
        session = nil
    }

    /// `samples` are 16 kHz mono, in -1...1.
    func transcribe(
        _ samples: [Float], language: LanguageMode, pair: [Language], clean: Bool, isLive: Bool
    ) async throws -> String {
        guard let session else { throw CohereRunnerError.notLoaded }

        #if DEBUG
        // Leave room for a boundary frame. Never truncate a longer recording.
        if shortBenchmark && samples.count >= 10 * Audio.sampleRate {
            throw CohereRunnerError.exceedsBenchmarkWindow
        }
        #endif
        let (loaded, short) = try await session.select(short: Short10.accepts(samples.count))
        do {
            return try await decode(samples, models: loaded, language: language,
                                    pair: pair, clean: clean, isLive: isLive)
        } catch {
            guard short, !Task.isCancelled else { throw error }
            let (full, _) = try await session.retryFull()
            return try await decode(samples, models: full, language: language,
                                    pair: pair, clean: clean, isLive: isLive)
        }
    }

    #if DEBUG
    var usingShort10: Bool {
        get async { await session?.isShort ?? false }
    }
    #endif

    private func decode(
        _ samples: [Float], models: CoherePipeline.LoadedModels, language: LanguageMode,
        pair: [Language], clean: Bool, isLive: Bool
    ) async throws -> String {
        var audio = samples
        // The model invents sentences on very short audio: give it at least a second.
        if audio.count < Audio.sampleRate {
            audio.append(contentsOf: [Float](repeating: 0, count: Audio.sampleRate - audio.count))
        }
        let seconds = Float(audio.count) / Float(Audio.sampleRate)

        let mode: CohereAsrConfig.TranscriptMode = clean ? .clean : .verbatim
        // A dictation longer than one 35 s window is cut at pauses instead of into
        // overlapping windows: dictated speech has pauses, and no text has to be merged.
        let chunking: CoherePipeline.ChunkingMode =
            seconds > CohereAsrConfig.maxAudioSeconds ? .pauseAligned(maxSeconds: 28, searchSeconds: 10) : .automatic

        func run(_ language: CohereAsrConfig.Language?) async throws -> String {
            try await pipeline.transcribeLong(
                audio: audio, models: models, language: language, transcriptMode: mode, chunking: chunking
            ).text
        }

        switch language {
        case let .only(language): return try await run(CohereAsrConfig.Language(rawValue: language.code))
        case .mixed:
            // Detection writes both languages as spoken (measured: with the Korean label a
            // short "nice" becomes "나이스"). On faint or noisy audio it can settle on a
            // third language; then the label of the user's first language is the better guess.
            let detected = try await run(nil)
            guard Self.hasOtherScript(detected, than: pair), !isLive else { return detected }
            return try await run(pair.first.flatMap { CohereAsrConfig.Language(rawValue: $0.code) })
        }
    }

    /// Whether the text has letters that none of `languages` is written with.
    static func hasOtherScript(_ text: String, than languages: [Language]) -> Bool {
        languages.hasOtherScript(text)
    }
}

enum CohereRunnerError: Error {
    #if DEBUG
    case exceedsBenchmarkWindow
    #endif
    case notLoaded
}

/// Runs speech work on one queue of its own, each step inside an autorelease pool.
///
/// On Swift's shared threads the Core ML arrays a pass leaves behind (about 0.4 MB for
/// every token decoded) are only let go when a thread happens to go idle. Measured on an
/// iPhone 18 Pro, 15 passes over a growing recording took the process from 64 MB to
/// 330 MB; on this queue it stays near 45 to 75 MB. A keyboard may use 177 MB in all.
/// One queue also keeps two passes from running at once.
final class SpeechExecutor: TaskExecutor {
    static let shared = SpeechExecutor()
    private let queue = DispatchQueue(label: "so.dou.bilingual.speech", qos: .userInitiated)

    func enqueue(_ job: consuming ExecutorJob) {
        // A task of low priority (the keyboard's live text) runs at that priority, so what
        // records the microphone meanwhile keeps the CPU it needs.
        let priority = job.priority.rawValue
        let qos: DispatchQoS = priority != 0 && priority <= TaskPriority.utility.rawValue ? .utility : .userInitiated
        let job = UnownedJob(job)
        queue.async(qos: qos, flags: .enforceQoS) {
            autoreleasepool { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
        }
    }

    static func run<T: Sendable>(_ work: @escaping @Sendable () async -> T) async -> T {
        await withTaskExecutorPreference(shared) { await work() }
    }

    static func run<T: Sendable>(_ work: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withTaskExecutorPreference(shared) { try await work() }
    }
}

/// Reads the footprint every few milliseconds on its own thread and keeps the highest.
final class PeakSampler {
    private let lock = NSLock()
    private var peak = Memory.footprintMB()
    private var running = true

    init() {
        Thread.detachNewThread { [self] in
            while true {
                lock.lock()
                let go = running
                peak = max(peak, Memory.footprintMB())
                lock.unlock()
                if !go { return }
                usleep(5_000)
            }
        }
    }

    func stop() -> Double {
        lock.lock()
        defer { lock.unlock() }
        running = false
        return max(peak, Memory.footprintMB())
    }
}

/// Turns how loud audio buffers are into a 0...1 level for a meter.
///
/// Microphones hand speech over at very different loudness (the keyboard's web microphone
/// has no gain control and is some 20 dB quieter than the app's), so a fixed scale leaves
/// the meter flat on one of them. The level is measured above the room's own noise instead.
struct LevelMeter {
    private(set) var level: Float = 0
    /// The loudest and quietest buffer since `reset`, in dBFS, for the log.
    private(set) var range: (low: Float, high: Float)?
    private var floor: Float?

    mutating func add(rms: Float, seconds: Double) {
        // All zeros is a muted microphone, not a quiet room.
        guard rms > 0 else {
            level *= 0.7
            return
        }
        let db = 20 * log10(rms)
        range = (min(range?.low ?? db, db), max(range?.high ?? db, db))
        // The floor follows a quieter moment at once and creeps up otherwise, so a pause
        // between words sets it and a long sentence does not.
        let known = floor ?? min(db, -40)
        let floor = min(max(db < known ? db : known + Float(1.5 * seconds), -72), -30)
        self.floor = floor
        // Speech stands 10 to 30 dB above the room.
        let target = min(max((db - floor - 6) / 22, 0), 1)
        level += (target - level) * (target > level ? 0.75 : 0.35)
    }

    mutating func reset() {
        level = 0
        floor = nil
        range = nil
    }
}

/// Cache only one encoder/decoder pair, including in the memory-limited keyboard.
/// Each caller holds its own result across awaits so a live pass cannot redirect
/// a concurrent final pass to a shorter window.
private actor EncoderSession {
    private let model: CohereAsrConfig.Model
    private let directory: URL
    private let primary: URL
    private let encoder: MLComputeUnits
    private let decoder: MLComputeUnits
    private var automatic: Bool
    private var cached: CoherePipeline.LoadedModels?
    private(set) var isShort = false

    init(model: CohereAsrConfig.Model, directory: URL, primary: URL,
         encoder: MLComputeUnits, decoder: MLComputeUnits, automatic: Bool) {
        self.model = model
        self.directory = directory
        self.primary = primary
        self.encoder = encoder
        self.decoder = decoder
        self.automatic = automatic
    }

    func select(short: Bool) async throws -> (CoherePipeline.LoadedModels, Bool) {
        let useShort = short && automatic && Short10.installed(in: directory)
        if let cached, isShort == useShort { return (cached, useShort) }
        cached = nil
        do {
            let loaded = try await CoherePipeline.loadModels(
                encoderDir: useShort ? Short10.directory(in: directory) : primary,
                decoderDir: directory, vocabDir: directory, model: model,
                encoderComputeUnits: encoder, decoderComputeUnits: decoder)
            cached = loaded
            isShort = useShort
            return (loaded, useShort)
        } catch {
            guard useShort, !Task.isCancelled else { throw error }
            return try await retryFull()
        }
    }

    func retryFull() async throws -> (CoherePipeline.LoadedModels, Bool) {
        automatic = false
        return try await select(short: false)
    }
}
