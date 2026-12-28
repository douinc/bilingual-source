import Foundation

// Checks the replay's times and writes sample GIFs to the folder given.

var failures = 0
func expect(_ condition: Bool, _ message: String) {
    if !condition {
        failures += 1
        print("FAILED: \(message)")
    }
}

var clock = RiddleClock()
let start = Date()
clock.start(start)
clock.light(1, start.addingTimeInterval(1))
clock.stop(start.addingTimeInterval(2))
expect(clock.seconds(start.addingTimeInterval(60)) == 2, "the clock stands between dictations")
clock.start(start.addingTimeInterval(100))
clock.light(1, start.addingTimeInterval(100.5))
clock.light(3, start.addingTimeInterval(101))
expect(clock.lit == [1, 2, 3], "emoji heard together are spread out")

expect(Replay.milliseconds(12.3456) == "12.346", "milliseconds")
let steps = [Replay.Step(time: 0, count: 1), Replay.Step(time: 1, count: 5), Replay.Step(time: 2, count: 4)]
expect(Replay.count(steps, at: 1.5) == 5 && Replay.count(steps, at: 9) == 4 && Replay.count([], at: 1) == 0, "typed so far")

func speed(_ passage: Passage, _ speaking: Double, _ typing: Double, _ words: Replay.Labels) -> Replay {
    let count = passage.text.count
    let typed = (1...count).map { Replay.Step(time: typing * pow(Double($0) / Double(count), 1.1), count: $0) }
    return Replay(game: .speed(passage: passage.text, source: passage.source, speaking: speaking, typing: typing, typed: typed), labels: words)
}
let english = Replay.Labels(title: "Speed challenge", speaking: "Speaking", typing: "Typing", headline: "4.3×", verdict: "faster by voice")
let korean = Replay.Labels(title: "스피드 챌린지", speaking: "말하기", typing: "타이핑", headline: "3.1×", verdict: "목소리가 더 빨라요")
let samples: [(String, Replay)] = [
    ("speed-en", speed(Passage.all(for: [.english, .korean])[2], 7.482, 32.117, english)),
    ("speed-ko", speed(Passage.all(for: [.korean, .english])[0], 6.204, 19.351, korean)),
    ("speed-ar", speed(Passage.all(for: [.arabic, .english])[0], 5.113, 16.002, english)),
    ("speed-fr", speed(Passage.all(for: [.french, .english])[0], 6.113, 26.002, english)),
    ("emoji-3", Replay(game: .emoji(symbols: ["🔥", "🏠", "💀"], phrases: ["fire emoji", "house emoji", "skull emoji"], lit: [1.204, 2.331, 3.482]),
                       labels: .init(title: "Read emoji aloud", verdict: "You got it"))),
    ("emoji-5", Replay(game: .emoji(symbols: ["🤝", "💪", "🚀", "💯", "🔥"], phrases: ["악수 이모지", "근육 이모지", "로켓 이모지", "백점 이모지", "불 이모지"],
                                    lit: [1.1, 2, 3.2, 4.4, 5.127]),
                       labels: .init(title: "이모지 소리 내어 읽기", verdict: "맞았어요"))),
]
for (name, replay) in samples {
    let frames = replay.frames
    expect(replay.clock(at: frames[1].moment) == 0 && replay.clock(at: frames.last!.moment) == replay.seconds, "\(name) runs from nothing to the end")
    expect(abs(frames.dropFirst().reduce(0) { $0 + $1.seconds } - replay.length) < 0.06, "\(name) keeps its time")
    let began = Date()
    guard let gif = ReplayGif.make(replay) else {
        expect(false, "\(name) was not written")
        continue
    }
    let target = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(name + ".gif")
    try? FileManager.default.removeItem(at: target)
    try! FileManager.default.moveItem(at: gif.url, to: target)
    let size = try! Data(contentsOf: target).count
    expect(size < 3_000_000, "\(name) is too big to send")
    print("\(name): \(frames.count) frames, \(size / 1000) kB, \(Int(Date().timeIntervalSince(began) * 1000)) ms")
}
print(failures == 0 ? "replay: all passed" : "replay: \(failures) failed")
exit(failures == 0 ? 0 : 1)
