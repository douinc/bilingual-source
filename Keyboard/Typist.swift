import UIKit

/// Turns keys into edits of the text field: Hangul composition, shift, automatic capitals,
/// the double-space full stop, and the cursor moves of the space-bar trackpad.
@MainActor
final class Typist {
    weak var controller: UIInputViewController?

    private(set) var language: Language
    /// The two languages the language key switches between.
    var languages: [Language] = Language.preferredPair()
    var autoCapitalize = true
    var periodShortcut = true
    private(set) var page = KeyPage.letters
    private(set) var shift = ShiftState.off

    private var composer = HangulComposer()
    /// When this keyboard last changed the text itself. The host reports each change back a
    /// moment later, and those reports must not be taken for the user moving the cursor.
    private var lastOwnEdit: TimeInterval = 0
    private var recheck: DispatchWorkItem?
    private var lastShiftTap: TimeInterval?
    private var lastKeystroke: TimeInterval = 0
    private var lastSpace: TimeInterval?
    private var cursor: TrackpadCursor?
    /// The step a move up or down took past the end of the text the field had shown, to see
    /// what lies beyond: 1, -1, or 0 with none out.
    private var rowNudge = 0
    /// How many such steps in a row, since the user last moved.
    private var rowNudges = 0
    /// The finger lifted while that step was out.
    private var trackpadOver = false
    private var edgeRefresh: DispatchWorkItem?

    private static let echoWindow: TimeInterval = 0.4

    init(language: Language) {
        self.language = language
    }

    /// Off while the keyboard is coming up: see `KeyboardViewController.fieldReady`.
    var canReadField = true
    /// While a word is corrected in the keyboard's bar, the keys write there.
    private(set) var draft: DraftProxy?
    private var proxy: UITextDocumentProxy? { draft ?? (canReadField ? controller?.textDocumentProxy : nil) }

    func setDraft(_ new: DraftProxy?) {
        stopTrackpad()
        composer.reset()
        draft = new
        page = .letters
        shift = .off
        lastSpace = nil
        updateAutoShift()
    }

    /// Writes a text as it is, in the field.
    func insertPlain(_ text: String) {
        stopTrackpad()
        composer.reset()
        insert(text)
        updateAutoShift()
    }

    /// Writes `text` where the misheard word stands, if it still does.
    func replace(_ correction: Correction, with text: String) {
        guard let proxy else { return }
        composer.reset()
        if correction.isSelection {
            guard proxy.selectedText == correction.original else { return }
        } else {
            guard proxy.documentContextBeforeInput?.hasSuffix(correction.original) == true else { return }
            for _ in 0..<correction.original.count { proxy.deleteBackward() }
        }
        insert(correction.lead + text + correction.tail)
        updateAutoShift()
    }
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func setLanguage(_ new: Language) {
        guard new != language else { return }
        composer.reset()
        language = new
        page = .letters
        shift = .off
        updateAutoShift()
    }

    // MARK: - Keys

    func handle(_ action: KeyAction) {
        stopTrackpad()
        switch action {
        case let .character(text): type(text)
        case .space: typeSpace()
        case .enter:
            composer.reset()
            insert("\n")
            updateAutoShift()
        case .delete: delete()
        case .shift: tapShift()
        case let .page(new): page = new
        case .language: setLanguage(languages.first { $0 != language } ?? language)
        case .globe: controller?.advanceToNextInputMode()
        }
        if action != .shift { lastKeystroke = now }
        if action != .space { lastSpace = nil }
    }

    private func type(_ text: String) {
        if language == .korean, page == .letters, let jamo = text.first, text.count == 1, HangulComposer.isJamo(jamo) {
            verifyComposition()
            let before = composer.composing
            let step = composer.input(jamo)
            if step.committed == before {
                // The open syllable stays as it is; only the new one is added.
                insert(step.composing)
            } else {
                if !before.isEmpty { proxy?.deleteBackward() }
                insert(step.committed + step.composing)
            }
            if shift == .once { shift = .off }
            return
        }
        composer.reset()
        insert(text)
        if shift == .once { shift = .off }
        // An apostrophe is part of a word: back to the letters, as on Apple's keyboard.
        if text == "'", page != .letters { page = .letters }
        updateAutoShift()
    }

    private func typeSpace() {
        composer.reset()
        let before = proxy?.documentContextBeforeInput ?? ""
        // Two spaces after a word make a full stop.
        if periodShortcut, let last = lastSpace, now - last < 0.7, before.hasSuffix(" "), !before.hasSuffix("  "),
            let previous = before.dropLast().last, previous.isLetter || previous.isNumber
        {
            proxy?.deleteBackward()
            insert(language.usesHan ? "。" : ". ")
            lastSpace = nil
        } else {
            insert(" ")
            lastSpace = now
        }
        if page != .letters { page = .letters }
        updateAutoShift()
    }

    private func delete() {
        verifyComposition()
        if let step = composer.backspace() {
            proxy?.deleteBackward()
            if !step.composing.isEmpty { insert(step.composing) }
            lastOwnEdit = now
        } else {
            proxy?.deleteBackward()
            lastOwnEdit = now
        }
        updateAutoShift()
    }

    /// Deletes back to the start of the word, for a delete key held long.
    func deleteWord() {
        stopTrackpad()
        composer.reset()
        guard let proxy else { return }
        let before = Array(proxy.documentContextBeforeInput ?? "")
        var count = 0
        var index = before.count
        while index > 0, before[index - 1].isWhitespace { index -= 1; count += 1 }
        while index > 0, !before[index - 1].isWhitespace { index -= 1; count += 1 }
        for _ in 0..<max(min(count, 40), 1) { proxy.deleteBackward() }
        lastOwnEdit = now
        updateAutoShift()
    }

    private func tapShift() {
        let time = now
        guard language.hasCase, page == .letters else {
            shift = shift == .off ? .once : .off
            return
        }
        if shift == .locked {
            shift = .off
            lastShiftTap = nil
            return
        }
        // A second tap soon after the first, with no key in between, locks capitals.
        if let previous = lastShiftTap, time - previous < 0.4, lastKeystroke < previous {
            shift = .locked
            lastShiftTap = nil
            return
        }
        shift = shift == .off ? .once : .off
        lastShiftTap = time
    }

    private func insert(_ text: String) {
        guard !text.isEmpty else { return }
        proxy?.insertText(text)
        lastOwnEdit = now
    }

    // MARK: - Dictation

    /// Inserts dictated text and returns what went in, with the space it may have needed.
    func insertDictation(_ text: String) -> String? {
        guard let proxy else { return nil }
        stopTrackpad()
        composer.reset()
        var out = text
        // Dictated text continues what is there: separate it from the word before.
        // Not behind "(" and not before "!" or ")", which the dictionary writes.
        if let last = proxy.documentContextBeforeInput?.last, !Lexicon.joinsToNext(last),
            let first = out.first, !Lexicon.joinsToPrevious(first),
            !(languages.contains(where: \.usesHan) && last.isCJK && first.isCJK)
        {
            out = " " + out
        }
        insert(out)
        updateAutoShift()
        return out
    }

    // MARK: - Following the field

    /// The host reported a change of text or cursor.
    func contextChanged() {
        // The report is about the field, not the draft.
        guard draft == nil else { return }
        updateAutoShift()
        guard composer.isComposing else { return }
        let age = now - lastOwnEdit
        guard age < Self.echoWindow else {
            verifyComposition()
            return
        }
        // Probably the echo of this keyboard's own edit, and the text it shows may be a step
        // behind. Look again once things have settled.
        recheck?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.verifyComposition() }
        recheck = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (Self.echoWindow - age) + 0.05, execute: work)
    }

    /// Lets go of the open syllable when the cursor is no longer right behind it: the user
    /// tapped elsewhere, or the app cleared its field after sending.
    private func verifyComposition() {
        guard composer.isComposing, now - lastOwnEdit >= Self.echoWindow else { return }
        let before = proxy?.documentContextBeforeInput ?? ""
        if !before.hasSuffix(composer.composing) { composer.reset() }
    }

    /// Whether the next letter starts with a capital, from the field's setting and the text
    /// before the cursor. Returns whether shift changed.
    @discardableResult
    func updateAutoShift() -> Bool {
        let old = shift
        guard language.hasCase, page == .letters, shift != .locked else {
            if language == .korean, page == .letters, shift == .locked { shift = .off }
            return shift != old
        }
        // Without automatic capitals only the user's own shift counts.
        guard autoCapitalize else { return false }
        let context = proxy?.documentContextBeforeInput
        let capital: Bool
        switch proxy?.autocapitalizationType ?? .sentences {
        case .none: capital = false
        case .allCharacters: capital = true
        case .words: capital = context?.last.map { $0.isWhitespace } ?? true
        default:
            if let context, let last = context.last, !last.isNewline {
                let end = context.trimmingCharacters(in: .whitespaces).last
                capital = end == nil || (last.isWhitespace && ".!?\n".contains(end!))
            } else {
                capital = true
            }
        }
        shift = capital ? .once : .off
        return shift != old
    }

    // MARK: - Trackpad

    func beginTrackpad() {
        stopTrackpad()
        composer.reset()
        snapshotCursor()
    }

    private func snapshotCursor() {
        cursor = TrackpadCursor(
            before: proxy?.documentContextBeforeInput ?? "", after: proxy?.documentContextAfterInput ?? "",
            rowUnits: TrackpadCursor.rowUnits(forWidth: controller?.view.bounds.width ?? 390),
            column: cursor?.column)
    }

    /// Moves the cursor by characters and by rows; right and down are positive.
    func moveCursor(_ steps: Int, rows: Int = 0) {
        guard cursor != nil, !trackpadOver else { return }
        var offset = 0
        var nudge = 0
        if steps != 0 {
            offset = cursor!.move(steps)
            // A move sideways gives up the rows still to go.
            rowNudge = 0
            // The end of the text this keyboard was shown; the field may hold more.
            if offset == 0 { nudge = steps.signum() }
        }
        if rows != 0 {
            if rowNudge != 0 {
                // Waiting to see what the step past the end found: these go on from there.
                cursor!.addRows(rows)
            } else {
                let moved = cursor!.moveRows(rows)
                offset += moved.offset
                // Rows still to go: one step further, to be shown the next line.
                rowNudge = moved.left.signum()
                rowNudges = 0
                if moved.offset != 0 || rowNudge != 0 { nudge = rowNudge }
            }
        }
        guard offset != 0 || nudge != 0 else { return }
        adjust(offset, then: nudge)
        if cursor!.isAtEdge { refreshCursorSoon() }
    }

    /// The step past the end goes on its own: a field may not make a move at all that would
    /// end outside its text.
    private func adjust(_ offset: Int, then nudge: Int) {
        guard let proxy else { return }
        if offset != 0 { proxy.adjustTextPosition(byCharacterOffset: offset) }
        if nudge != 0 { proxy.adjustTextPosition(byCharacterOffset: nudge) }
        if offset != 0 || nudge != 0 { lastOwnEdit = now }
    }

    private func refreshCursorSoon() {
        edgeRefresh?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refreshCursor() }
        edgeRefresh = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: work)
    }

    /// At the end of the text it was shown, the keyboard looks again: with the cursor there,
    /// the field shows what lies beyond.
    private func refreshCursor() {
        edgeRefresh = nil
        let direction = rowNudge
        rowNudge = 0
        rowNudges += 1
        guard direction != 0, rowNudges <= 12, cursor != nil,
            cursor!.stepped(
                direction, before: proxy?.documentContextBeforeInput ?? "",
                after: proxy?.documentContextAfterInput ?? "")
        else {
            // No rows to go, or no text to go to.
            snapshotCursor()
            if trackpadOver { stopTrackpad() }
            return
        }
        let moved = cursor!.finishRows()
        rowNudge = moved.left.signum()
        adjust(moved.offset, then: rowNudge)
        if rowNudge != 0 {
            refreshCursorSoon()
        } else if trackpadOver {
            stopTrackpad()
        }
    }

    func endTrackpad() {
        // With a step past the end still out, the cursor gets to its row first.
        if rowNudge != 0 { trackpadOver = true } else { stopTrackpad() }
        updateAutoShift()
    }

    private func stopTrackpad() {
        edgeRefresh?.cancel()
        edgeRefresh = nil
        cursor = nil
        rowNudge = 0
        trackpadOver = false
    }
}
