import CoreML
import CryptoKit
import Foundation

/// Build the published package offline from the standard Nano download. Never
/// compile in the keyboard process or modify a downloaded model in place.
actor Short10Installer {
    static let shared = Short10Installer()
    private var pending: Task<Void, Never>?

    func prepare(in nano: URL) async {
        if Short10.installed(in: nano) { return }
        if let pending { await pending.value; return }
        let task = Task(priority: .utility) {
            do {
                try await Self.install(in: nano)
            } catch {
                print("Short10 unavailable, keeping the standard Nano encoder: \(error.localizedDescription)")
            }
        }
        pending = task
        await task.value
        pending = nil
    }

    private static func verify(_ url: URL, _ expected: String) throws {
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        var hash = SHA256()
        while let bytes = try input.read(upToCount: 1 << 20), !bytes.isEmpty {
            hash.update(data: bytes)
        }
        guard hash.finalize().map({ String(format: "%02x", $0) }).joined() == expected else {
            throw CocoaError(.fileReadCorruptFile)
        }
    }

    private static func install(in nano: URL) async throws {
        let files = FileManager.default
        guard let graph = Bundle.main.url(forResource: "Short10Graph", withExtension: "bin"),
              let manifest = Bundle.main.url(forResource: "Short10Manifest", withExtension: "json")
        else { throw CocoaError(.fileNoSuchFile) }
        try verify(graph, "d04de82072899f76761b974214983b50eb2cca644a786a0dd798e6bb065f9dfe")
        try verify(manifest, "39d7b825350e6086529cc5aff5b360278262876130399d327bf47947281669bb")
        let source = nano.appendingPathComponent(Short10.encoder).appendingPathComponent("weights/weight.bin")
        let work = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let package = work.appendingPathComponent("Short10.mlpackage")
        let data = package.appendingPathComponent("Data/com.apple.CoreML")
        let copy = data.appendingPathComponent("weights/weight.bin")
        defer { try? files.removeItem(at: work) }
        try files.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try files.copyItem(at: manifest, to: package.appendingPathComponent("Manifest.json"))
        try files.copyItem(at: graph, to: data.appendingPathComponent("model.mlmodel"))
        try files.copyItem(at: source, to: copy)
        try Short10.shortenTables(in: copy)
        try verify(copy, "237a1f5967008b6b29f8851169d4506f41bb24fda2c0315a3992d14c0b3687c4")
        let compiled = try await MLModel.compileModel(at: package)
        defer { try? files.removeItem(at: compiled) }
        // Publish by rename only after the complete bundle is in the shared container.
        let staging = nano.appendingPathComponent(".short-\(UUID().uuidString)")
        try files.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: staging) }
        try files.moveItem(at: compiled, to: staging.appendingPathComponent(Short10.encoder))
        try files.moveItem(at: staging, to: Short10.directory(in: nano))
    }
}
