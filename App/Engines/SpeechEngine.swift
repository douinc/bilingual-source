import Foundation

/// The speech models the app can run. All of them run on the device.
enum EngineID: String, CaseIterable, Codable, Identifiable {
    case cohereNano
    case cohereCompact
    case tinyASR
    case cohere2B
    case apple

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cohereNano: return "Cohere Transcribe 2 Nano"
        case .cohereCompact: return "Nano Compact"
        case .tinyASR: return "TinyASR"
        case .cohere2B: return "Cohere Transcribe 2"
        case .apple: return "Apple Speech"
        }
    }

    var summary: String {
        switch self {
        case .cohereNano:
            return UIStrings.text("ui_450m_parameters_supports_dictation_in_14_languages")
        case .cohereCompact:
            return UIStrings.text("ui_cohere_transcribe_2_nano_for_the_app")
        case .tinyASR:
            return UIStrings.text("ui_tinyasr_summary") + " " + UIStrings.text("ui_keyboard_alone_uses_tinyasr")
        case .cohere2B:
            return UIStrings.text("ui_2b_parameters_cohere_measures_about_half_the")
        case .apple:
            return UIStrings.text("ui_the_system_s_own_model_uses_one")
        }
    }

    var sizeLabel: String {
        switch self {
        case .cohereNano: return "530 MB"
        case .cohereCompact: return "480 MB"
        case .tinyASR:
            // Depends on the languages: some share a model.
            return "\(TinyFiles.needed(SharedSettings.languages).reduce(0) { $0 + $1.bytes } / 1_000_000) MB"
        case .cohere2B: return "4.3 GB"
        case .apple: return UIStrings.text("ui_system")
        }
    }

    var isExperimental: Bool { self == .cohere2B || self == .cohereCompact || self == .tinyASR }

    /// Fast enough to transcribe again and again while the user is still speaking.
    var supportsLiveText: Bool { self == .cohereNano || self == .cohereCompact || self == .tinyASR }
}

struct TranscribeOptions {
    var language: LanguageMode = .mixed
    /// The user's two languages: what mixed speech is expected to be in.
    var pair: [Language] = SharedSettings.languages
    /// Leave out filler words and repetitions, where the model can.
    var clean = true
    /// A pass over a dictation that is still running: speed matters more than the last word.
    var isLive = false
}

protocol SpeechEngine: AnyObject {
    var id: EngineID { get }
    /// Whether the model's files are on the device.
    func isDownloaded() async -> Bool
    func download(progress: @escaping @Sendable (Double) -> Void) async throws
    var isLoaded: Bool { get }
    /// Loads the model into memory. Throws if it is not downloaded.
    func load() async throws
    func unload()
    func deleteFiles() async throws
    /// `samples` are 16 kHz mono, in -1...1.
    func transcribe(_ samples: [Float], options: TranscribeOptions) async throws -> String
}

enum EngineError: LocalizedError {
    case notDownloaded(EngineID)
    case notLoaded(EngineID)
    case unsupported(String)

    var errorDescription: String? {
        switch self {
        case .notDownloaded(let id): return UIStrings.text("ui_model_not_downloaded") + " \(id.title)"
        case .notLoaded(let id): return UIStrings.text("ui_model_not_loaded") + " \(id.title)"
        case .unsupported(let reason): return reason
        }
    }
}
