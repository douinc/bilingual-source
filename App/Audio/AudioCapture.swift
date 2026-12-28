import AVFoundation
import Accelerate

/// Keeps the microphone open for a dictation session and hands out 16 kHz mono samples.
///
/// The engine runs for the whole session, also between dictations: iOS lets an app keep
/// recording in the background but not start recording from there, and the keyboard asks
/// for a dictation while another app is in front.
final class AudioCapture {
    static let sampleRate = Audio.sampleRate
    /// Audio kept from before `begin()`, so the first syllable is not cut off.
    private static let preRollSamples = sampleRate * 3 / 10

    private let engine = AVAudioEngine()
    private var converter: AVAudioConverter?
    private let target = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: Double(sampleRate), channels: 1, interleaved: false)!

    private let lock = NSLock()
    private var samples: [Float] = []
    private var preRoll: [Float] = []
    private var capturing = false
    private var meter = LevelMeter()

    var isRunning: Bool { engine.isRunning }

    /// Smoothed input level, 0...1.
    var level: Float {
        lock.lock()
        defer { lock.unlock() }
        return meter.level
    }

    func start() throws {
        guard !engine.isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord, mode: .default,
            options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        // iOS mutes all haptics and key clicks while an app records, unless told otherwise:
        // the keyboard would go dead for as long as the session runs.
        try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
        try session.setActive(true)

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw CaptureError.noInput
        }
        converter = AVAudioConverter(from: format, to: target)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            self?.process(buffer)
        }
        engine.prepare()
        try engine.start()
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        lock.lock()
        capturing = false
        samples.removeAll()
        preRoll.removeAll()
        meter.reset()
        lock.unlock()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Starts keeping audio, beginning with the pre-roll.
    func begin() {
        lock.lock()
        samples = preRoll
        capturing = true
        lock.unlock()
    }

    /// Stops keeping audio and returns what was recorded.
    func end() -> [Float] {
        lock.lock()
        defer { lock.unlock() }
        capturing = false
        let out = samples
        samples = []
        return out
    }

    /// The end of what was recorded so far, without stopping.
    func snapshot(lastSeconds: Int) -> [Float] {
        lock.lock()
        defer { lock.unlock() }
        return Array(samples.suffix(lastSeconds * Self.sampleRate))
    }

    var recordedSeconds: Double {
        lock.lock()
        defer { lock.unlock() }
        return Double(samples.count) / Double(Self.sampleRate)
    }

    private func process(_ buffer: AVAudioPCMBuffer) {
        guard let converter else { return }
        let ratio = target.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }

        var consumed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, out.frameLength > 0, let channel = out.floatChannelData?[0] else { return }

        let count = Int(out.frameLength)
        var rms: Float = 0
        vDSP_rmsqv(channel, 1, &rms, vDSP_Length(count))

        let chunk = UnsafeBufferPointer(start: channel, count: count)
        lock.lock()
        meter.add(rms: rms, seconds: Double(count) / Double(Audio.sampleRate))
        if capturing {
            samples.append(contentsOf: chunk)
        } else {
            preRoll.append(contentsOf: chunk)
            if preRoll.count > Self.preRollSamples {
                preRoll.removeFirst(preRoll.count - Self.preRollSamples)
            }
        }
        lock.unlock()
    }

    enum CaptureError: LocalizedError {
        case noInput

        var errorDescription: String? {
            switch self {
            case .noInput: return UIStrings.text("ui_no_microphone_input_is_available")
            }
        }
    }
}
