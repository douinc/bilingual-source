import CoreTransferable
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Draws a replay at any moment, in a square of `side` points: a quiet dark page, small type,
/// one accent. The same picture is on the screen and in the GIF.
final class ReplayPainter {
    static let side: CGFloat = 360
    private static let margin: CGFloat = 28
    private static let page = UIColor(red: 0.059, green: 0.090, blue: 0.078, alpha: 1)
    private static let faint = UIColor(red: 0.29, green: 0.37, blue: 0.33, alpha: 1)
    private static let quiet = UIColor(red: 0.49, green: 0.58, blue: 0.53, alpha: 1)
    private static let bright = UIColor(red: 0.92, green: 0.95, blue: 0.93, alpha: 1)
    private static let accent = UIColor(red: 0.55, green: 0.88, blue: 0.68, alpha: 1)

    private let replay: Replay
    private let leaves = UIImage(named: "BilingualLeaves")
    // The passage, laid out once: its letters only change colour.
    private let storage = NSTextStorage()
    private let layout = NSLayoutManager()
    private let container = NSTextContainer()
    /// Where each character of the passage begins, in UTF-16, and its end.
    private var starts: [Int] = []
    private let rightToLeft: Bool
    /// Each emoji in colour and in grey, drawn once.
    private var pictures: [String: (color: UIImage, grey: UIImage)] = [:]

    init(_ replay: Replay) {
        self.replay = replay
        guard case .speed(let passage, _, _, _, _) = replay.game else {
            rightToLeft = false
            return
        }
        // Arabic letters join: a font of equal widths would stretch them.
        rightToLeft = passage.unicodeScalars.contains { (0x0590...0x08FF).contains($0.value) }
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        container.size = CGSize(width: Self.side - 2 * Self.margin, height: .greatestFiniteMagnitude)
        for size in stride(from: CGFloat(22), through: 11, by: -1) {
            let style = NSMutableParagraphStyle()
            style.lineSpacing = size * 0.4
            style.lineBreakStrategy = .hangulWordPriority
            style.alignment = rightToLeft ? .right : .left
            style.baseWritingDirection = rightToLeft ? .rightToLeft : .leftToRight
            storage.setAttributedString(NSAttributedString(string: passage, attributes: [
                .font: rightToLeft ? .systemFont(ofSize: size, weight: .medium) : Self.mono(size, .medium), .paragraphStyle: style,
            ]))
            layout.ensureLayout(for: container)
            if layout.usedRect(for: container).height <= 134 { break }
        }
        starts = passage.indices.map { $0.utf16Offset(in: passage) } + [passage.utf16.count]
    }

    private static func mono(_ size: CGFloat, _ weight: UIFont.Weight = .regular) -> UIFont {
        .monospacedSystemFont(ofSize: size, weight: weight)
    }

    /// Draws into the current UIKit context, `side` points wide.
    func draw(at moment: Double) {
        Self.page.setFill()
        UIRectFill(CGRect(x: 0, y: 0, width: Self.side, height: Self.side))
        leaves?.draw(in: CGRect(x: Self.margin, y: 24, width: 20, height: 20))
        text("bilingual", Self.mono(13, .medium), Self.quiet, x: Self.margin + (leaves == nil ? 0 : 26), middle: 34)
        text(replay.labels.title, Self.mono(11), Self.quiet, right: Self.side - Self.margin, middle: 34, width: 190)
        let clock = replay.clock(at: moment), result = replay.result(at: moment)
        switch replay.game {
        case .speed(_, let source, let speaking, let typing, let typed):
            passage(voice: speaking > 0 ? min(clock / speaking, 1) : 1, typed: Replay.count(typed, at: clock), running: result == 0)
            text(source, Self.mono(10), Self.faint, x: Self.margin, middle: 214, width: Self.side - 2 * Self.margin)
            timer(replay.labels.speaking, min(clock, speaking), done: clock >= speaking, x: Self.margin, color: Self.accent)
            timer(replay.labels.typing, min(clock, typing), done: clock >= typing, x: Self.side / 2 + 6, color: Self.bright)
            let end = text(replay.labels.headline, Self.mono(30, .bold), Self.accent.withAlphaComponent(result), x: Self.margin, middle: 303, width: 150)
            text(replay.labels.verdict, Self.mono(13, .medium), Self.bright.withAlphaComponent(result), x: end + 12, middle: 305,
                 width: Self.side - Self.margin - end - 12)
        case .emoji(let symbols, let phrases, _):
            emoji(symbols, phrases, moment)
            let time = Replay.milliseconds(clock)
            text(time, Self.mono(46, .semibold), result > 0 ? Self.accent : Self.bright, center: Self.side / 2, middle: 238)
            text("✓ " + replay.labels.verdict, Self.mono(14, .medium), Self.bright.withAlphaComponent(result), center: Self.side / 2, middle: 286)
        }
        text("bilingual.dou.so", Self.mono(10), Self.quiet, center: Self.side / 2, middle: 338)
    }

    private func passage(voice: Double, typed: Int, running: Bool) {
        let count = starts.count - 1
        let spoken = Int((voice * Double(count)).rounded(.down)), keyed = min(typed, count)
        storage.beginEditing()
        storage.addAttribute(.foregroundColor, value: Self.faint, range: NSRange(location: 0, length: starts[count]))
        storage.addAttribute(.foregroundColor, value: Self.accent, range: NSRange(location: 0, length: starts[spoken]))
        storage.addAttribute(.foregroundColor, value: Self.bright, range: NSRange(location: 0, length: starts[keyed]))
        storage.endEditing()
        let origin = CGPoint(x: Self.margin, y: 68)
        layout.drawGlyphs(forGlyphRange: layout.glyphRange(for: container), at: origin)
        guard running else { return }
        if spoken < count { caret(before: spoken, Self.accent, origin) }
        if keyed < count { caret(before: keyed, Self.bright, origin) }
    }

    private func caret(before index: Int, _ color: UIColor, _ origin: CGPoint) {
        let glyph = layout.glyphIndexForCharacter(at: starts[index])
        let line = layout.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil)
        let box = layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
        let font = storage.attribute(.font, at: starts[index], effectiveRange: nil) as? UIFont
        let height = (font?.lineHeight ?? 16) + 2
        // A line break's box is the rest of the line: its caret is where the line begins or ends.
        let leftward = layout.propertyForGlyph(at: glyph) != .controlCharacter && rightToLeft
        color.setFill()
        UIBezierPath(roundedRect: CGRect(x: origin.x + (leftward ? box.maxX : box.minX) - 1.5, y: origin.y + line.minY - 1,
                                         width: 2, height: height), cornerRadius: 1).fill()
    }

    private func timer(_ label: String, _ seconds: Double, done: Bool, x: CGFloat, color: UIColor) {
        text(label, Self.mono(11), Self.quiet, x: x, middle: 238, width: 140)
        text(Replay.milliseconds(seconds), Self.mono(27, .semibold), done ? color : color.withAlphaComponent(0.75), x: x, middle: 262, width: 144)
    }

    private func emoji(_ symbols: [String], _ phrases: [String], _ moment: Double) {
        let slot = min((Self.side - 2 * Self.margin) / CGFloat(symbols.count), 84)
        let size = slot * 0.68
        let left = (Self.side - slot * CGFloat(symbols.count)) / 2
        var said: String?
        for (index, symbol) in symbols.enumerated() {
            let glow = replay.glow(of: index, at: moment)
            if glow > 0, index < phrases.count { said = phrases[index] }
            let center = CGPoint(x: left + slot * (CGFloat(index) + 0.5), y: 128)
            let picture = picture(of: symbol, size: size)
            // Past its size and back: it pops.
            let side = picture.color.size.width * (0.84 + 0.16 * glow + 0.18 * sin(glow * .pi))
            let area = CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
            if glow < 1 { picture.grey.draw(in: area, blendMode: .normal, alpha: 0.4 * (1 - glow)) }
            if glow > 0 { picture.color.draw(in: area, blendMode: .normal, alpha: glow) }
        }
        if let said {
            text("“\(said)”", Self.mono(13), Self.quiet, center: Self.side / 2, middle: 190)
        }
    }

    private func picture(of symbol: String, size: CGFloat) -> (color: UIImage, grey: UIImage) {
        if let made = pictures[symbol] { return made }
        let line = NSAttributedString(string: symbol, attributes: [.font: UIFont.systemFont(ofSize: size)])
        let box = line.size(), side = max(box.width, box.height).rounded(.up)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let color = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            line.draw(at: CGPoint(x: (side - box.width) / 2, y: (side - box.height) / 2))
        }
        let made = (color, Self.grey(color))
        pictures[symbol] = made
        return made
    }

    private static func grey(_ image: UIImage) -> UIImage {
        guard let source = image.cgImage,
              let context = CGContext(data: nil, width: source.width, height: source.height, bitsPerComponent: 8, bytesPerRow: source.width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data
        else { return image }
        context.draw(source, in: CGRect(x: 0, y: 0, width: source.width, height: source.height))
        let bytes = data.bindMemory(to: UInt8.self, capacity: source.width * source.height * 4)
        for pixel in stride(from: 0, to: source.width * source.height * 4, by: 4) {
            let light = (Int(bytes[pixel]) * 54 + Int(bytes[pixel + 1]) * 183 + Int(bytes[pixel + 2]) * 19) >> 8
            for part in 0..<3 { bytes[pixel + part] = UInt8(light) }
        }
        return context.makeImage().map { UIImage(cgImage: $0, scale: image.scale, orientation: .up) } ?? image
    }

    /// One line of text; it shrinks to fit `width`. Returns where it ends.
    @discardableResult
    private func text(_ string: String, _ font: UIFont, _ color: UIColor, x: CGFloat? = nil, right: CGFloat? = nil,
                      center: CGFloat? = nil, middle: CGFloat, width: CGFloat = 304) -> CGFloat {
        var line = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
        var size = line.size()
        if size.width > width {
            let small = font.withSize(max(font.pointSize * width / size.width * 0.99, 6))
            line = NSAttributedString(string: string, attributes: [.font: small, .foregroundColor: color])
            size = line.size()
        }
        let left = x ?? right.map { $0 - size.width } ?? (center ?? 0) - size.width / 2
        line.draw(at: CGPoint(x: left, y: middle - size.height / 2))
        return left + size.width
    }
}

/// The replay as a file to send.
struct ReplayGif: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .gif) { SentTransferredFile($0.url) }
    }

    /// Draws and writes the GIF. Takes a moment: not for the main thread.
    static func make(_ replay: Replay, pixels: CGFloat = 540) -> ReplayGif? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bilingual-\(UUID().uuidString.prefix(8)).gif")
        let frames = replay.frames
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, frames.count, nil)
        else { return nil }
        let gif = kCGImagePropertyGIFDictionary
        CGImageDestinationSetProperties(file, [gif: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let painter = ReplayPainter(replay)
        let format = UIGraphicsImageRendererFormat()
        format.scale = pixels / ReplayPainter.side
        format.opaque = true
        format.preferredRange = .standard
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: ReplayPainter.side, height: ReplayPainter.side), format: format)
        for frame in frames {
            if Task.isCancelled { return nil }
            autoreleasepool {
                if let picture = renderer.image(actions: { _ in painter.draw(at: frame.moment) }).cgImage {
                    CGImageDestinationAddImage(file, picture, [gif: [
                        kCGImagePropertyGIFDelayTime: frame.seconds, kCGImagePropertyGIFUnclampedDelayTime: frame.seconds,
                    ]] as CFDictionary)
                }
            }
        }
        return CGImageDestinationFinalize(file) ? ReplayGif(url: url) : nil
    }
}

/// The replay, playing, and under it the button that sends it as a GIF.
struct ReplayCard: View {
    let replay: Replay
    /// Words to go with the GIF.
    let message: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var painter: ReplayPainter?
    @State private var began = Date()
    @State private var gif: ReplayGif?
    @State private var failed = false

    var body: some View {
        VStack(spacing: 14) {
            TimelineView(.animation(paused: reduceMotion)) { timeline in
                Canvas { context, size in
                    let moment = reduceMotion ? replay.length
                        : timeline.date.timeIntervalSince(began).truncatingRemainder(dividingBy: replay.length)
                    context.scaleBy(x: size.width / ReplayPainter.side, y: size.width / ReplayPainter.side)
                    context.withCGContext { cg in
                        UIGraphicsPushContext(cg)
                        painter?.draw(at: max(moment, 0))
                        UIGraphicsPopContext()
                    }
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .accessibilityElement()
            .accessibilityLabel([replay.labels.headline, replay.labels.verdict, Replay.milliseconds(replay.seconds) + " s"]
                .filter { !$0.isEmpty }.joined(separator: " "))
            .accessibilityIdentifier("replay")
            if let gif {
                ShareLink(item: gif, message: Text(message),
                          preview: SharePreview(replay.labels.title, image: Image("BilingualLeaves"))) { label }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .accessibilityIdentifier("shareResult")
            } else if failed {
                // No room for the file, for one: the words can still go.
                ShareLink(item: message) { label }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 52)
            }
        }
        .task(id: replay) {
            painter = ReplayPainter(replay)
            began = Date()
            gif = nil
            failed = false
            let replay = replay
            let work = Task.detached(priority: .userInitiated) { ReplayGif.make(replay) }
            let made = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
            guard !Task.isCancelled else { return }
            gif = made
            failed = made == nil
        }
    }

    private var label: some View {
        Label(UIStrings.text("ui_share"), systemImage: "square.and.arrow.up")
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 52)
    }
}

/// A running time with its milliseconds.
struct RunningTime: View {
    /// The seconds to show at a moment.
    let seconds: (Date) -> Double
    var running = true

    var body: some View {
        TimelineView(.animation(paused: !running)) { timeline in
            Text(Replay.milliseconds(max(seconds(running ? max(timeline.date, Date()) : timeline.date), 0)))
                .font(.system(size: 40, weight: .semibold, design: .monospaced))
                .foregroundStyle(running ? Color.botanical : .secondary)
        }
        .accessibilityHidden(true)
    }
}
