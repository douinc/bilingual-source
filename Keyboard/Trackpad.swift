import CoreGraphics
import Foundation

// The space bar's gesture follows OpenWhispr's TrackpadModel.swift (MIT, © 2026 Gizmo Labs
// Inc., see THIRD_PARTY_NOTICES.md): the thresholds and the idea of working on a copy of
// the text come from there.

/// What a touch on the space bar turned out to mean.
enum TrackpadOutput: Equatable {
    case none
    /// A tap: type a space.
    case typeSpace
    /// The hold completed: the keyboard is a trackpad now.
    case began
    /// Move the cursor by this many characters, right being positive, and this many rows,
    /// down being positive.
    case move(Int, rows: Int)
    /// The finger lifted in trackpad mode.
    case ended
}

/// A tap on the space bar types a space; pressing and holding turns the keyboard into a
/// trackpad. A finger held still sends no events, so the caller also runs a timer for
/// `holdThreshold` and calls `holdTimerFired`.
struct TrackpadGesture {
    static let holdThreshold: TimeInterval = 0.35
    /// A finger that travels further than this before the hold completes is not holding.
    static let slop: CGFloat = 10
    static let pointsPerStep: CGFloat = 9
    /// About the height of a line of text, so the cursor keeps pace with the finger.
    static let pointsPerRow: CGFloat = 22
    /// A thumb sweeping one way drifts the other: travel along an axis counts only when it
    /// is more than this share of the travel along the other.
    static let axisShare: CGFloat = 0.5
    /// Faster drags carry the cursor up to three times as far.
    static let slowSpeed: CGFloat = 250
    static let fastSpeed: CGFloat = 1250
    static let maxAcceleration: CGFloat = 3

    private enum State {
        case idle
        case pending(start: CGPoint, time: TimeInterval)
        case moving
        case tracking(last: CGPoint, time: TimeInterval)
    }

    private var state = State.idle
    private var remainder: CGFloat = 0
    private var rowRemainder: CGFloat = 0

    var isTracking: Bool {
        if case .tracking = state { return true }
        return false
    }

    mutating func began(at point: CGPoint, time: TimeInterval) {
        state = .pending(start: point, time: time)
        remainder = 0
        rowRemainder = 0
    }

    mutating func moved(to point: CGPoint, time: TimeInterval) -> TrackpadOutput {
        switch state {
        case .idle, .moving:
            return .none
        case let .pending(start, _):
            if hypot(point.x - start.x, point.y - start.y) > Self.slop { state = .moving }
            return .none
        case let .tracking(last, lastTime):
            state = .tracking(last: point, time: time)
            let dx = point.x - last.x
            let dy = point.y - last.y
            if abs(dx) > abs(dy) * Self.axisShare {
                let elapsed = CGFloat(time - lastTime)
                let speed = elapsed > 0 ? abs(dx) / elapsed : 0
                let share = min(max((speed - Self.slowSpeed) / (Self.fastSpeed - Self.slowSpeed), 0), 1)
                remainder += dx * (1 + (Self.maxAcceleration - 1) * share) / Self.pointsPerStep
            }
            // Rows are not sped up: a row is a long way already.
            if abs(dy) > abs(dx) * Self.axisShare { rowRemainder += dy / Self.pointsPerRow }
            let steps = Int(remainder)
            remainder -= CGFloat(steps)
            let rows = Int(rowRemainder)
            rowRemainder -= CGFloat(rows)
            return steps == 0 && rows == 0 ? .none : .move(steps, rows: rows)
        }
    }

    mutating func holdTimerFired(time: TimeInterval) -> TrackpadOutput {
        guard case let .pending(start, _) = state else { return .none }
        // The drag is measured from here, so the wobble during the hold moves nothing.
        state = .tracking(last: start, time: time)
        return .began
    }

    mutating func ended() -> TrackpadOutput {
        defer { state = .idle }
        switch state {
        case .idle: return .none
        // A press that did not become the trackpad is a space, however far the thumb slid.
        case .pending, .moving: return .typeSpace
        case .tracking: return .ended
        }
    }

    mutating func cancelled() -> TrackpadOutput {
        defer { state = .idle }
        return isTracking ? .ended : .none
    }
}

/// The text around the cursor during a trackpad drag. The host's view of the text lags
/// while the cursor moves, so the drag works on this copy.
///
/// A keyboard can only move the cursor along the text, by a count of characters: iOS does
/// not tell it where the field's lines break, and has no way to move up or down. So the rows
/// here are a guess: the text is wrapped at spaces into rows of `rowUnits`, and a move up or
/// down becomes the count of characters to the same place in another row. Across a line
/// break the user typed, in lines short enough not to wrap, the guess is exact.
///
/// A field shows a keyboard little of its text: after the cursor only up to the line break,
/// before it a line or two. A move up or down that runs out of text stops at that end and
/// stays `unfinished`; the caller steps the cursor one character further, reports what the
/// field shows there with `stepped`, and `finishRows` goes on from where the move started.
struct TrackpadCursor {
    private var characters: [Character]
    private var index: Int
    private let rowUnits: Int
    /// How far along its row a run of moves up and down keeps the cursor, in units. A move
    /// sideways forgets it.
    private(set) var column: Int?
    /// Where a move that ran out of text started, the column it had, and its rows.
    private var unfinished: (from: Int, column: Int?, rows: Int)?

    init(before: String, after: String, rowUnits: Int = 40, column: Int? = nil) {
        characters = Array(before) + Array(after)
        index = before.count
        self.rowUnits = max(rowUnits, 4)
        self.column = column
    }

    var isAtEdge: Bool { index == 0 || index == characters.count }

    /// How many units fit in a row of a field as wide as the keyboard, at the size most
    /// fields set their text in.
    static func rowUnits(forWidth width: CGFloat) -> Int {
        max(Int((width - 40) / 8.5), 10)
    }

    /// Moves by whole characters and returns the offset in UTF-16 units, which is what a
    /// host counts in `adjustTextPosition(byCharacterOffset:)`.
    mutating func move(_ steps: Int) -> Int {
        column = nil
        unfinished = nil
        let old = index
        index = min(max(index + steps, 0), characters.count)
        return offset(from: old)
    }

    /// Moves up or down by rows, down being positive. Returns the offset as `move` does, and
    /// the rows there was no text for: the cursor is then at that end of the text.
    mutating func moveRows(_ rows: Int) -> (offset: Int, left: Int) {
        let old = index
        let kept = column
        let left = go(rows, from: old)
        unfinished = left == 0 ? nil : (old, kept, rows)
        return (offset(from: old), left)
    }

    /// More rows for the unfinished move.
    mutating func addRows(_ rows: Int) {
        unfinished?.rows += rows
    }

    /// The cursor took one step past the end of the text, and the field shows this around it
    /// now. Adds what that tells about the text. False when it tells nothing: the cursor did
    /// not move, this being the end of the field's text, or the field shows something else.
    mutating func stepped(_ direction: Int, before: String, after: String) -> Bool {
        let before = Array(before)
        let after = Array(after)
        if direction < 0 {
            guard index == 0, !before.isEmpty else { return false }
            // With nothing after the cursor, the step went back over a line break.
            let crossed = after.first.map { $0.isNewline ? "\n" : $0 } ?? "\n"
            if !crossed.isNewline {
                let rest = after.dropFirst()
                guard rest.starts(with: characters) || characters.starts(with: rest) else { return false }
            }
            characters = before + [crossed] + characters
            index = before.count
            unfinished?.from += before.count + 1
        } else {
            guard index == characters.count, let crossed = before.last else { return false }
            func sameEnd(_ a: [Character], _ b: [Character]) -> Bool {
                a.reversed().starts(with: b.reversed()) || b.reversed().starts(with: a.reversed())
            }
            // The same text before the cursor as there was, and none after: it did not move.
            if after.isEmpty, sameEnd(before, characters) { return false }
            guard sameEnd(Array(before.dropLast()), characters) else { return false }
            characters += [crossed] + after
            index = characters.count - after.count
        }
        return true
    }

    /// Goes on with the unfinished move, now that more of the text is known.
    mutating func finishRows() -> (offset: Int, left: Int) {
        guard let move = unfinished else { return (0, 0) }
        let old = index
        column = move.column
        let left = go(move.rows, from: move.from)
        if left == 0 { unfinished = nil }
        return (offset(from: old), left)
    }

    /// Puts the cursor this many rows from `start`, in the column kept, or at the end of the
    /// text when it has fewer rows. Returns the rows it did not have.
    private mutating func go(_ rows: Int, from start: Int) -> Int {
        let rowStarts = self.rowStarts
        let row = (rowStarts.lastIndex { $0 <= start }) ?? 0
        let goal = column ?? units(rowStarts[row]..<start)
        column = goal
        let wanted = row + rows
        let target = min(max(wanted, 0), rowStarts.count - 1)
        if wanted < target {
            index = 0
        } else if wanted > target {
            index = characters.count
        } else {
            // A row ends before the line break or the space it wrapped at.
            let end = target + 1 < rowStarts.count ? rowStarts[target + 1] - 1 : characters.count
            index = rowStarts[target]
            var along = 0
            while index < end {
                let width = Self.units(characters[index])
                // Past the middle of a character is nearer to its far side.
                if along + width - goal > goal - along { break }
                along += width
                index += 1
            }
        }
        return wanted - target
    }

    private func offset(from old: Int) -> Int {
        let count = characters[min(old, index)..<max(old, index)].reduce(0) { $0 + $1.utf16.count }
        return index < old ? -count : count
    }

    private func units(_ range: Range<Int>) -> Int {
        characters[range].reduce(0) { $0 + Self.units($1) }
    }

    /// A Latin letter is about one unit wide; Hangul, Chinese characters, kana and emoji two.
    private static func units(_ character: Character) -> Int {
        guard let scalar = character.unicodeScalars.first else { return 1 }
        switch scalar.value {
        case 0x1100...0x115F, 0x2E80...0xA4CF, 0xAC00...0xD7A3, 0xF900...0xFAFF, 0xFE30...0xFE4F,
            0xFF00...0xFF60, 0xFFE0...0xFFE6, 0x1F300...0x1FAFF, 0x20000...0x3FFFD:
            return 2
        default:
            return scalar.properties.isEmojiPresentation ? 2 : 1
        }
    }

    /// Where each row starts.
    private var rowStarts: [Int] {
        var starts = [0]
        var used = 0
        var wordStart = 0
        for (index, character) in characters.enumerated() {
            if character.isNewline {
                starts.append(index + 1)
                used = 0
                wordStart = index + 1
            } else if character == " " {
                // Spaces at the end of a row hang past it.
                used += 1
                wordStart = index + 1
            } else {
                used += Self.units(character)
                guard used > rowUnits else { continue }
                // The word goes to the next row whole, unless it has the row to itself.
                let start = wordStart > starts[starts.count - 1] ? wordStart : index
                starts.append(start)
                used = units(start..<index + 1)
            }
        }
        return starts
    }
}
