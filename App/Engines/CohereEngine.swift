import CoreML
import FluidAudio
import Foundation

/// Cohere Transcribe 2 (Nano or the 2B model) as one of the app's engines.
final class CohereEngine: SpeechEngine {
    let id: EngineID
    private let runner: CohereRunner

    // Configure FluidAudio once before the first model check or download.
    // Keep its on-disk layout so existing models still work offline.
    private static let configureMirrors: Void = {
        let nano = Repo.cohereTranscribe2NanoCoreml.remotePath
        let full = Repo.cohereTranscribe2Coreml.remotePath
        ModelRegistry.repoOverrides = [
            nano: "douinc/cohere-transcribe-2.0-nano-coreml",
            full: "douinc/cohere-transcribe-2.0-coreml",
        ]
        ModelRegistry.revisionOverrides = [
            nano: "11a509d9deaab3369c8fbb9cbb77b9ae5f4420c8",
            full: "4527ff1d73eb704903427483f7fee356090be8de",
        ]
    }()

    init(id: EngineID) {
        _ = Self.configureMirrors
        self.id = id
        runner = CohereRunner(model: id == .cohere2B ? .transcribe2 : .transcribe2Nano)
    }

    func isDownloaded() async -> Bool {
        let downloaded = runner.isDownloaded
        if downloaded && id == .cohereNano {
            // Upgrades also prepare Short10 for standalone keyboard dictation.
            let directory = runner.directory
            Task { await Short10Installer.shared.prepare(in: directory) }
        }
        return downloaded
    }

    func download(progress: @escaping @Sendable (Double) -> Void) async throws {
        try await ModelHub.download(runner.model.repo, to: ModelStorage.root) { update in
            progress(update.fractionCompleted)
        }
        FileManager.default.createFile(atPath: runner.marker.path, contents: Data())
        if id == .cohereNano { await Short10Installer.shared.prepare(in: runner.directory) }
    }

    var isLoaded: Bool { runner.isLoaded }

    func load() async throws {
        guard !runner.isLoaded else { return }
        guard runner.isDownloaded else { throw EngineError.notDownloaded(id) }
        let took = try await runner.load(
            encoder: Self.units("cohereEncoderUnits") ?? .cpuOnly,
            decoder: Self.units("cohereDecoderUnits") ?? .cpuOnly)
        print(String(format: "COHERE %@ load %.2fs warm-up %.2fs", runner.model.rawValue, took.load, took.warmUp))
    }

    /// Test hook: `-cohereEncoderUnits cpu|gpu|all|ane` overrides where a model runs.
    private static func units(_ key: String) -> MLComputeUnits? {
        switch UserDefaults.standard.string(forKey: key) {
        case "cpu": return .cpuOnly
        case "gpu": return .cpuAndGPU
        case "all": return .all
        case "ane": return .cpuAndNeuralEngine
        default: return nil
        }
    }

    func unload() {
        runner.unload()
    }

    func deleteFiles() async throws {
        unload()
        if FileManager.default.fileExists(atPath: runner.directory.path) {
            try FileManager.default.removeItem(at: runner.directory)
        }
    }

    func transcribe(_ samples: [Float], options: TranscribeOptions) async throws -> String {
        guard runner.isLoaded else { throw EngineError.notLoaded(id) }
        return try await runner.transcribe(
            samples, language: options.language, pair: options.pair, clean: options.clean, isLive: options.isLive)
    }
}
