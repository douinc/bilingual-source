import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension TinyFiles {
    /// Do not replace these files in the bucket: apps already installed would refuse the new ones.
    private static let base = "https://huggingface.co/buckets/douinc/TinyASR-bucket/resolve/models"

    func download(_ pair: [Language], progress: @escaping @Sendable (Double) -> Void) async throws {
        let files = FileManager.default
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        let parts = Self.needed(pair)
        let total = Double(parts.reduce(0) { $0 + $1.bytes })
        var done: Int64 = 0
        for part in parts {
            try Task.checkCancellation()
            if !has(part) {
                let (temp, response) = try await CompactDownload.fetch(URL(string: "\(Self.base)/\(part.name).gz")!) { [done] bytes in
                    progress(Double(done + min(bytes, part.bytes)) / total)
                }
                defer { try? files.removeItem(at: temp) }
                guard (response as? HTTPURLResponse)?.statusCode == 200, try CompactDownload.hash(temp) == part.hash
                else { throw EngineError.unsupported(UIStrings.text("ui_download_verification_failed") + " \(part.name)") }
                let packed = try Data(contentsOf: temp, options: .mappedIfSafe)
                // Atomic: an interrupted write leaves no file under this name.
                try Gzip.unpack(packed).write(to: url(part), options: .atomic)
            }
            done += part.bytes
            progress(Double(done) / total)
        }
    }
}

enum Gzip {
    /// Where the compressed data starts, after a header of RFC 1952.
    static func body(_ data: Data) -> Data? {
        let bytes = [UInt8](data.prefix(1024))
        guard data.count > 18, bytes[0] == 0x1f, bytes[1] == 0x8b, bytes[2] == 8 else { return nil }
        let flags = bytes[3]
        // Only a file name may follow the fixed part in the files the app downloads.
        guard flags & ~0x08 == 0 else { return nil }
        var start = 10
        if flags & 0x08 != 0 {
            guard let end = bytes[start...].firstIndex(of: 0) else { return nil }
            start = end + 1
        }
        return data.subdata(in: (data.startIndex + start)..<(data.endIndex - 8))
    }

    static func unpack(_ data: Data) throws -> Data {
        guard let body = body(data) else { throw CocoaError(.fileReadCorruptFile) }
        #if canImport(Darwin)
        return try (body as NSData).decompressed(using: .zlib) as Data
        #else
        throw CocoaError(.featureUnsupported)
        #endif
    }
}

/// TinyASR in the app, with every model of the user's languages in memory.
final class TinyEngine: SpeechEngine {
    let id = EngineID.tinyASR
    private let files = TinyFiles()
    private let lock = NSLock()
    private var recognizer: TinyRecognizer?

    func isDownloaded() async -> Bool { files.complete(SharedSettings.languages) }

    func download(progress: @escaping @Sendable (Double) -> Void) async throws {
        try await files.download(SharedSettings.languages, progress: progress)
    }

    /// Not after the user chose other languages: those may need other models.
    var isLoaded: Bool { lock.withLock { recognizer?.covers(SharedSettings.languages) ?? false } }

    func load() async throws {
        guard !isLoaded else { return }
        let pair = SharedSettings.languages
        guard files.complete(pair) else { throw EngineError.notDownloaded(id) }
        unload()
        let loaded = try TinyRecognizer(files: files, pair: pair, keepsAll: true)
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
        guard let loaded = lock.withLock({ recognizer }), loaded.covers(options.pair) else { throw EngineError.notLoaded(id) }
        return try await loaded.transcribe(
            samples, language: options.language, pair: options.pair,
            hints: TinyMix.hints(SharedSettings.lexiconEntries.map(\.written)), isLive: options.isLive)
    }
}
