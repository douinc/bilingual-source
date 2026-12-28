import CoreML
import Foundation
import UIKit

/// Test hook: `-memprobe cpu,cpu+pool,gpu` measures what a transcription pass costs in
/// memory at its peak, for the keyboard's sake (it may use 177 MB in all). Each variant
/// loads Nano and transcribes growing pieces of a bundled clip, as the live text does.
enum MemProbe {
    static func runIfRequested() async {
        guard let list = UserDefaults.standard.string(forKey: "memprobe") else { return }
        guard let url = BenchClips.url(named: "mix1"), let clip = try? WavFile.read(url) else { return }
        // A long take: the clip three times over.
        let audio = clip + clip + clip
        await MainActor.run { UIApplication.shared.isIdleTimerDisabled = true }
        func print(_ line: String) {
            Swift.print(line)
            fflush(stdout)
        }
        for variant in list.split(separator: ",").map(String.init) {
            let pooled = variant.hasSuffix("+pool")
            let units: MLComputeUnits = variant.hasPrefix("gpu") ? .cpuAndGPU : variant.hasPrefix("all") ? .all : .cpuOnly
            let runner = CohereRunner(model: .transcribe2Nano)
            let before = Memory.footprintMB()
            do {
                let took = try await runner.load(encoder: units, decoder: .cpuOnly)
                print(String(format: "PROBE %@ loaded in %.2fs + %.2fs, footprint %.0f -> %.0f MB", variant, took.load, took.warmUp, before, Memory.footprintMB()))
            } catch {
                print("PROBE \(variant) load failed: \(error.localizedDescription)")
                continue
            }
            let passes = UserDefaults.standard.object(forKey: "memprobePasses") as? Int ?? 24
            for pass in 1...passes {
                let seconds = min(Double(pass), Double(audio.count) / Double(Audio.sampleRate))
                let piece = Array(audio.prefix(Int(seconds * Double(Audio.sampleRate))))
                let base = Memory.footprintMB()
                let sampler = PeakSampler()
                let started = Date()
                let work = { try? await runner.transcribe(piece, language: .mixed, pair: [.korean, .english], clean: true, isLive: true) }
                let text = pooled ? await SpeechExecutor.run(work) : await work()
                let peak = sampler.stop()
                print(String(
                    format: "PROBE %@ pass %2d audio %4.1fs took %.2fs base %3.0f peak %3.0f after %3.0f MB chars %d", variant,
                    pass, seconds, Date().timeIntervalSince(started), base, peak, Memory.footprintMB(), text?.count ?? -1))
            }
            runner.unload()
            try? await Task.sleep(for: .seconds(1))
            print(String(format: "PROBE %@ unloaded, footprint %.0f MB", variant, Memory.footprintMB()))
        }
        print("PROBE finished")
        fflush(stdout)
        exit(0)
    }
}
