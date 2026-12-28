import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// The ONNX graph and its external weights must come from the same release.
struct CompactDownload {
    let directory: URL
    private static let revision = "ce314e84b6375d25219ad377a70b16bfa87210be"
    private static let repo = "douinc/cohere-transcribe-2.0-nano-sherpa-onnx-compact"
    private static let parts: [(name: String, bytes: Int64, hash: String)] = [
        ("tokens.txt", 207_432, "21ab6cd6f8e45f78021764f2e904e66434ff3a82508463a7f0a218eada320899"),
        ("encoder.onnx", 378_953, "fe9533c8ca1751a387f953dee23630b93af3a4200753e8c9adc024fb8d13f8c2"),
        ("decoder.onnx", 362_558, "761befa0e417423e3a57e5d7f04a6f9135779abc949ee8009e5973c5dababb5a"),
        ("decoder.onnx.data", 103_862_272, "d920308c540eda9bbd5b704ceb0abfc4bc89c8621c86903418baf24c3a786369"),
        ("encoder.onnx.data", 375_134_208, "11578f6b291907a062353bdd0fdfb96d68bf12283b007d9638e5fbd0ae24d984"),
    ]

    private var marker: URL { directory.appendingPathComponent(".complete") }

    var complete: Bool {
        (try? Data(contentsOf: marker)) == Data(Self.revision.utf8) && Self.parts.allSatisfy {
            Self.size(directory.appendingPathComponent($0.name)) == $0.bytes
        }
    }

    private static func size(_ url: URL) -> Int64? {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attrs?[.size] as? NSNumber)?.int64Value
    }

    static func hash(_ url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hash = SHA256()
        while let chunk = try file.read(upToCount: 1 << 20), !chunk.isEmpty {
            try Task.checkCancellation()
            hash.update(data: chunk)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func fetch(_ url: URL, progress: @escaping @Sendable (Int64) -> Void) async throws -> (URL, URLResponse) {
        #if canImport(FoundationNetworking)
        // Corelibs Foundation duplicates downloaded bytes with a per-task delegate.
        return try await URLSession.shared.download(from: url)
        #else
        return try await URLSession.shared.download(from: url, delegate: FileProgress(progress))
        #endif
    }

    func download(progress: @escaping @Sendable (Double) -> Void) async throws {
        let files = FileManager.default
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        if files.fileExists(atPath: marker.path) { try files.removeItem(at: marker) }
        let total = Self.parts.reduce(Int64(0)) { $0 + $1.bytes }
        var done: Int64 = 0
        for part in Self.parts {
            try Task.checkCancellation()
            let dest = directory.appendingPathComponent(part.name)
            // Keep completed files when retrying an interrupted download.
            if try Self.size(dest) != part.bytes || Self.hash(dest) != part.hash {
                let url = URL(string: "https://huggingface.co/\(Self.repo)/resolve/\(Self.revision)/\(part.name)")!
                let (temp, response) = try await Self.fetch(url) { [done] bytes in
                    progress(Double(done + min(bytes, part.bytes)) / Double(total))
                }
                defer { try? files.removeItem(at: temp) }
                guard (response as? HTTPURLResponse)?.statusCode == 200,
                    Self.size(temp) == part.bytes, try Self.hash(temp) == part.hash
                else { throw EngineError.unsupported(UIStrings.text("ui_download_verification_failed") + " \(part.name)") }
                if files.fileExists(atPath: dest.path) { try files.removeItem(at: dest) }
                try files.moveItem(at: temp, to: dest)
            }
            done += part.bytes
            progress(Double(done) / Double(total))
        }
        try Data(Self.revision.utf8).write(to: marker, options: .atomic)
    }
}

private final class FileProgress: NSObject, URLSessionDownloadDelegate {
    let update: @Sendable (Int64) -> Void
    init(_ update: @escaping @Sendable (Int64) -> Void) { self.update = update }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
        didWriteData: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        // Bound main-thread progress updates for the large external weight files.
        if totalBytesWritten / 524_288 != (totalBytesWritten - didWriteData) / 524_288 {
            update(totalBytesWritten)
        }
    }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}
}
