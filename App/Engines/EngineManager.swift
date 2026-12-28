import Foundation
import SwiftUI

enum ModelState: Equatable {
    case notDownloaded
    case downloading(Double)
    case downloaded
    case loading
    case ready
    case failed(String)

    var isUsable: Bool { self == .downloaded || self == .loading || self == .ready }
}

struct Transcript {
    var text: String
    var engine: EngineID
    var audioSeconds: Double
    var processSeconds: Double
}

/// Owns the speech engines: which one is selected, what is downloaded, what is in memory.
@MainActor
final class EngineManager: ObservableObject {
    static let shared = EngineManager()

    @Published private(set) var states: [EngineID: ModelState] = [:]
    @Published var selected: EngineID {
        didSet {
            guard selected != oldValue else { return }
            UserDefaults.standard.set(selected.rawValue, forKey: "selectedEngine")
            // One model in memory at a time: the others give theirs back.
            for (id, engine) in engines where id != selected && engine.isLoaded {
                engine.unload()
                states[id] = .downloaded
            }
        }
    }

    private let engines: [EngineID: SpeechEngine]
    private var loadTasks: [EngineID: Task<Void, Error>] = [:]

    private init() {
        engines = [
            .cohereNano: CohereEngine(id: .cohereNano),
            .cohereCompact: CompactEngine(),
            .tinyASR: TinyEngine(),
            .cohere2B: CohereEngine(id: .cohere2B),
            .apple: AppleSpeechEngine(),
        ]
        selected = EngineID(rawValue: UserDefaults.standard.string(forKey: "selectedEngine") ?? "") ?? .cohereNano
        for id in EngineID.allCases { states[id] = .notDownloaded }
        ModelStorage.migrateFromAppContainer()
        Task { await refresh() }
    }

    func state(_ id: EngineID) -> ModelState { states[id] ?? .notDownloaded }

    func refresh() async {
        for id in EngineID.allCases {
            if case .downloading = state(id) { continue }
            if state(id) == .loading { continue }
            guard let engine = engines[id] else { continue }
            if engine.isLoaded {
                states[id] = .ready
            } else {
                states[id] = await engine.isDownloaded() ? .downloaded : .notDownloaded
            }
        }
    }

    func download(_ id: EngineID) async {
        guard let engine = engines[id] else { return }
        if case .downloading = state(id) { return }
        states[id] = .downloading(0)
        // A download stops when the app leaves the foreground, so keep the screen on.
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }
        do {
            try await engine.download { [weak self] fraction in
                Task { @MainActor in
                    guard let self, case .downloading = self.state(id) else { return }
                    self.states[id] = .downloading(fraction)
                }
            }
            states[id] = .downloaded
        } catch {
            states[id] = .failed(error.localizedDescription)
        }
    }

    func delete(_ id: EngineID) async {
        guard let engine = engines[id] else { return }
        loadTasks[id]?.cancel()
        loadTasks[id] = nil
        try? await engine.deleteFiles()
        states[id] = await engine.isDownloaded() ? .downloaded : .notDownloaded
    }

    /// Loads the engine into memory if it is not there. Calls made while it loads wait for
    /// the same load.
    func ensureLoaded(_ id: EngineID) async throws {
        guard let engine = engines[id] else { return }
        if engine.isLoaded {
            states[id] = .ready
            return
        }
        if let running = loadTasks[id] {
            try await running.value
            return
        }
        guard await engine.isDownloaded() else {
            states[id] = .notDownloaded
            throw EngineError.notDownloaded(id)
        }
        states[id] = .loading
        let task = Task { try await engine.load() }
        loadTasks[id] = task
        defer { loadTasks[id] = nil }
        do {
            try await task.value
            states[id] = .ready
        } catch {
            states[id] = .failed(error.localizedDescription)
            throw error
        }
    }

    func transcribe(
        _ samples: [Float], engine id: EngineID? = nil, language: LanguageMode? = nil, live: Bool = false
    ) async throws -> Transcript {
        let id = id ?? selected
        guard let engine = engines[id] else { throw EngineError.notLoaded(id) }
        try await ensureLoaded(id)
        let options = TranscribeOptions(
            language: language ?? SharedSettings.languageMode, pair: SharedSettings.languages,
            clean: SharedSettings.cleanTranscript, isLive: live)
        let started = Date()
        let raw = try await engine.transcribe(samples, options: options)
        return Transcript(
            text: TextCleanup.tidy(raw), engine: id,
            audioSeconds: Double(samples.count) / Double(Audio.sampleRate),
            processSeconds: Date().timeIntervalSince(started))
    }
}
