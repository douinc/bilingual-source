import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Stand-ins for what the app has around the engine.
enum UIStrings { static func text(_ key: String) -> String { key } }
enum EngineID { case tinyASR }
enum EngineError: Error { case notDownloaded(EngineID), notLoaded(EngineID), unsupported(String) }
struct Entry { var written: String }
enum SharedSettings {
    static var languages: [Language] = [.korean, .english]
    static var lexiconEntries: [Entry] = []
}
enum ModelStorage { static let root = URL(fileURLWithPath: CommandLine.arguments[1]) }
struct TranscribeOptions { var language: LanguageMode; var pair: [Language]; var isLive = false }
protocol SpeechEngine: AnyObject {}
enum CompactDownload {
    static func fetch(_ url: URL, progress: @escaping @Sendable (Int64) -> Void) async throws -> (URL, URLResponse) { throw CancellationError() }
    static func hash(_ url: URL) throws -> String { "" }
}

// Every language has a model, and pairs that share one need it once.
for language in Language.allCases { precondition(TinyFiles.model(language).hash.count == 64) }
precondition(TinyFiles.needed([.spanish, .english]).count == 3)
precondition(TinyFiles.needed([.korean, .english]).count == 4)

// Merging: English spelled by the English model, particles kept, a lone word and other counts left.
func words(_ list: [(String, Double)]) -> [TinyWord] { list.map { TinyWord(text: $0.0, start: $0.1, end: $0.1 + 1, join: nil) } }
let own = words([("환자의", 0), ("viron", 1), ("signs,", 2), ("bolid", 3), ("controle에", 4), ("nise", 5), ("끝.", 6)])
let heard = words([("Hwanja", 0), ("vital", 1), ("signs", 2), ("bleeding", 3), ("control.", 4), ("nice", 5), ("good", 6)])
precondition(TinyMix.text(TinyMix.merge(own, heard)) == "환자의 vital signs bleeding control에 nise 끝.")
precondition(TinyMix.merge(own, []) == own && TinyMix.merge(own, words([("a", 1)])) == own)
precondition(TinyMix.merge(words([("helo", 0)]), words([("hello", 0)]))[0].text == "hello")
precondition(!TinyMix.needsEnglish(words([("완전", 0), ("nice", 1)])) && TinyMix.needsEnglish(own) && TinyMix.needsEnglish([]))
precondition(TinyMix.applies([.english, .korean]) && !TinyMix.applies([.french, .english]) && !TinyMix.applies([.korean, .japanese]))
precondition(TinyMix.first([.english, .korean]) == .korean)

precondition(TinyMix.hints(["Kubernetes", "!", "ㅋㅋ", "pull request", "my long address in Seoul", "Kubernetes"]) == "Kubernetes pull request")
precondition(TinyMix.hints((1...40).map { "word\($0)" }).hasPrefix("word40 word39 ") && TinyMix.hints((1...40).map { "word\($0)" }).split(separator: " ").count == 32)

// A gzip header with and without a file name.
let tail = Data(repeating: 9, count: 8)
let plain = Data([0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 3, 1, 2, 3]) + tail
let named = Data([0x1f, 0x8b, 8, 8, 0, 0, 0, 0, 0, 3, 0x6b, 0x6f, 0, 1, 2, 3]) + tail
precondition(Gzip.body(plain) == Data([1, 2, 3]))
precondition(Gzip.body(named) == Data([1, 2, 3]))
precondition(Gzip.body(Data(repeating: 0, count: 40)) == nil)

#if canImport(Darwin)
let unpacked = try Gzip.unpack(Data(base64Encoded: "H4sIAAAAAAACAwvJzKt0DA4CAMqzkzAHAAAA")!)
precondition(unpacked == Data("TinyASR".utf8))
#endif

let engine = TinyEngine()
try await engine.load()
precondition(engine.isLoaded)
func say(_ clip: String, _ mode: LanguageMode) async throws -> String {
    let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent(clip + ".wav"))
    let samples = data.dropFirst(44).withUnsafeBytes { $0.bindMemory(to: Int16.self).map { Float($0) / 32768 } }
    let text = try await engine.transcribe(samples, options: TranscribeOptions(language: mode, pair: SharedSettings.languages))
    print("\(clip) \(mode.rawValue): \(text)")
    return text
}
let korean = "내일 오후 3시에 강남역에서 만나서 같이 저녁 먹을까요?"
let english = "Let's schedule the design review for Thursday afternoon and share the notes with the team."
for mode in [LanguageMode.mixed, .only(.korean)] { let text = try await say("ko1", mode); precondition(text == korean, text) }
for mode in [LanguageMode.mixed, .only(.english)] { let text = try await say("en1", mode); precondition(text == english, text) }
// These clips splice two voices, which is harder than real mixed speech.
for clip in ["mix1", "mix2", "mix3", "mix4", "mixshort"] { let text = try await say(clip, .mixed); precondition(!text.isEmpty) }
let silence = try await engine.transcribe([Float](repeating: 0, count: 32_000), options: TranscribeOptions(language: .mixed, pair: SharedSettings.languages))
precondition(silence.isEmpty, silence)
// The dictionary's words are listened for.
SharedSettings.lexiconEntries = [Entry(written: "deploy"), Entry(written: "staging"), Entry(written: "deployment pipeline"), Entry(written: "Kubernetes")]
for clip in ["mix1", "mix2", "ko1", "en1"] { _ = try await say(clip, .mixed) }
SharedSettings.lexiconEntries = []
// As the keyboard runs it, one model at a time: the same text.
let small = try TinyRecognizer(files: TinyFiles(), pair: [.korean, .english], keepsAll: false)
for clip in ["mix2", "ko1", "en1", "mix4"] {
    let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent(clip + ".wav"))
    let samples = data.dropFirst(44).withUnsafeBytes { $0.bindMemory(to: Int16.self).map { Float($0) / 32768 } }
    let text = try await small.transcribe(samples, language: .mixed, pair: [.korean, .english])
    let whole = try await say(clip, .mixed)
    precondition(text == whole, text)
}
SharedSettings.languages = [.french, .german]
precondition(!engine.isLoaded)
print("TinyASR OK")
