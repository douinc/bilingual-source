import CTinyASR
import Foundation

/// TinyASR's files: a model for each of the user's languages (some share one), one that tells
/// speech from silence and one that tells languages apart. Another pair may need another download.
///
/// They come from a storage bucket, which has no revisions, so each file is checked against its
/// hash: what the app runs cannot change under it.
struct TinyFiles {
    struct Part: Equatable {
        let name: String
        let bytes: Int64
        let hash: String
    }

    var directory = ModelStorage.root.appendingPathComponent("TinyASR")

    static let vad = Part(name: "silero_vad.onnx", bytes: 1_936_861, hash: "4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13")
    static let detector = Part(name: "tinylid.bin", bytes: 3_877_996, hash: "40237963d6012b31ac8a62a3efe887f0a1a1a07ed6dd99bf0b3e48b739029876")

    static func model(_ language: Language) -> Part {
        switch language {
        case .korean:
            return Part(name: "ko.tzf", bytes: 37_771_646, hash: "90628502ceb88b0d06f7d47a0d01f2a2c5be7ff5df940050c8a58837396a24f0")
        case .english, .spanish, .italian, .portuguese:
            return Part(name: "en-es-it-pt.tzf", bytes: 32_201_841, hash: "7f2dcfcf16abd076769291aff538afa48ae08697c1ec69b90c7b9896f28b2e20")
        case .french, .german:
            return Part(name: "fr-de.tzf", bytes: 32_274_593, hash: "bad824503ae2250abab9004e36e863746e540209e01200a2294314e185a6b226")
        case .dutch:
            return Part(name: "nl-sv-no-da-is-af.tzf", bytes: 38_278_216, hash: "f3953e13b986071c11fc333ae6d9ca973fc0a67e9364fb5203e4ac7082e8d234")
        case .arabic:
            return Part(name: "ar.tzf", bytes: 31_288_180, hash: "ab77dcb6a17fd2b4b0d0ecf1534f6b1147ab28dbabcd6e5a4c4340bdd5eeb4e3")
        case .greek:
            return Part(name: "el.tzf", bytes: 35_845_004, hash: "d3f8672c1908d2bcc34c92ee33b32ea89deea0c0e94559b923d5b4a7f3cc2361")
        case .polish:
            return Part(name: "pl-cs-sk.tzf", bytes: 31_813_763, hash: "66ecf9a7b787e9dc77e8b1eb56357e38f309101ea8c531825b34961f8da891fd")
        case .vietnamese:
            return Part(name: "vi.tzf", bytes: 36_794_068, hash: "57435cb0ccc03aabd571b15fe550dcb5474f7abc75d4e7f541aaa7d5cf6d25fe")
        case .japanese:
            return Part(name: "ja.tzf", bytes: 38_764_152, hash: "a45ae9ceefd835f445129186d305162ee40a2c7603b2c8bd762e4a51cbb303d7")
        case .chinese:
            return Part(name: "zh.tzf", bytes: 37_248_428, hash: "533cd1ccf30fc6f4e0308dfa81f80f0323bacc51a927c1850a24e7a8e176bb59")
        }
    }

    /// As the models name it.
    static func code(_ language: Language) -> String { language == .chinese ? "zh-Hans" : language.code }

    static func needed(_ pair: [Language]) -> [Part] {
        var parts = [Part]()
        for part in pair.map(model) + [vad, detector] where !parts.contains(part) { parts.append(part) }
        return parts
    }

    func url(_ part: Part) -> URL { directory.appendingPathComponent(part.name) }

    /// A file gets its name only after it was checked, so one that is there is whole.
    func has(_ part: Part) -> Bool { FileManager.default.fileExists(atPath: url(part).path) }

    func complete(_ pair: [Language]) -> Bool { Self.needed(pair).allSatisfy(has) }
}

/// TinyASR for the app and the keyboard. It has no "clean" mode: fillers stay in.
///
/// The library hears one language per pass. For a language with its own script and English
/// (`TinyMix.applies`), the language's own model goes first: it also writes the English in between,
/// but misspells it. Where that happened the English model hears the recording too, and its
/// words replace those. On 506 recordings of HiKE (real Korean and English mixed, 2026-12-28)
/// this made 24% errors, against 31% for the model of whichever language was detected.
/// Any other pair gets the model of the detected language, and words in the other may be lost.
///
/// An actor, because the library's objects are not thread-safe.
actor TinyRecognizer {
    private let files: TinyFiles
    /// The app keeps every model it loaded. The keyboard, which iOS ends when it uses too much
    /// memory, holds one at a time: each takes about 50 MB.
    private let keepsAll: Bool
    nonisolated private let pair: [Language]
    private var models: [String: OpaquePointer] = [:]
    private var detector: OpaquePointer?
    private var hints = ""

    /// An iPhone has two fast cores. More threads make it slower: each step waits for the slowest.
    private static let threads: UInt32 = 2

    /// Loads what the first pass needs, so files that do not work are found here.
    init(files: TinyFiles, pair: [Language], keepsAll: Bool) throws {
        self.files = files
        self.pair = pair
        self.keepsAll = keepsAll
        do {
            for language in keepsAll ? pair : [TinyMix.first(pair)] {
                let part = TinyFiles.model(language)
                if models[part.name] == nil { models[part.name] = try Self.load(part, files) }
            }
            if keepsAll, !TinyMix.applies(pair) { detector = try Self.loadDetector(files) }
        } catch {
            // An initializer that throws runs no deinit.
            models.values.forEach { tinyasr_free($0) }
            throw error
        }
    }

    deinit {
        models.values.forEach { tinyasr_free($0) }
        if let detector { tinylid_free(detector) }
    }

    nonisolated func covers(_ pair: [Language]) -> Bool { Set(pair) == Set(self.pair) }

    /// A live pass in the keyboard uses only the first model: changing models takes time and
    /// memory, for text that is only shown.
    /// `hints`: words the user is likely to say (`TinyMix.hints`).
    func transcribe(
        _ samples: [Float], language: LanguageMode, pair: [Language], hints: String = "", isLive: Bool = false
    ) throws -> String {
        self.hints = hints
        if case .only(let one) = language { return TinyMix.text(try recognize(samples, one)) }
        if TinyMix.applies(pair) {
            let own = try recognize(samples, TinyMix.first(pair))
            guard TinyMix.needsEnglish(own), keepsAll || !isLive else { return TinyMix.text(own) }
            try Task.checkCancellation()
            return TinyMix.text(TinyMix.merge(own, try recognize(samples, .english)))
        }
        guard let heard = try detect(samples, pair) else { return "" }
        for language in [heard] + pair.filter({ $0 != heard }) {
            try Task.checkCancellation()
            let text = TinyMix.text(try recognize(samples, language))
            if !text.isEmpty { return text }
        }
        return ""
    }

    private static func load(_ part: TinyFiles.Part, _ files: TinyFiles) throws -> OpaquePointer {
        var reason = [CChar](repeating: 0, count: 512)
        guard let model = tinyasr_load_file(files.url(part).path, files.url(TinyFiles.vad).path, &reason, reason.count)
        else { throw TinyError.library(String(cString: reason)) }
        tinyasr_set_threads(model, threads)
        return model
    }

    private static func loadDetector(_ files: TinyFiles) throws -> OpaquePointer {
        let vad = [UInt8](try Data(contentsOf: files.url(TinyFiles.vad)))
        let bytes = [UInt8](try Data(contentsOf: files.url(TinyFiles.detector)))
        guard let lid = tinylid_load(bytes, bytes.count) else { throw TinyError.library(TinyFiles.detector.name) }
        guard tinylid_set_vad(lid, vad, vad.count) == 0 else {
            tinylid_free(lid)
            throw TinyError.library(TinyFiles.vad.name)
        }
        tinylid_set_threads(lid, threads)
        return lid
    }

    private func model(_ language: Language) throws -> OpaquePointer {
        let part = TinyFiles.model(language)
        if let model = models[part.name] { return model }
        if !keepsAll {
            models.values.forEach { tinyasr_free($0) }
            models = [:]
        }
        let model = try Self.load(part, files)
        models[part.name] = model
        return model
    }

    /// Nil when no speech is heard.
    private func detect(_ samples: [Float], _ pair: [Language]) throws -> Language? {
        let lid = try detector ?? Self.loadDetector(files)
        if keepsAll { detector = lid }
        defer { if !keepsAll { tinylid_free(lid) } }
        var code = [CChar](repeating: 0, count: 32)
        let candidates = pair.map(TinyFiles.code).joined(separator: ",")
        guard tinylid_detect(lid, samples, samples.count, candidates, &code, code.count, nil) == 1 else { return nil }
        let found = String(cString: code)
        return pair.first { TinyFiles.code($0) == found } ?? pair.first
    }

    private func recognize(_ samples: [Float], _ language: Language) throws -> [TinyWord] {
        var reason = [CChar](repeating: 0, count: 512)
        guard let file = tinyasr_file_new(try model(language), TinyFiles.code(language), 0, &reason, reason.count)
        else { throw TinyError.library(String(cString: reason)) }
        defer { tinyasr_file_free(file) }
        // As a "description": in a "title" the library would also pair up neighbouring words.
        if !hints.isEmpty { tinyasr_file_set_context(file, nil, hints, nil, 0) }
        tinyasr_file_push(file, samples, samples.count)
        tinyasr_file_finish(file)
        var words = [TinyWord]()
        while let piece = tinyasr_file_next(file) {
            words += try JSONDecoder().decode([TinyWord].self, from: Data(String(cString: piece).utf8))
        }
        return words
    }
}

enum TinyError: LocalizedError {
    case library(String)

    var errorDescription: String? {
        if case .library(let reason) = self { return "TinyASR: " + reason }
        return nil
    }
}

struct TinyWord: Decodable, Equatable {
    var text: String
    /// Seconds into the recording.
    var start: Double
    var end: Double
    /// Follows the word before it without a space.
    var join: Bool?
}

/// Puts the English model's words where the other language's model wrote English.
/// `TinyMix` in the Android app does the same.
enum TinyMix {
    private static let ownScript: Set<Language> = [.korean, .japanese, .chinese, .arabic, .greek]

    static func applies(_ pair: [Language]) -> Bool { pair.contains(.english) && !ownScript.isDisjoint(with: pair) }

    /// The language whose model hears a recording first.
    static func first(_ pair: [Language]) -> Language { pair.first(where: ownScript.contains) ?? pair[0] }

    /// One English word alone is left as it is: replacing those made no fewer errors.
    static func needsEnglish(_ own: [TinyWord]) -> Bool {
        !own.contains { hasOwn($0.text) } || runs(own).contains { $0.count > 1 }
    }

    static func merge(_ own: [TinyWord], _ english: [TinyWord]) -> [TinyWord] {
        // Nothing in the language's own script: the recording is in English.
        guard own.contains(where: { hasOwn($0.text) }) else { return english.isEmpty ? own : english }
        var out = [TinyWord]()
        var next = 0
        for run in runs(own) where run.count > 1 {
            let start = own[run.lowerBound].start, end = own[run.upperBound - 1].end
            var heard = english.filter { (start...max(start, end)).contains(($0.start + $0.end) / 2) }
            // Far more or fewer words: the English model heard something else there.
            guard heard.count * 2 >= run.count, heard.count <= run.count * 2 else { continue }
            heard[0].join = own[run.lowerBound].join
            // A particle stays on the word it belongs to: "control에".
            let last = own[run.upperBound - 1].text
            if let particle = last.firstIndex(where: isOwn) {
                var word = heard[heard.count - 1].text
                while let mark = word.last, !mark.isLetter, !mark.isNumber { word.removeLast() }
                heard[heard.count - 1].text = word + last[particle...]
            }
            out += own[next..<run.lowerBound] + heard
            next = run.upperBound
        }
        return out + own[next...]
    }

    /// What the user's dictionary writes, for the models to listen for. On 200 recordings of HiKE,
    /// with most of the English words in the dictionary, it took the errors from 25% to 20%;
    /// words that were not said did no harm. The library uses 32, so the newest go first.
    /// Symbols and whole sentences are not words to listen for.
    static func hints(_ written: [String]) -> String {
        var words = [String]()
        for entry in written.reversed() {
            let parts = entry.split(whereSeparator: \.isWhitespace).map(String.init)
            guard parts.count <= 3 else { continue }
            for word in parts where word.filter(\.isLetter).count >= 3 && !words.contains(word) { words.append(word) }
        }
        return words.prefix(32).joined(separator: " ")
    }

    static func text(_ words: [TinyWord]) -> String {
        var text = ""
        for word in words {
            if !text.isEmpty, word.join != true { text += " " }
            text += word.text
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Neighbouring words with Latin letters. One that ends in the other script ends its run.
    private static func runs(_ words: [TinyWord]) -> [Range<Int>] {
        var found = [Range<Int>]()
        var at = 0
        while at < words.count {
            let start = at
            while at < words.count, words[at].text.contains(where: isLatin) {
                at += 1
                if hasOwn(words[at - 1].text) { break }
            }
            if at > start { found.append(start..<at) } else { at += 1 }
        }
        return found
    }

    private static func isLatin(_ letter: Character) -> Bool { letter.isASCII && letter.isLetter }
    private static func isOwn(_ letter: Character) -> Bool { letter.isLetter && letter.unicodeScalars.first!.value > 0x24F }
    private static func hasOwn(_ text: String) -> Bool { text.contains(where: isOwn) }
}
