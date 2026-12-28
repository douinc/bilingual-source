import AVFoundation
import Foundation
import Speech

/// The system's on-device transcriber (SpeechAnalyzer). It takes one language per request.
final class AppleSpeechEngine: SpeechEngine {
    let id = EngineID.apple
    private var ready = false

    private func transcriber(for language: Language) -> SpeechTranscriber {
        SpeechTranscriber(locale: Locale(identifier: language.localeIdentifier), preset: .transcription)
    }

    /// The models of the user's two languages.
    private var modules: [any SpeechModule] {
        SharedSettings.languages.map { transcriber(for: $0) }
    }

    func isDownloaded() async -> Bool {
        await AssetInventory.status(forModules: modules) == .installed
    }

    func download(progress: @escaping @Sendable (Double) -> Void) async throws {
        guard let request = try await AssetInventory.assetInstallationRequest(supporting: modules) else {
            progress(1)
            return
        }
        let observation = request.progress.observe(\.fractionCompleted) { value, _ in
            progress(value.fractionCompleted)
        }
        defer { observation.invalidate() }
        try await request.downloadAndInstall()
    }

    var isLoaded: Bool { ready }

    func load() async throws {
        guard await isDownloaded() else { throw EngineError.notDownloaded(id) }
        ready = true
    }

    func unload() {
        ready = false
    }

    func deleteFiles() async throws {
        // The system owns these assets and removes them itself when they go unused.
        unload()
    }

    func transcribe(_ samples: [Float], options: TranscribeOptions) async throws -> String {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathExtension("wav")
        defer { try? FileManager.default.removeItem(at: url) }
        try WavFile.write(samples, to: url)

        // Mixed speech goes to the model of the first language: it at least keeps that right.
        var language = options.pair.first ?? .korean
        if case let .only(one) = options.language { language = one }
        let transcriber = transcriber(for: language)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let file = try AVAudioFile(forReading: url)

        async let collected: String = {
            var text = ""
            for try await result in transcriber.results {
                text += String(result.text.characters)
            }
            return text
        }()

        if let last = try await analyzer.analyzeSequence(from: file) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await collected
    }
}
