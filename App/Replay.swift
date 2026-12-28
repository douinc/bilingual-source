import Foundation

/// A finished game, played back: what the shared GIF and the picture of it in the app show
/// at any moment. Only times and numbers; `ReplayPainter` draws it. Keep both platforms the same.
struct Replay: Equatable, Sendable {
    /// How far a game was at a time of its own clock, in seconds.
    struct Step: Equatable, Sendable {
        var time: Double
        var count: Int
    }

    enum Game: Equatable, Sendable {
        /// `typed` is the user's own rhythm: how many characters were there after each key.
        case speed(passage: String, source: String, speaking: Double, typing: Double, typed: [Step])
        /// `phrases` is what to say for each emoji, `lit` when each one lit up.
        case emoji(symbols: [String], phrases: [String], lit: [Double])
    }

    /// The words on it, in the user's language.
    struct Labels: Equatable, Sendable {
        var title: String
        var speaking = ""
        var typing = ""
        /// "3.5×", or nothing for the emoji.
        var headline = ""
        var verdict: String
    }

    let game: Game
    let labels: Labels

    static let lead = 0.4
    static let hold = 2.6
    static let fade = 0.25
    /// A longer game plays faster than it was; its clock still counts the real milliseconds.
    static let longest = 6.0
    static let framesPerSecond = 20.0

    /// How long the game took.
    var seconds: Double {
        switch game {
        case .speed(_, _, let speaking, let typing, _): max(speaking, typing)
        case .emoji(_, _, let lit): lit.last ?? 0
        }
    }

    private var playing: Double { min(max(seconds, 0.1), Self.longest) }
    /// One round of the loop.
    var length: Double { Self.lead + playing + Self.hold }

    /// The game's own clock at a moment of the loop.
    func clock(at moment: Double) -> Double {
        min(max((moment - Self.lead) / playing, 0), 1) * seconds
    }

    /// How far the result has faded in, 0...1.
    func result(at moment: Double) -> Double {
        min(max((moment - Self.lead - playing) / Self.fade, 0), 1)
    }

    /// How far emoji `index` has lit up, 0...1.
    func glow(of index: Int, at moment: Double) -> Double {
        guard case .emoji(_, _, let lit) = game, seconds > 0 else { return 0 }
        let began = Self.lead + lit[index] / seconds * playing
        return min(max((moment - began) / Self.fade, 0), 1)
    }

    /// How many characters had been typed at a time of the clock.
    static func count(_ steps: [Step], at time: Double) -> Int {
        steps.last { $0.time <= time }?.count ?? 0
    }

    /// The pictures of the GIF: the moment each shows, and for how long. The result comes first
    /// for an instant: apps that show a GIF as a still picture show its first one, and in the
    /// loop it only goes on from the last.
    var frames: [(moment: Double, seconds: Double)] {
        let step = 1 / Self.framesPerSecond
        let moving = playing + Self.fade
        let count = Int((moving / step).rounded(.up))
        return [(length, step), (0, Self.lead)]
            + (1...count).map { (Self.lead + min(Double($0) * step, moving), step) }
            + [(length, Self.hold - Self.fade)]
    }

    /// "12.345"
    static func milliseconds(_ seconds: Double) -> String {
        String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), seconds)
    }
}

/// When each emoji of a riddle lit up, on a clock that runs only while the user speaks.
struct RiddleClock: Equatable {
    private(set) var lit: [Double] = []
    private var spent = 0.0
    private var began: Date?

    func seconds(_ now: Date = Date()) -> Double { spent + (began.map { now.timeIntervalSince($0) } ?? 0) }

    mutating func start(_ now: Date = Date()) { began = began ?? now }

    mutating func stop(_ now: Date = Date()) {
        spent = seconds(now)
        began = nil
    }

    /// `count` emoji are lit now. Ones that were heard together are spread over the time since
    /// the last, as they were said.
    mutating func light(_ count: Int, _ now: Date = Date()) {
        let new = count - lit.count
        guard new > 0 else { return }
        let from = lit.last ?? 0, to = seconds(now)
        lit += (1...new).map { from + (to - from) * Double($0) / Double(new) }
    }
}
