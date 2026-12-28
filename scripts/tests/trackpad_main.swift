import CoreGraphics
import Foundation

var failed = 0
func check(_ name: String, _ got: String, _ want: String) {
    if got != want {
        failed += 1
        print("FAIL \(name): \(got), want \(want)")
    }
}

/// Moves a cursor placed at `|` the way the keyboard does and returns the text with the
/// cursor where it ended: the offsets are applied in UTF-16 units, as a host applies them.
func drag(_ text: String, rowUnits: Int = 40, _ moves: (inout TrackpadCursor) -> Int) -> String {
    let parts = text.components(separatedBy: "|")
    var cursor = TrackpadCursor(before: parts[0], after: parts[1], rowUnits: rowUnits)
    let units = Array((parts[0] + parts[1]).utf16)
    let at = parts[0].utf16.count + moves(&cursor)
    return String(utf16CodeUnits: Array(units[..<at]), count: at) + "|"
        + String(utf16CodeUnits: Array(units[at...]), count: units.count - at)
}

// Along the text, by whole characters.
check("left", drag("가나😀|다") { $0.move(-2) }, "가|나😀다")
check("right past the end", drag("ab|c") { $0.move(5) }, "abc|")

// Lines the user broke: the same place in the next line.
check("up", drag("hello\nwor|ld") { $0.moveRows(-1).offset }, "hel|lo\nworld")
check("down", drag("he|llo\nworld") { $0.moveRows(1).offset }, "hello\nwo|rld")
check("up to a short line", drag("hi\nwor|ld") { $0.moveRows(-1).offset }, "hi|\nworld")
check("down over an empty line", drag("ab|c\n\nxyz") { $0.moveRows(2).offset }, "abc\n\nxy|z")
check("hangul is twice as wide", drag("abcdef\n안녕|하세요") { $0.moveRows(-1).offset }, "abcd|ef\n안녕하세요")
check("to hangul", drag("안녕하세요\nabc|def") { $0.moveRows(-1).offset }, "안녕|하세요\nabcdef")

// A run up and down keeps its column through a short line; a move sideways forgets it.
check("column kept", drag("abcdef\nx\nabc|def") {
    let first = $0.moveRows(-1).offset
    return first + $0.moveRows(-1).offset
}, "abc|def\nx\nabcdef")
check("column forgotten", drag("abcdef\nx\nabc|def") {
    let first = $0.moveRows(-1).offset
    let second = $0.move(-1)
    return first + second + $0.moveRows(-1).offset
}, "|abcdef\nx\nabcdef")

// Past the first or the last row: the end of the text, and the rows still to go.
check("up from the first row", drag("hello wor|ld") { $0.moveRows(-1).offset }, "|hello world")
check("down from the last row", drag("hel|lo\nworld") { $0.moveRows(3).offset }, "hello\nworld|")
var top = TrackpadCursor(before: "a\nb", after: "")
check("rows left", "\(top.moveRows(-3).left)", "-2")
check("at the edge", "\(top.isAtEdge)", "true")

// A field shows only some of its text. A move that runs out of it stops at that end; the
// keyboard steps one character further, and the move goes on in what the field shows there.
var up = TrackpadCursor(before: "efghy\nij", after: "")
var went = up.moveRows(-2)
check("up, out of text", "\(went)", "(offset: -8, left: -1)")
check("up, the line before", "\(up.stepped(-1, before: "abcdx", after: ""))", "true")
check("up, finished", "\(up.finishRows())", "(offset: -3, left: 0)")
var down = TrackpadCursor(before: "ab", after: "cdx")
went = down.moveRows(1)
check("down, out of text", "\(went)", "(offset: 3, left: 1)")
down.addRows(1)
check("down, the next line", "\(down.stepped(1, before: "\n", after: "efghy"))", "true")
check("down, on to its end", "\(down.finishRows())", "(offset: 5, left: 1)")
check("down, the line after", "\(down.stepped(1, before: "efghy\n", after: "ijkl"))", "true")
check("down, finished", "\(down.finishRows())", "(offset: 2, left: 0)")
var last = TrackpadCursor(before: "abcdx", after: "")
_ = last.moveRows(1)
check("no text after", "\(last.stepped(1, before: "abcdx", after: ""))", "false")
var first = TrackpadCursor(before: "ab", after: "cdx")
_ = first.moveRows(-1)
check("no text before", "\(first.stepped(-1, before: "", after: "abcdx"))", "false")
// Shown from the middle of a row: the move starts over once the row's start is known.
var middle = TrackpadCursor(before: "cc", after: "cc dddd", rowUnits: 10)
went = middle.moveRows(-1)
check("cut, out of text", "\(went)", "(offset: -2, left: -1)")
check("cut, more of the row", "\(middle.stepped(-1, before: "aaaa bbbb", after: " cccc dddd"))", "true")
check("cut, finished", "\(middle.finishRows())", "(offset: -7, left: 0)")

// A long line wraps at spaces into rows of the width given.
check("wrapped up", drag("aaaa bbbb cc|cc dddd", rowUnits: 10) { $0.moveRows(-1).offset }, "aa|aa bbbb cccc dddd")
check("wrapped down", drag("a|aaa bbbb cccc dddd", rowUnits: 10) { $0.moveRows(1).offset }, "aaaa bbbb c|ccc dddd")
check("a word longer than a row", drag("abcdefghij|klmno", rowUnits: 10) { $0.moveRows(-1).offset }, "|abcdefghijklmno")

// The gesture: sideways travel moves characters, up and down rows, and neither leaks.
func gesture(to end: CGPoint) -> (steps: Int, rows: Int) {
    var gesture = TrackpadGesture()
    let start = CGPoint(x: 200, y: 300)
    gesture.began(at: start, time: 0)
    _ = gesture.holdTimerFired(time: 0.4)
    var steps = 0, rows = 0
    for tick in 1...40 {
        let share = CGFloat(tick) / 40
        let point = CGPoint(x: start.x + (end.x - start.x) * share, y: start.y + (end.y - start.y) * share)
        // Slow enough not to be sped up.
        if case let .move(s, r) = gesture.moved(to: point, time: 0.4 + Double(tick) * 0.05) {
            steps += s
            rows += r
        }
    }
    return (steps, rows)
}
check("drag right", "\(gesture(to: CGPoint(x: 295, y: 300)))", "(steps: 10, rows: 0)")
check("drag right, drifting", "\(gesture(to: CGPoint(x: 295, y: 270)))", "(steps: 10, rows: 0)")
check("drag up", "\(gesture(to: CGPoint(x: 200, y: 230)))", "(steps: 0, rows: -3)")
check("drag up, drifting", "\(gesture(to: CGPoint(x: 220, y: 230)))", "(steps: 0, rows: -3)")
check("drag across", "\(gesture(to: CGPoint(x: 105, y: 370)))", "(steps: -10, rows: 3)")

print(failed == 0 ? "trackpad: all passed" : "trackpad: \(failed) failed")
exit(failed == 0 ? 0 : 1)
