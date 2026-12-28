import Foundation

/// Derived from douinc/cohere-transcribe-2.0-nano-coreml-short10.
/// The keyboard extension only reads a completed installation from the App Group.
enum Short10 {
    static let revision = "7522da3b1b2cffd8f562d03fe7502674e90267e7"
    static let encoder = "cohere_encoder.mlmodelc"

    static func directory(in nano: URL) -> URL {
        nano.appendingPathComponent("Short10-\(revision)", isDirectory: true)
    }

    static func installed(in nano: URL) -> Bool {
        FileManager.default.fileExists(atPath: directory(in: nano).appendingPathComponent(encoder).path)
    }

    // The public Core ML interface still accepts 35 seconds, but Short10 reads
    // only its first 1,000 mel frames. Reserve the boundary frame for the full model.
    static func accepts(_ frames: Int) -> Bool { (1..<160_000).contains(frames) }

    /// Prefix lengths in bytes for the six position tables of the pinned q8 blob.
    /// Only a private copy is patched. The installer verifies the entire result.
    static func shortenTables(in copy: URL) throws {
        let file = try FileHandle(forUpdating: copy)
        defer { try? file.close() }
        let edits: [(UInt64, UInt64)] = [
            (3912, 1000), (11016, 500), (83144, 250), (3300680, 250),
            (10414280, 12000), (10456392, 12000),
        ]
        for (offset, size) in edits {
            try file.seek(toOffset: offset)
            var value = size.littleEndian
            try withUnsafeBytes(of: &value) { try file.write(contentsOf: Data($0)) }
        }
    }
}
