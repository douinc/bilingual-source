import Foundation
import notify

/// Cross-process signalling between the keyboard and the app, over Darwin notifications.
///
/// A keyboard extension cannot use the microphone, so the app records and transcribes while
/// the keyboard only sends commands and reads the app's status. The status is the 64-bit
/// state attached to one notification name: reading it is a cheap system call, so the
/// keyboard polls it while it is on screen.
enum BridgeName {
    static let status = "so.dou.bilingual.status"
    static let cmdStart = "so.dou.bilingual.cmd.start"
    static let cmdStop = "so.dou.bilingual.cmd.stop"
    static let cmdCancel = "so.dou.bilingual.cmd.cancel"
    static let cmdEnd = "so.dou.bilingual.cmd.end"
    /// The keyboard added a line to the dictionary.
    static let lexicon = "so.dou.bilingual.lexicon"
}

enum SessionPhase: UInt8 {
    /// No microphone session: the keyboard can still try local dictation.
    case off = 0
    /// Microphone session running, nothing being recorded.
    case idle = 1
    case recording = 2
    case transcribing = 3
}

struct SessionStatus: Equatable {
    var phase: SessionPhase = .off
    /// Input level, 0...255.
    var level: UInt8 = 0
    /// Number of the last finished dictation; it changes when a new result is ready.
    var seq: UInt16 = 0
    /// Changes each time the text of the running dictation was written anew.
    var partial: UInt8 = 0
    /// Unix time of the app's last update, in seconds, lowest 24 bits.
    var heartbeat: UInt32 = 0

    private static let heartbeatMask: UInt32 = 0xFF_FFFF

    init() {}

    init(packed: UInt64) {
        phase = SessionPhase(rawValue: UInt8(packed >> 56 & 0xFF)) ?? .off
        level = UInt8(packed >> 48 & 0xFF)
        seq = UInt16(packed >> 32 & 0xFFFF)
        partial = UInt8(packed >> 24 & 0xFF)
        heartbeat = UInt32(packed & UInt64(Self.heartbeatMask))
    }

    var packed: UInt64 {
        UInt64(phase.rawValue) << 56 | UInt64(level) << 48 | UInt64(seq) << 32 | UInt64(partial) << 24
            | UInt64(heartbeat & Self.heartbeatMask)
    }

    static func heartbeat(at date: Date = Date()) -> UInt32 {
        UInt32(truncatingIfNeeded: Int64(date.timeIntervalSince1970)) & heartbeatMask
    }

    /// The app updates the heartbeat several times a second while its session runs. A stale
    /// one means the app was suspended or ended, whatever phase it last wrote.
    func isAlive(now: Date = Date()) -> Bool {
        guard phase != .off else { return false }
        let age = (Self.heartbeat(at: now) &- heartbeat) & Self.heartbeatMask
        // A heartbeat a moment in the future (age just below the wrap) is also fresh.
        return age <= 3 || age >= Self.heartbeatMask - 1
    }
}

final class StatusChannel {
    private var token: Int32 = NOTIFY_TOKEN_INVALID

    init() {
        notify_register_check(BridgeName.status, &token)
    }

    deinit {
        if token != NOTIFY_TOKEN_INVALID { notify_cancel(token) }
    }

    func publish(_ status: SessionStatus, post: Bool) {
        notify_set_state(token, status.packed)
        if post { notify_post(BridgeName.status) }
    }

    func read() -> SessionStatus {
        var value: UInt64 = 0
        notify_get_state(token, &value)
        return SessionStatus(packed: value)
    }
}

/// Calls `handler` on the main queue each time `name` is posted, until released.
final class DarwinObserver {
    private var token: Int32 = NOTIFY_TOKEN_INVALID

    init(_ name: String, handler: @escaping () -> Void) {
        notify_register_dispatch(name, &token, DispatchQueue.main) { _ in handler() }
    }

    deinit {
        if token != NOTIFY_TOKEN_INVALID { notify_cancel(token) }
    }
}

extension Notification.Name {
    /// In the app: the keyboard added a line to the dictionary.
    static let lexiconChanged = Notification.Name("lexiconChanged")
}

func postDarwin(_ name: String) {
    notify_post(name)
}
