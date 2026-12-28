import CoreML
import Foundation

/// A speech model small enough for the keyboard's own process, and what it costs there.
protocol KeyboardSpeech: AnyObject {
    var name: String { get }
    var isDownloaded: Bool { get }
    var isLoaded: Bool { get }
    /// What the loaded model takes, and what a pass takes on top while it runs.
    var modelMB: Double { get }
    var passMB: Double { get }
    /// The longest dictation where iOS gives a keyboard this much; 0 where a pass does not fit.
    func maxSeconds(limitMB: Double) -> Int
    /// Loads the model. Returns the seconds the load and the first, slow pass took.
    func prepare(warmUp: Bool) async throws -> (load: Double, warmUp: Double)
    func unload()
    func transcribe(_ samples: [Float], language: LanguageMode, pair: [Language], clean: Bool, isLive: Bool)
        async throws -> String
}

/// iOS ends a keyboard that uses more than 177 MB (iPhone 18 Pro, iOS 27). Nano's encoder takes
/// a fixed 35 s window, and on the CPU that costs 126 MB for the length of a pass, whatever was
/// said; the loaded model itself is 14 MB.
extension CohereRunner: KeyboardSpeech {
    var name: String { "Nano" }
    var modelMB: Double { 14 }
    var passMB: Double { 126 }

    func maxSeconds(limitMB: Double) -> Int { limitMB >= 172 ? 15 : limitMB >= 160 ? 10 : 0 }

    func prepare(warmUp: Bool) async throws -> (load: Double, warmUp: Double) {
        try await load(encoder: .cpuOnly, decoder: .cpuOnly, warmUp: warmUp)
    }
}

/// TinyASR with one model in memory at a time.
///
/// Its costs were measured on a Linux computer (2026-12-28), not on an iPhone: 51 MB loaded, 21 MB
/// more for 8 s of speech and 41 MB for 28 s. `keyboard.log` has what it takes on a phone.
/// Check that before raising the 15 s.
final class TinyKeyboardSpeech: KeyboardSpeech {
    let name = "TinyASR"
    let modelMB = 52.0
    let passMB = 34.0
    private let lock = NSLock()
    private var recognizer: TinyRecognizer?

    var isDownloaded: Bool { TinyFiles().complete(SharedSettings.languages) }

    /// Not after the user chose other languages: those may need other models.
    var isLoaded: Bool { lock.withLock { recognizer?.covers(SharedSettings.languages) ?? false } }

    func maxSeconds(limitMB: Double) -> Int { limitMB >= 130 ? 15 : 0 }

    func prepare(warmUp: Bool) async throws -> (load: Double, warmUp: Double) {
        guard !isLoaded else { return (0, 0) }
        unload()
        let started = Date()
        let loaded = try TinyRecognizer(files: TinyFiles(), pair: SharedSettings.languages, keepsAll: false)
        lock.withLock { recognizer = loaded }
        return (Date().timeIntervalSince(started), 0)
    }

    func unload() { lock.withLock { recognizer = nil } }

    func transcribe(_ samples: [Float], language: LanguageMode, pair: [Language], clean: Bool, isLive: Bool)
        async throws -> String
    {
        guard let loaded = lock.withLock({ recognizer }), loaded.covers(pair) else { throw CohereRunnerError.notLoaded }
        return try await loaded.transcribe(
            samples, language: language, pair: pair,
            hints: TinyMix.hints(SharedSettings.lexiconEntries.map(\.written)), isLive: isLive)
    }
}
