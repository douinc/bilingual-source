import Foundation
import UIKit

/// Short clips that ship with the app, to check a model on this device.
/// They are synthetic speech, so they show that a model works and how fast, not how
/// accurate it is on a person's voice.
struct BenchClip: Codable, Identifiable {
    var name: String
    var kind: String
    var reference: String
    var id: String { name }
}

enum BenchClips {
    static let all: [BenchClip] = {
        guard let url = Bundle.main.url(forResource: "clips", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let clips = try? JSONDecoder().decode([BenchClip].self, from: data)
        else { return [] }
        return clips
    }()

    static func url(named name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "wav")
    }
}

struct BenchRow: Codable, Identifiable {
    var engine: String
    var clip: String
    var language: String
    var audioSeconds: Double
    var processSeconds: Double
    /// Character error rate against the reference, ignoring case, spaces and punctuation.
    var cer: Double
    var text: String
    var error: String?
    var id: String { "\(engine)-\(clip)-\(language)" }
}

@MainActor
final class BenchRunner: ObservableObject {
    @Published private(set) var rows: [BenchRow] = []
    @Published private(set) var isRunning = false
    @Published private(set) var note = ""

    static var outputURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("bench.json")
    }

    func run(engines: [EngineID], languages: [LanguageMode]) async {
        guard !isRunning else { return }
        isRunning = true
        UIApplication.shared.isIdleTimerDisabled = true
        defer {
            isRunning = false
            UIApplication.shared.isIdleTimerDisabled = false
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-benchRouting") {
            do { try await checkRouting() } catch { log("Routing failed: \(error)") }
            return
        }
        if ProcessInfo.processInfo.arguments.contains("-benchHiKE") {
            do { try await runHiKE() } catch { log("HiKE failed: \(error)") }
            return
        }
        #endif
        rows = []
        let manager = EngineManager.shared

        for id in engines {
            if !manager.state(id).isUsable {
                note = UIStrings.text("ui_downloading") + " \(id.title)"
                log("download \(id.rawValue) start")
                let watcher = Task {
                    var last = -1
                    while !Task.isCancelled {
                        if case .downloading(let fraction) = manager.state(id), Int(fraction * 10) != last {
                            last = Int(fraction * 10)
                            log("download \(id.rawValue) \(Int(fraction * 100))%")
                        }
                        try? await Task.sleep(for: .seconds(1))
                    }
                }
                await manager.download(id)
                watcher.cancel()
            }
            guard manager.state(id).isUsable else {
                log("skip \(id.rawValue): \(manager.state(id))")
                continue
            }
            note = UIStrings.text("ui_loading") + " \(id.title)"
            let loadStart = Date()
            do {
                try await manager.ensureLoaded(id)
            } catch {
                log("load \(id.rawValue) failed: \(error.localizedDescription)")
                continue
            }
            log(String(format: "load %@ %.2fs footprint %.0f MB", id.rawValue, Date().timeIntervalSince(loadStart), Memory.footprintMB()))

            for clip in BenchClips.all {
                guard let url = BenchClips.url(named: clip.name), let samples = try? WavFile.read(url) else { continue }
                for language in languages {
                    note = "\(id.title): \(clip.name) (\(language.rawValue))"
                    var row = BenchRow(
                        engine: id.rawValue, clip: clip.name, language: language.rawValue,
                        audioSeconds: Double(samples.count) / Double(Audio.sampleRate),
                        processSeconds: 0, cer: 1, text: "", error: nil)
                    do {
                        let transcript = try await manager.transcribe(samples, engine: id, language: language)
                        row.text = transcript.text
                        row.processSeconds = transcript.processSeconds
                        row.cer = ErrorRate.cer(reference: clip.reference, hypothesis: transcript.text)
                    } catch {
                        row.error = error.localizedDescription
                    }
                    rows.append(row)
                    log(String(
                        format: "row %@ %@ %@ audio=%.1fs took=%.2fs cer=%.3f | %@", row.engine, row.clip,
                        row.language, row.audioSeconds, row.processSeconds, row.cer, row.error ?? row.text))
                }
            }
            log(String(format: "done %@ footprint %.0f MB", id.rawValue, Memory.footprintMB()))
        }
        if let data = try? JSONEncoder().encode(rows) {
            try? data.write(to: Self.outputURL, options: .atomic)
        }
        note = UIStrings.text("ui_finished")
        log("finished")
    }

    static var logURL: URL { outputURL.deletingPathExtension().appendingPathExtension("log") }

    /// To the console, and to a file that can be copied off the device afterwards.
    private func log(_ message: String) {
        print("BENCH \(message)")
        fflush(stdout)
        let line = Data("\(Date().formatted(date: .omitted, time: .standard)) \(message)\n".utf8)
        if let handle = try? FileHandle(forWritingTo: Self.logURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        } else {
            try? line.write(to: Self.logURL)
        }
    }
}

enum ErrorRate {
    static func normalize(_ text: String) -> [Character] {
        Array(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    /// Edit distance between the two texts' letters and digits, over the reference's length.
    static func cer(reference: String, hypothesis: String) -> Double {
        let ref = normalize(reference)
        let hyp = normalize(hypothesis)
        guard !ref.isEmpty else { return hyp.isEmpty ? 0 : 1 }
        var previous = Array(0...hyp.count)
        for i in 1...ref.count {
            var current = [i] + [Int](repeating: 0, count: hyp.count)
            for j in 0..<hyp.count {
                let substitution = previous[j] + (ref[i - 1] == hyp[j] ? 0 : 1)
                current[j + 1] = min(substitution, previous[j + 1] + 1, current[j] + 1)
            }
            previous = current
        }
        return Double(previous[hyp.count]) / Double(ref.count)
    }
}

#if DEBUG
// Only PCM and opaque row numbers go to the phone. Scoring stays on the host.
extension BenchRunner {
    private func checkRouting() async throws {
        let runner = CohereRunner(model: .transcribe2Nano)
        guard runner.isDownloaded, let url = BenchClips.url(named: "mix1") else {
            throw CocoaError(.fileNoSuchFile)
        }
        await Short10Installer.shared.prepare(in: runner.directory)
        let clip = try WavFile.read(url)
        let audio = clip + clip
        try await runner.load()
        for count in [clip.count, 159999, 160000, audio.count, clip.count] {
            let text = try await runner.transcribe(Array(audio.prefix(count)), language: .mixed,
                                                   pair: [.korean, .english], clean: true, isLive: false)
            let short = await runner.usingShort10
            log("Routing frames=\(count) short=\(short) characters=\(text.count)")
            guard short == (count < 160000), !text.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        }
        log("Routing finished")
    }

    private struct HiKEClip: Decodable {
        let index: Int
        let frames: Int
    }

    private struct HiKEOutput: Encodable {
        let index: Int
        let frames: Int
        let variant: String
        let text: String
        let seconds: Double
        let thermal: Int
    }

    private func runHiKE() async throws {
        let root = URL.documentsDirectory
        let manifest = try Data(contentsOf: root.appendingPathComponent("hike.json"))
        let clips = try JSONDecoder().decode([HiKEClip].self, from: manifest)
        let input = try FileHandle(forReadingFrom: root.appendingPathComponent("hike.pcm"))
        defer { try? input.close() }
        let result = root.appendingPathComponent("hike-results.jsonl")
        try Data().write(to: result, options: .atomic)
        let file = try FileHandle(forWritingTo: result)
        defer { try? file.close() }
        let full = CohereRunner(model: .transcribe2Nano)
        let short = CohereRunner(model: .transcribe2Nano)
        short.hikeShortEncoder = true
        _ = try await full.load()
        _ = try await short.load()
        let encoder = JSONEncoder()
        for (ordinal, clip) in clips.enumerated() {
            guard (1...560000).contains(clip.frames),
                let data = try input.read(upToCount: clip.frames * 2), data.count == clip.frames * 2
            else { throw CocoaError(.fileReadCorruptFile) }
            let audio = data.withUnsafeBytes { buffer in
                buffer.bindMemory(to: Int16.self).map { Float(Int16(littleEndian: $0)) / 32768 }
            }
            var runners = [("full", full)]
            if audio.count < 10 * Audio.sampleRate {
                runners.append(("short", short))
                if ordinal % 2 == 1 { runners.reverse() }
            }
            for (variant, runner) in runners {
                let started = ProcessInfo.processInfo.systemUptime
                let raw = try await runner.transcribe(audio, language: .mixed, pair: [.korean, .english],
                                                      clean: true, isLive: false)
                let text = TextCleanup.tidy(raw)
                let row = HiKEOutput(index: clip.index, frames: clip.frames, variant: variant, text: text,
                    seconds: ProcessInfo.processInfo.systemUptime - started,
                    thermal: ProcessInfo.processInfo.thermalState.rawValue)
                var line = try encoder.encode(row)
                line.append(10)
                try file.write(contentsOf: line)
            }
            if (ordinal + 1) % 25 == 0 {
                log("HiKE processed \(ordinal + 1)/\(clips.count)")
            }
        }
        try file.synchronize()
        log("HiKE finished \(clips.count)")
    }
}
#endif
