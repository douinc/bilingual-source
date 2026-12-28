import UIKit

/// What the bar shows.
struct BarContent: Equatable {
    enum Look: Equatable {
        /// Nothing can be dictated: no Full Access.
        case disabled
        /// The app's microphone session is off.
        case off
        case ready
        case recording
        case transcribing
    }

    var look = Look.off
    var text = ""
    /// `text` is what was heard so far, not a status.
    var isTranscript = false
    var elapsed: String?
    /// Seconds left of a dictation that has a limit, shown at the bar's left end.
    var countdown: Int?
    /// 0...1, one for each bar of the meter.
    var levels: [CGFloat] = []
    var showsCancel = false
    var showsUndo = false
    /// The round buttons, from left to right. They keep their places, so the bar never jumps.
    var left: [BarButton] = []
    var right: [BarButton] = []
    /// Nothing is being dictated: the buttons can be used.
    var isIdle = false
    /// The saved phrases are open; their button goes back to the keys.
    var showsPhrases = false
    /// There is text on the clipboard, and nothing is being dictated.
    var canPaste = false
}

protocol DictationBarDelegate: AnyObject {
    func barPressBegan()
    func barPressMoved(inside: Bool)
    /// `inside`: the finger lifted on the bar. Lifting away from it takes the press back.
    func barPressEnded(inside: Bool)
    func barCancelTapped()
    func barUndoTapped()
    func barButtonTapped(_ button: BarButton)
    /// A finger landed on one of the buttons.
    func barButtonPressed()
}

/// The strip above the keys: tap it to dictate and tap again to finish, or hold it while
/// speaking and let go; and read there what is happening.
/// A capsule of Liquid Glass, so it belongs to the keyboard's glass and gives under a finger
/// like the system's own controls.
final class DictationBar: UIView {
    weak var delegate: DictationBarDelegate?

    private let glass = UIVisualEffectView(effect: DictationBar.glass(tint: nil))
    private let icon = UIImageView()
    private let pressArea = UIView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let meter = UIView()
    private var meterBars: [UIView] = []
    private let label = UILabel()
    private let elapsed = UILabel()
    private let countdown = RollingNumberView()
    private let cancel = DictationBar.button("xmark")
    private let undo = DictationBar.button("arrow.uturn.backward")
    /// A circle of its own glass beside the bar.
    private struct Round {
        let kind: BarButton
        let glass = UIVisualEffectView(effect: DictationBar.glass(tint: nil))
        let button: UIButton

        @MainActor init(_ kind: BarButton) {
            self.kind = kind
            button = DictationBar.button(kind.symbol)
        }
    }
    private let rounds = BarButton.allCases.map { Round($0) }
    /// Smaller than the bar is tall; the space around a circle still takes its taps.
    private static let roundSize: CGFloat = 30
    private static let roundGap: CGFloat = 6
    private var content = BarContent()
    private var pressTouch: UITouch?

    /// The half of the bar a thumb last pressed. The bar arranges itself around it.
    private enum Side { case left, right }
    private var side = Side.right

    private static let sage = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.73, green: 0.84, blue: 0.62, alpha: 1)
            : UIColor(red: 0.15, green: 0.32, blue: 0.20, alpha: 1)
    }
    private static let barCount = 5
    private static let statusFont = UIFont.systemFont(ofSize: 16, weight: .medium)
    /// A status too long for one line goes on two small ones.
    private static let longStatusFont = UIFont.systemFont(ofSize: 12.5, weight: .medium)
    private static let transcriptFont = UIFont.systemFont(ofSize: 14)

    private static func glass(tint: UIColor?) -> UIGlassEffect {
        let effect = UIGlassEffect(style: .regular)
        effect.isInteractive = true
        effect.tintColor = tint
        return effect
    }

    private static func button(_ symbol: String) -> UIButton {
        var config = UIButton.Configuration.plain()
        config.image = UIImage(
            systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold))
        config.baseForegroundColor = .label
        config.contentInsets = .zero
        return UIButton(configuration: config)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        // iOS gives a keyboard no touches where it is fully transparent: this is for the
        // few points around the capsule.
        backgroundColor = UIColor(white: 0.5, alpha: 0.001)
        glass.cornerConfiguration = .capsule()
        addSubview(glass)
        let inside = glass.contentView

        icon.contentMode = .center
        inside.addSubview(icon)

        // What VoiceOver and the UI tests press; the bar itself takes the touch.
        pressArea.isUserInteractionEnabled = false
        pressArea.isAccessibilityElement = true
        pressArea.accessibilityTraits = .button
        pressArea.accessibilityIdentifier = "kbMic"
        inside.addSubview(pressArea)

        spinner.hidesWhenStopped = true
        inside.addSubview(spinner)

        meter.isUserInteractionEnabled = false
        for _ in 0..<Self.barCount {
            let bar = UIView()
            bar.backgroundColor = Self.sage
            bar.layer.cornerRadius = 1.5
            meter.addSubview(bar)
            meterBars.append(bar)
        }
        inside.addSubview(meter)

        label.lineBreakMode = .byTruncatingHead
        label.accessibilityIdentifier = "kbStatus"
        inside.addSubview(label)

        elapsed.font = .monospacedDigitSystemFont(ofSize: 14, weight: .medium)
        elapsed.textColor = .label
        elapsed.alpha = 0.6
        elapsed.accessibilityIdentifier = "kbElapsed"
        inside.addSubview(elapsed)

        // Plain digits in the glass.
        countdown.isHidden = true
        countdown.accessibilityIdentifier = "kbCountdown"
        inside.addSubview(countdown)

        cancel.accessibilityIdentifier = "kbCancel"
        cancel.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        inside.addSubview(cancel)

        undo.accessibilityIdentifier = "kbUndo"
        undo.addTarget(self, action: #selector(undoTapped), for: .touchUpInside)
        inside.addSubview(undo)

        for round in rounds {
            round.button.addTarget(self, action: #selector(roundTapped), for: .touchUpInside)
            round.glass.cornerConfiguration = .capsule()
            round.glass.contentView.addSubview(round.button)
            addSubview(round.glass)
        }
        for button in rounds.map(\.button) + [cancel, undo] {
            button.addTarget(self, action: #selector(buttonPressed), for: .touchDown)
        }

        render(content, force: true)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func render(_ new: BarContent, force: Bool = false) {
        guard new != content || force else { return }
        let old = content
        content = new

        if new.look != old.look || force {
            pressArea.accessibilityLabel = UIStrings.text("ui_dictate")
            cancel.accessibilityLabel = UIStrings.text("ui_cancel_dictation")
            undo.accessibilityLabel = UIStrings.text("ui_undo_dictation")
            let config = UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)
            let name = new.look == .off || new.look == .disabled ? "mic.slash.fill" : "mic.fill"
            icon.image = UIImage(systemName: name, withConfiguration: config)
            icon.tintColor = new.look == .ready ? Self.sage : .secondaryLabel
            icon.isHidden = new.look == .recording || new.look == .transcribing
            meter.isHidden = new.look != .recording
            if new.look == .transcribing { spinner.startAnimating() } else { spinner.stopAnimating() }
            let tint = new.look == .recording ? Self.sage.withAlphaComponent(0.22) : nil
            UIView.animate(withDuration: force ? 0 : 0.25) { self.glass.effect = Self.glass(tint: tint) }
        }
        if new.text != old.text || new.isTranscript != old.isTranscript || new.look != old.look || force {
            label.text = new.text
            label.font = new.isTranscript ? Self.transcriptFont : Self.statusFont
            label.textColor = new.isTranscript || new.look == .ready || new.look == .recording ? .label : .secondaryLabel
            label.accessibilityLabel = new.text
            setNeedsLayout()
        }
        if new.elapsed != old.elapsed || force {
            elapsed.text = new.elapsed
            if elapsed.isHidden != (new.elapsed == nil) {
                elapsed.isHidden = new.elapsed == nil
                setNeedsLayout()
            }
        }
        if new.countdown != old.countdown || force {
            // A number that appears is simply there; after that each second rolls in.
            countdown.set(new.countdown, animated: old.countdown != nil && !force)
            countdown.accessibilityLabel = new.countdown.map { UIStrings.text("ui_seconds_remaining") + " \($0)" }
            // Quiet until the last seconds.
            countdown.alpha = (new.countdown ?? 99) <= 3 ? 1 : 0.6
            if countdown.isHidden != (new.countdown == nil) {
                countdown.isHidden = new.countdown == nil
                setNeedsLayout()
            }
        }
        if new.levels != old.levels {
            // Glide from one reading to the next instead of jumping.
            UIView.animate(
                withDuration: 0.1, delay: 0, options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]
            ) { self.layoutMeter() }
        }
        if new.showsCancel != old.showsCancel || new.showsUndo != old.showsUndo || force {
            cancel.isHidden = !new.showsCancel
            undo.isHidden = !new.showsUndo || new.showsCancel
            setNeedsLayout()
        }
        if new.left != old.left || new.right != old.right || new.canPaste != old.canPaste
            || new.isIdle != old.isIdle || new.showsPhrases != old.showsPhrases || force
        {
            for round in rounds {
                round.glass.isHidden = !(new.left + new.right).contains(round.kind)
                render(round)
            }
            setNeedsLayout()
        }
    }

    private func render(_ round: Round) {
        let button = round.button
        var symbol = round.kind.symbol
        let label: String, id: String
        var enabled = content.isIdle
        switch round.kind {
        case .paste:
            (label, id) = (UIStrings.text("ui_paste"), "kbPaste")
            enabled = content.canPaste
        case .dictionary: (label, id) = (UIStrings.text("ui_add_to_dictionary"), "kbDictionary")
        case .phrases:
            id = "kbPhrases"
            if content.showsPhrases {
                (symbol, label) = ("keyboard", UIStrings.text("ui_keyboard"))
            } else {
                label = UIStrings.text("ui_saved_phrases")
            }
        }
        button.configuration?.image = UIImage(
            systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold))
        button.accessibilityLabel = label
        button.accessibilityIdentifier = id
        button.isEnabled = enabled
        button.alpha = enabled ? 1 : 0.35
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        var capsule = bounds.insetBy(dx: 6, dy: 0)
        func place(_ kind: BarButton, from edge: CGRectEdge) {
            guard let round = rounds.first(where: { $0.kind == kind }) else { return }
            let slot = capsule.divided(atDistance: Self.roundSize, from: edge).slice
            round.glass.frame = slot.insetBy(dx: 0, dy: (slot.height - Self.roundSize) / 2)
            round.button.frame = round.glass.bounds
            capsule = capsule.divided(atDistance: Self.roundSize + Self.roundGap, from: edge).remainder
        }
        for kind in content.left { place(kind, from: .minXEdge) }
        for kind in content.right.reversed() { place(kind, from: .maxXEdge) }
        glass.frame = capsule
        let area = glass.bounds
        let lead: CGFloat = 32
        let middle = area.height / 2
        func line(x: CGFloat, width: CGFloat) -> CGRect {
            CGRect(x: x, y: 0, width: width, height: area.height)
        }
        // Everything is placed as if the bar had been pressed on its right half, and turned
        // around if it was the left: the buttons sit by the thumb, and what there is to read
        // starts from the far end, where the thumb does not cover it.
        let mirrored = side == .left
        func placed(_ rect: CGRect) -> CGRect {
            mirrored ? CGRect(x: area.width - rect.maxX, y: rect.minY, width: rect.width, height: rect.height) : rect
        }

        var near = area.maxX - 6
        let button = placed(CGRect(x: near - 40, y: 0, width: 40, height: area.height))
        cancel.frame = button
        undo.frame = button
        // What the button at the thumb's end takes of the bar.
        let buttonWidth: CGFloat = cancel.isHidden && undo.isHidden ? 0 : 40
        let hasButton = buttonWidth > 0
        near -= buttonWidth

        let leadFrame: CGRect
        label.numberOfLines = 1
        if content.look == .recording {
            // Far end first: the seconds, the wave, then what was heard so far.
            var far: CGFloat = 12
            if !countdown.isHidden {
                let size = countdown.intrinsicContentSize
                countdown.frame = placed(
                    CGRect(x: 14, y: middle - size.height / 2, width: size.width, height: size.height))
                far = 14 + size.width
            } else if !elapsed.isHidden {
                elapsed.frame = placed(line(x: 14, width: 36))
                elapsed.textAlignment = mirrored ? .right : .left
                far = 14 + 36
            }
            leadFrame = placed(line(x: far, width: lead))
            label.frame = placed(line(x: far + lead + 2, width: max(near - far - lead - 6, 0)))
            label.textAlignment = mirrored ? .right : .left
        } else {
            // A status reads as a button's title: in the middle, clear of the button.
            let thumbEnd: CGFloat = hasButton ? 6 + buttonWidth : 12
            let farEnd: CGFloat = 12
            let low = mirrored ? thumbEnd : farEnd
            let high = area.maxX - (mirrored ? farEnd : thumbEnd)
            let room = high - low - lead
            label.font = Self.statusFont
            var width = ceil(
                label.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: area.height)).width)
            if width > room {
                // Too long for the line: two small lines.
                label.font = Self.longStatusFont
                label.numberOfLines = 2
                width = min(ceil(label.sizeThatFits(CGSize(width: room, height: area.height)).width), room)
            }
            let x = min(max((area.width - lead - width) / 2, low), high - lead - width)
            leadFrame = line(x: x, width: lead)
            label.frame = line(x: x + lead, width: width)
            label.textAlignment = .left
        }
        icon.frame = leadFrame
        pressArea.frame = leadFrame
        spinner.center = CGPoint(x: leadFrame.midX, y: leadFrame.midY)
        meter.frame = leadFrame
        layoutMeter()
    }

    private func layoutMeter() {
        let width: CGFloat = 3, gap: CGFloat = 2.5
        let total = CGFloat(Self.barCount) * width + CGFloat(Self.barCount - 1) * gap
        let start = (meter.bounds.width - total) / 2
        let levels = content.levels.suffix(Self.barCount)
        for (index, bar) in meterBars.enumerated() {
            let level = index < levels.count ? levels[levels.startIndex + index] : 0
            let height = 4 + min(max(level, 0), 1) * (meter.bounds.height - 16)
            bar.frame = CGRect(
                x: start + CGFloat(index) * (width + gap), y: (meter.bounds.height - height) / 2, width: width,
                height: height)
        }
    }

    @objc private func cancelTapped() { delegate?.barCancelTapped() }
    @objc private func undoTapped() { delegate?.barUndoTapped() }
    @objc private func buttonPressed() { delegate?.barButtonPressed() }
    @objc private func roundTapped(_ sender: UIButton) {
        guard let round = rounds.first(where: { $0.button === sender }) else { return }
        delegate?.barButtonTapped(round.kind)
    }

    /// The round button whose place this is: its circle and half the gap around it, the
    /// bar's full height.
    private func round(at point: CGPoint) -> Round? {
        rounds.first { round in
            !round.glass.isHidden && bounds.contains(point)
                && abs(point.x - round.glass.frame.midX) <= (Self.roundSize + Self.roundGap) / 2
        }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if let round = round(at: point), round.button.isEnabled, isUserInteractionEnabled, !isHidden { return round.button }
        return super.hitTest(point, with: event)
    }

    // MARK: - Tap or hold

    /// Lifting within this distance of the bar still counts as on it: a thumb drifts.
    private func isInside(_ touch: UITouch) -> Bool {
        bounds.insetBy(dx: -20, dy: -28).contains(touch.location(in: self))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard pressTouch == nil, let touch = touches.first else { return }
        // The round buttons' places are never the bar's, not even while they are dimmed.
        guard round(at: touch.location(in: self)) == nil else { return }
        pressTouch = touch
        side = touch.location(in: self).x < glass.frame.midX ? .left : .right
        setNeedsLayout()
        delegate?.barPressBegan()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = pressTouch, touches.contains(touch) else { return }
        delegate?.barPressMoved(inside: isInside(touch))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = pressTouch, touches.contains(touch) else { return }
        pressTouch = nil
        delegate?.barPressEnded(inside: isInside(touch))
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = pressTouch, touches.contains(touch) else { return }
        // The system took the touch (a notification pulled down, say): that is no reason to
        // throw away what was said.
        pressTouch = nil
        delegate?.barPressEnded(inside: true)
    }
}

/// A number whose digits roll down into place when it changes, like the reels of a slot
/// machine: the old digit drops out at the bottom as the new one falls in from the top.
/// Only the digits that changed move.
final class RollingNumberView: UIView {
    private static let font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
    private static let digitSize: CGSize = {
        let size = ("0" as NSString).size(withAttributes: [.font: font])
        return CGSize(width: ceil(size.width), height: ceil(size.height))
    }()
    private static let places = 2

    /// One window per place, each showing its digit.
    private let reels: [UIView]
    private var shown: [UILabel?]
    private var digits: [Character]

    override init(frame: CGRect) {
        reels = (0..<Self.places).map { _ in UIView() }
        shown = Array(repeating: nil, count: Self.places)
        digits = Array(repeating: " ", count: Self.places)
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = .staticText
        for (index, reel) in reels.enumerated() {
            reel.clipsToBounds = true
            reel.frame = CGRect(
                x: CGFloat(index) * Self.digitSize.width, y: 0, width: Self.digitSize.width,
                height: Self.digitSize.height)
            addSubview(reel)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: CGSize {
        CGSize(width: Self.digitSize.width * CGFloat(Self.places), height: Self.digitSize.height)
    }

    func set(_ value: Int?, animated: Bool) {
        let text = value.map { String(min(max($0, 0), 99)) } ?? ""
        let new = Array(String(repeating: " ", count: Self.places - text.count) + text)
        for place in 0..<Self.places where new[place] != digits[place] {
            roll(place, to: new[place], animated: animated && !UIAccessibility.isReduceMotionEnabled)
        }
        digits = new
    }

    private func roll(_ place: Int, to digit: Character, animated: Bool) {
        let reel = reels[place]
        let old = shown[place]
        let label = UILabel(frame: reel.bounds)
        label.font = Self.font
        label.textColor = .label
        label.textAlignment = .center
        label.text = String(digit)
        reel.addSubview(label)
        shown[place] = label
        guard animated else {
            old?.removeFromSuperview()
            return
        }
        let drop = reel.bounds.height
        label.transform = CGAffineTransform(translationX: 0, y: -drop)
        // A little bounce as the digit lands.
        UIView.animate(
            withDuration: 0.45, delay: 0, usingSpringWithDamping: 0.62, initialSpringVelocity: 0.4,
            options: [.allowUserInteraction]
        ) {
            label.transform = .identity
        }
        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseIn, .allowUserInteraction]) {
            old?.transform = CGAffineTransform(translationX: 0, y: drop)
            old?.alpha = 0
        } completion: { _ in
            old?.removeFromSuperview()
        }
    }
}
