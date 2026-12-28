import UIKit

/// The dictation side of the keyboard. While the app's microphone session runs, it sends
/// commands to the app, watches the app's status, and hands over the text the app writes.
/// Without that session it dictates on its own (`LocalDictation`), and where it cannot, it
/// prompts the user to start a session manually.
@MainActor
final class KeyboardModel {
    weak var controller: KeyboardViewController?
    /// Something the bar shows changed.
    var onChange: (() -> Void)?

    private(set) var phase: SessionPhase = .off
    private(set) var hasFullAccess = false
    private var levels: [CGFloat] = []
    private static let barShape: [CGFloat] = [0.5, 0.8, 1, 0.8, 0.5]
    private var notice: String?
    private var noticeUntil: Date?
    private var partialText = ""
    private var canUndo = false
    /// Set from the app's settings each time the keyboard appears.
    var buttons: [BarPlacement] = []
    /// The saved phrases are in the keys' place.
    var showsPhrases = false
    /// The clipboard holds text, as of the last look. Asking this shows the user no prompt.
    private var canPaste = false
    private var pasteChecked = Date.distantPast

    private let channel = StatusChannel()
    private var timer: Timer?
    private var status = SessionStatus()
    /// The result number when the dictation was stopped: a different one is its result.
    private var awaitingSeq: UInt16?
    private var awaitingSince = Date()
    /// A start was sent and the app has not confirmed it yet.
    private var pendingStart: Date?
    private var recordingSince: Date?
    private var lastInserted: String?

    let local = LocalDictation.shared
    /// Whether the keyboard can dictate on its own, checked each time it appears.
    private var localAvailable = false
    private var localFailed = false
    private var localActive: Bool { local.state != .idle }

    func start() {
        // The keyboard on screen is the one the shared dictation reports to.
        local.onChange = { [weak self] in self?.onChange?() }
        local.onFinished = { [weak self] outcome in self?.localFinished(outcome) }
        localFailed = false
        hasFullAccess = controller?.hasFullAccess ?? false
        if hasFullAccess { KeyboardReport(fullAccess: true, seen: Date()).save() }
        refreshLocal()
        status = channel.read()
        // The keyboard came back while a dictation it started is still being transcribed.
        if status.isAlive(), status.phase == .transcribing {
            awaitingSeq = status.seq
            awaitingSince = Date()
        }
        poll()
        timer?.invalidate()
        let timer = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        pressStarted = false
        cancelArmed = false
        // The microphone must not stay open behind a keyboard that is gone.
        local.cancel()
    }

    private func refreshLocal() {
        guard hasFullAccess else {
            localAvailable = false
            return
        }
        let reason = localFailed ? "failed during this appearance" : local.unavailableReason()
        if (reason == nil) != localAvailable || reason != lastLocalReason {
            KeyboardLog.write(
                "dictating in the keyboard: \(reason ?? "available")"
                    + String(format: " (footprint %.0f MB, available %.0f MB)", Memory.footprintMB(), Memory.availableMB()))
        }
        lastLocalReason = reason
        localAvailable = reason == nil
    }
    private var lastLocalReason: String? = "unknown"

    /// Has the model in memory before the first dictation, if the keyboard will dictate.
    func prepareLocal() {
        refreshLocal()
        if localAvailable, phase == .off { local.preload() }
    }

    func memoryWarning() {
        local.memoryWarning()
    }

    private var isRecording: Bool {
        phase == .recording || pendingStart != nil || local.state == .starting || local.state == .recording
    }

    private func poll() {
        local.tick()
        let current = channel.read()
        let alive = current.isAlive()
        let now = Date()

        if let base = awaitingSeq {
            if current.seq != base {
                awaitingSeq = nil
                deliver()
            } else if !alive {
                awaitingSeq = nil
                show(UIStrings.text("ui_bilingual_stopped"))
            } else if current.phase == .idle, now.timeIntervalSince(awaitingSince) > 3 {
                // The app is idle and has nothing for this dictation.
                awaitingSeq = nil
            }
        }

        if current.partial != status.partial || (current.phase != .recording && !partialText.isEmpty) {
            partialText = current.phase == .recording && alive ? PartialText.load() : ""
        }

        status = current
        let newPhase: SessionPhase = alive ? current.phase : .off
        if newPhase != phase {
            if newPhase == .recording {
                if pendingStart == nil { recordingSince = now }
                notice = nil
            }
            if newPhase == .idle, phase == .off { notice = nil }
            phase = newPhase
        }
        if let sent = pendingStart {
            if phase == .recording {
                pendingStart = nil
            } else if now.timeIntervalSince(sent) > 1.5 {
                pendingStart = nil
                show(UIStrings.text("ui_bilingual_did_not_answer"))
            }
        }
        // Whether there is something to paste: looked at once a second, never read.
        if hasFullAccess, buttons.contains(where: { $0.button == .paste && $0.side != .off }), now.timeIntervalSince(pasteChecked) >= 1 {
            pasteChecked = now
            canPaste = UIPasteboard.general.hasStrings
        }
        if let until = noticeUntil, now > until {
            notice = nil
            noticeUntil = nil
        }

        if isRecording {
            // One value per bar: tallest in the middle, each with a life of its own, as a
            // voice looks. Five copies of one number move as a block and read as flat.
            let level = localActive ? CGFloat(local.level) : CGFloat(current.level) / 255
            levels = Self.barShape.map { min(level * $0 * CGFloat.random(in: 0.55...1.1), 1) }
        } else if !levels.isEmpty {
            levels = []
        }
        onChange?()
    }

    var barContent: BarContent {
        var content = BarContent()
        // Without Full Access there is no clipboard, dictionary or phrases, and no button for them.
        content.left = hasFullAccess ? buttons.on(.left) : []
        content.right = hasFullAccess ? buttons.on(.right) : []
        content.showsPhrases = showsPhrases
        guard hasFullAccess else {
            content.look = .disabled
            content.text = UIStrings.text("ui_turn_on_full_access_to_dictate")
            return content
        }
        if isRecording {
            content.look = .recording
            content.levels = levels
            if localActive {
                // On its own the keyboard dictates for a few seconds at a time.
                content.countdown = local.remainingSeconds
            } else {
                let seconds = Int(Date().timeIntervalSince(recordingSince ?? Date()))
                content.elapsed = String(format: "%d:%02d", seconds / 60, seconds % 60)
            }
            let heard = localActive ? local.partial : partialText
            if cancelArmed {
                content.text = UIStrings.text("ui_release_to_cancel")
            } else if local.state == .starting {
                content.text = UIStrings.text("ui_starting")
            } else if !heard.isEmpty {
                content.text = heard
                content.isTranscript = true
            } else {
                content.text = UIStrings.text("ui_listening_status")
            }
            // While a finger holds the bar, lifting it is how to finish.
            content.showsCancel = !pressStarted
        } else if phase == .transcribing || awaitingSeq != nil || local.state == .transcribing {
            content.look = .transcribing
            content.text = UIStrings.text("ui_transcribing_status")
        } else {
            let needsApp = phase == .off && !localAvailable
            content.look = needsApp ? .off : .ready
            content.text = notice ?? (needsApp ? UIStrings.text("ui_start_a_session_in_bilingual") : UIStrings.text("ui_tap_or_hold_to_dictate"))
            content.showsUndo = canUndo
            content.canPaste = canPaste
            content.isIdle = true
        }
        return content
    }

    func show(_ text: String, seconds: TimeInterval = 4) {
        notice = text
        noticeUntil = Date().addingTimeInterval(seconds)
    }

    // MARK: - The bar

    /// The finger on the bar started this dictation; how long it stays decides tap or hold.
    private var pressStarted = false
    private var pressBegan = Date()
    /// The finger moved off the bar: lifting it there throws the dictation away.
    private var cancelArmed = false

    /// Pressing longer than this is holding to talk; shorter is a tap, which keeps recording.
    /// The same as Android's.
    static let holdThreshold: TimeInterval = 0.35

    func barPressBegan() {
        guard hasFullAccess else { return }
        pressBegan = Date()
        pressStarted = false
        cancelArmed = false
        defer { onChange?() }
        guard !isRecording, !localActive, awaitingSeq == nil else { return }
        // Recording starts with the press, so nothing said while holding is lost.
        pressStarted = startDictation()
    }

    func barPressMoved(inside: Bool) {
        guard pressStarted, cancelArmed == inside else { return }
        cancelArmed = !inside
        onChange?()
    }

    func barPressEnded(inside: Bool) {
        guard hasFullAccess else { return }
        let started = pressStarted
        pressStarted = false
        cancelArmed = false
        defer { onChange?() }
        if started {
            // A dictation that ended by itself meanwhile (its time was up) is left alone.
            if !inside {
                cancel()
            } else if Date().timeIntervalSince(pressBegan) >= Self.holdThreshold {
                if isRecording { finish() }
            }
            // A tap leaves it recording until the next tap.
            return
        }
        if inside { barTapped() }
    }

    /// A tap without a press before it (VoiceOver, say) and the lift of a plain tap: it
    /// starts a dictation, and the next one ends it.
    func barTapped() {
        guard hasFullAccess else { return }
        defer { onChange?() }
        if isRecording {
            finish()
            return
        }
        guard !localActive, awaitingSeq == nil else { return }
        if !startDictation(), phase == .off {
            // The app starts a session when the bar opens it; the line is for when it did not open.
            SharedSettings.sessionRequested = Date()
            controller?.openApp()
            show(UIStrings.text("ui_open_bilingual_and_tap_start_session"))
        }
    }

    /// Starts recording, in the app's session or in the keyboard; false where neither can.
    private func startDictation() -> Bool {
        if phase == .idle {
            pendingStart = Date()
            recordingSince = Date()
            notice = nil
            postDarwin(BridgeName.cmdStart)
            haptic()
            return true
        }
        guard phase == .off else { return false }
        refreshLocal()
        guard localAvailable else { return false }
        // The app is not running: the keyboard records and transcribes itself.
        recordingSince = Date()
        notice = nil
        local.start()
        haptic()
        return true
    }

    private func finish() {
        if localActive {
            local.finish()
            haptic()
            return
        }
        awaitingSeq = status.seq
        awaitingSince = Date()
        pendingStart = nil
        postDarwin(BridgeName.cmdStop)
        haptic()
    }

    func cancel() {
        guard isRecording else { return }
        if localActive {
            local.cancel()
            return
        }
        pendingStart = nil
        postDarwin(BridgeName.cmdCancel)
        onChange?()
    }

    private func deliver() {
        guard let result = DictationResult.load() else { return }
        if let error = result.error {
            show(error)
        } else if result.text.isEmpty {
            show(UIStrings.text("ui_no_speech_heard"))
        } else {
            insert(result.text)
        }
    }

    private func insert(_ text: String) {
        guard let inserted = controller?.insertDictation(text) else { return }
        lastInserted = inserted
        canUndo = true
        notice = nil
    }

    private func localFinished(_ outcome: LocalDictation.Outcome) {
        switch outcome {
        case let .text(text): insert(text)
        case .nothing: show(UIStrings.text("ui_no_speech_heard"))
        case let .failed(message):
            show(message)
            // Until the keyboard is shown again, the app does the dictating.
            localFailed = true
            localAvailable = false
            // If the user goes to the app now, its Start session button shows the way.
            SharedSettings.sessionRequested = Date()
        }
        onChange?()
    }

    /// Takes the last dictation out again.
    func undo() {
        guard let proxy = controller?.textDocumentProxy, let text = lastInserted else { return }
        // Only if the cursor is still right behind it.
        if let before = proxy.documentContextBeforeInput, !before.hasSuffix(String(text.suffix(20))) {
            show(UIStrings.text("ui_the_text_changed_since_the_dictation"))
        } else {
            for _ in 0..<text.count { proxy.deleteBackward() }
        }
        forgetDictation()
        onChange?()
    }

    /// Writes the clipboard's text at the cursor. The clipboard is read here and nowhere else.
    func paste() {
        guard hasFullAccess, let proxy = controller?.textDocumentProxy else { return }
        if let text = UIPasteboard.general.string, !text.isEmpty {
            proxy.insertText(text)
            forgetDictation()
        } else {
            // Nothing there after all, or the user did not allow the paste.
            canPaste = false
        }
        onChange?()
    }

    /// The user typed: the last dictation is no longer what undo would take out.
    func forgetDictation() {
        guard lastInserted != nil else { return }
        lastInserted = nil
        canUndo = false
    }

    private func haptic() {
        controller?.haptic()
    }
}
