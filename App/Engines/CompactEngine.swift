import Foundation
import SherpaOnnxC

/// App only. The standalone keyboard has a much smaller memory budget.
final class CompactEngine: SpeechEngine {
    let id = EngineID.cohereCompact
    private let files = CompactDownload(directory: ModelStorage.root.appendingPathComponent("NanoCompactONNX"))
    private let lock = NSLock()
    private var recognizer: CompactRecognizer?

    func isDownloaded() async -> Bool { files.complete }

    func download(progress: @escaping @Sendable (Double) -> Void) async throws {
        try await files.download(progress: progress)
    }

    var isLoaded: Bool { lock.withLock { recognizer != nil } }

    func load() async throws {
        guard !isLoaded else { return }
        guard files.complete else { throw EngineError.notDownloaded(id) }
        let loaded = try CompactRecognizer(directory: files.directory)
        try Task.checkCancellation()
        lock.withLock { recognizer = loaded }
    }

    func unload() { lock.withLock { recognizer = nil } }

    func deleteFiles() async throws {
        unload()
        if FileManager.default.fileExists(atPath: files.directory.path) {
            try FileManager.default.removeItem(at: files.directory)
        }
    }

    func transcribe(_ samples: [Float], options: TranscribeOptions) async throws -> String {
        guard let loaded = lock.withLock({ recognizer }) else { throw EngineError.notLoaded(id) }
        return try await loaded.transcribe(samples, options: options)
    }
}

/// Serialize live and final passes. The C API reports initialization failure without
/// terminating the app, and the pointers to paths only need to live during creation.
private actor CompactRecognizer {
    private let handle: OpaquePointer

    init(directory: URL) throws {
        let created = directory.appendingPathComponent("tokens.txt").path.withCString { tokens in
            directory.appendingPathComponent("encoder.onnx").path.withCString { encoder in
                directory.appendingPathComponent("decoder.onnx").path.withCString { decoder in
                    "en".withCString { language in
                        var config = SherpaOnnxOfflineRecognizerConfig()
                        config.feat_config.sample_rate = Int32(Audio.sampleRate)
                        config.feat_config.feature_dim = 80
                        config.model_config.tokens = tokens
                        config.model_config.num_threads = 4
                        config.model_config.cohere_transcribe = SherpaOnnxOfflineCohereTranscribeModelConfig(
                            encoder: encoder, decoder: decoder, language: language, use_punct: 1, use_itn: 1)
                        return SherpaOnnxCreateOfflineRecognizer(&config)
                    }
                }
            }
        }
        guard let created else { throw EngineError.unsupported(UIStrings.text("ui_could_not_open_nano_compact")) }
        handle = created
    }

    deinit { SherpaOnnxDestroyOfflineRecognizer(handle) }

    func transcribe(_ samples: [Float], options: TranscribeOptions) throws -> String {
        let label: Language
        switch options.language {
        case .only(let language): label = language
        case .mixed: label = options.pair.compactHint
        }
        var result = [String]()
        for range in CompactChunks.ranges(samples) {
            try Task.checkCancellation()
            var piece = Array(samples[range])
            if piece.count < Audio.sampleRate {
                piece += Array(repeating: 0, count: Audio.sampleRate - piece.count)
            }
            var text = try decode(piece, language: label, clean: options.clean)
            if options.language == .mixed, !options.isLive,
                CohereRunner.hasOtherScript(text, than: options.pair),
                let other = options.pair.first(where: { $0 != label })
            {
                try Task.checkCancellation()
                text = try decode(piece, language: other, clean: options.clean)
            }
            result.append(text)
        }
        return result.joined(separator: label.usesHan ? "" : " ")
    }

    private func decode(_ audio: [Float], language: Language, clean: Bool) throws -> String {
        guard let stream = SherpaOnnxCreateOfflineStream(handle) else {
            throw EngineError.unsupported(UIStrings.text("ui_could_not_start_nano_compact"))
        }
        defer { SherpaOnnxDestroyOfflineStream(stream) }
        SherpaOnnxOfflineStreamSetOption(stream, "language", language.code)
        SherpaOnnxOfflineStreamSetOption(stream, "use_itn", clean ? "1" : "0")
        SherpaOnnxAcceptWaveformOffline(stream, Int32(Audio.sampleRate), audio, Int32(audio.count))
        SherpaOnnxDecodeOfflineStream(handle, stream)
        guard let result = SherpaOnnxGetOfflineStreamResult(stream) else {
            throw EngineError.unsupported(UIStrings.text("ui_nano_compact_could_not_transcribe_this_recording"))
        }
        defer { SherpaOnnxDestroyOfflineRecognizerResult(result) }
        guard let text = result.pointee.text else { return "" }
        return String(cString: text).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum CompactChunks {
    /// Like Android, cut at the quietest 100 ms in the last ten seconds of each 28 s window.
    static func ranges(_ samples: [Float]) -> [Range<Int>] {
        let rate = Audio.sampleRate
        let frame = rate / 10
        var start = 0
        var result: [Range<Int>] = []
        while samples.count - start > 28 * rate {
            let end = start + 28 * rate
            var cut = end
            var best = Float.infinity
            for i in stride(from: end - 10 * rate, through: end - frame, by: frame) {
                let energy = samples[i..<(i + frame)].reduce(Float(0)) { $0 + $1 * $1 }
                if energy <= best {
                    best = energy
                    cut = i + frame / 2
                }
            }
            result.append(start..<cut)
            start = cut
        }
        if start < samples.count { result.append(start..<samples.count) }
        return result
    }
}
