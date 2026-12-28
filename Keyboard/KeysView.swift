import UIKit

enum KeyPalette {
    static let letter = UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.26) : .white
    }
    static let special = UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.12) : UIColor(white: 0.5, alpha: 0.28)
    }
    static let pressed = UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.4) : UIColor(white: 0.5, alpha: 0.12)
    }
    static let popup = UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 0.42, alpha: 1) : .white
    }
}

enum KeyEvent: Equatable {
    /// A finger landed on a key: the moment for the click and the haptic.
    case down(KeyAction)
    /// The key was typed.
    case commit(KeyAction)
    /// Delete is being held; the count starts at 1.
    case deleteRepeat(Int)
    /// The finger moved to another of a held key's letters.
    case alternateChanged
    case trackpadBegan
    case trackpadMoved(Int, rows: Int)
    case trackpadEnded
}

protocol KeysViewDelegate: AnyObject {
    func keysView(_ view: KeysView, did event: KeyEvent)
}

/// One key as it is drawn. It takes no touches; `KeysView` routes them.
final class KeyCapView: UIView {
    let key: Key
    private let label = UILabel()
    private let icon = UIImageView()
    var activate: (() -> Void)?

    init(key: Key, metrics: KeyMetrics) {
        self.key = key
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        layer.cornerRadius = metrics.keyHeight < 30 ? 6 : 8
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.22
        layer.shadowRadius = 0
        layer.shadowOffset = CGSize(width: 0, height: 1)
        backgroundColor = restingColor

        let compact = metrics.keyHeight < 30
        if let symbol = key.symbol {
            let size: CGFloat = compact ? 15 : 18
            icon.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: .regular))
            icon.tintColor = .label
            icon.contentMode = .center
            addSubview(icon)
        } else {
            label.text = key.label
            label.textAlignment = .center
            label.textColor = .label
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.6
            label.font = Self.font(for: key, compact: compact)
            if key.action == .space { label.textColor = .secondaryLabel }
            addSubview(label)
        }

        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
        accessibilityLabel = key.label
        accessibilityIdentifier = "key." + Self.name(of: key.action)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    static func name(of action: KeyAction) -> String {
        switch action {
        case let .character(text): return text
        case .shift: return "shift"
        case .delete: return "delete"
        case .space: return "space"
        case .enter: return "return"
        case .language: return "language"
        case .globe: return "globe"
        case .page(.letters): return "letters"
        case .page(.numbers): return "numbers"
        case .page(.symbols): return "symbols"
        }
    }

    private static func font(for key: Key, compact: Bool) -> UIFont {
        let scale: CGFloat = compact ? 0.85 : 1
        guard key.isCharacter else { return .systemFont(ofSize: 16 * scale) }
        let text = key.label
        if text.unicodeScalars.allSatisfy({ $0.properties.isLowercase }) { return .systemFont(ofSize: 25 * scale) }
        return .systemFont(ofSize: 22 * scale)
    }

    private var restingColor: UIColor {
        if key.isCharacter || key.action == .space { return KeyPalette.letter }
        // A shift that is on looks like a letter key, as on Apple's keyboard.
        if key.action == .shift, key.symbol != "shift" { return KeyPalette.letter }
        return KeyPalette.special
    }

    var isPressed = false {
        didSet {
            guard isPressed != oldValue else { return }
            backgroundColor = isPressed ? (key.isCharacter ? restingColor : KeyPalette.pressed) : restingColor
            if key.action == .space, isPressed { backgroundColor = KeyPalette.pressed }
        }
    }

    var contentAlpha: CGFloat = 1 {
        didSet {
            label.alpha = contentAlpha
            icon.alpha = contentAlpha
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds.insetBy(dx: 2, dy: 0)
        // Lower-case Latin letters sit a little low in their line.
        if key.isCharacter, key.label.unicodeScalars.allSatisfy({ $0.properties.isLowercase }) {
            label.frame.origin.y = -2.5
        }
        icon.frame = bounds
    }

    override func accessibilityActivate() -> Bool {
        activate?()
        return true
    }
}

/// The bubble that shows the letter under the finger.
private final class KeyPopupView: UIView {
    private let label = UILabel()

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = KeyPalette.popup
        layer.cornerRadius = 10
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 4
        layer.shadowOffset = CGSize(width: 0, height: 1)
        label.textAlignment = .center
        label.textColor = .label
        label.font = .systemFont(ofSize: 34)
        addSubview(label)
        isHidden = true
        accessibilityElementsHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// `top`: the highest it may reach. iOS cuts off what a keyboard draws above its view,
    /// so over the first row the bubble comes down over the key instead.
    func show(_ text: String, over keyFrame: CGRect, in bounds: CGRect, top: CGFloat) {
        label.text = text
        let width = max(keyFrame.width + 16, 48)
        var frame = CGRect(x: keyFrame.midX - width / 2, y: keyFrame.minY - 54, width: width, height: 50)
        frame.origin.x = min(max(frame.origin.x, 2), bounds.width - width - 2)
        frame.origin.y = max(frame.origin.y, top)
        self.frame = frame
        label.frame = self.bounds
        isHidden = false
    }
}

/// The row of letters a held key offers; sliding along it picks one.
private final class AlternatesView: UIView {
    private var cells: [UILabel] = []
    /// The letters as they are laid out, left to right.
    private(set) var letters: [String] = []
    private(set) var selected = 0
    private let cellHeight: CGFloat = 46

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = KeyPalette.popup
        layer.cornerRadius = 10
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 4
        layer.shadowOffset = CGSize(width: 0, height: 1)
        isHidden = true
        accessibilityElementsHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    var selectedLetter: String { letters[selected] }

    /// Shows `alternates` above the key, the first of them over the key itself.
    func show(_ alternates: [String], over keyFrame: CGRect, in bounds: CGRect, top: CGFloat) {
        cells.forEach { $0.removeFromSuperview() }
        let cellWidth = max(keyFrame.width, 34)
        let width = cellWidth * CGFloat(alternates.count)
        // Towards the side with more room.
        let rightwards = keyFrame.midX < bounds.midX
        letters = rightwards ? alternates : alternates.reversed()
        var x = rightwards ? keyFrame.midX - cellWidth / 2 : keyFrame.midX + cellWidth / 2 - width
        x = min(max(x, 2), bounds.width - width - 2)
        frame = CGRect(x: x, y: max(keyFrame.minY - cellHeight - 10, top), width: width, height: cellHeight + 6)
        cells = letters.enumerated().map { index, letter in
            let cell = UILabel(frame: CGRect(x: CGFloat(index) * cellWidth + 2, y: 3, width: cellWidth - 4, height: cellHeight))
            cell.text = letter
            cell.textAlignment = .center
            cell.font = .systemFont(ofSize: 24)
            cell.layer.cornerRadius = 7
            cell.layer.cornerCurve = .continuous
            cell.layer.masksToBounds = true
            addSubview(cell)
            return cell
        }
        selected = -1
        _ = select(at: keyFrame.midX)
        isHidden = false
    }

    /// Picks the letter above `x` (in the keys' coordinates). Returns whether it changed.
    func select(at x: CGFloat) -> Bool {
        guard !cells.isEmpty else { return false }
        let cellWidth = bounds.width / CGFloat(cells.count)
        let index = min(max(Int((x - frame.minX) / cellWidth), 0), cells.count - 1)
        guard index != selected else { return false }
        selected = index
        for (offset, cell) in cells.enumerated() {
            cell.backgroundColor = offset == index ? .systemBlue : .clear
            cell.textColor = offset == index ? .white : .label
        }
        return true
    }
}

/// The four rows of keys. It draws them and decides what every touch means.
final class KeysView: UIView {
    weak var delegate: KeysViewDelegate?

    private(set) var metrics = KeyMetrics.forKeyboard(width: 390, landscape: false)
    private var rows: [KeyRow] = []
    private var caps: [KeyCapView] = []
    /// The index range of each row in `caps`.
    private var rowRanges: [Range<Int>] = []
    private let popup = KeyPopupView()
    /// How much of the keyboard's view lies above the keys: as far up as a bubble can show.
    var roomAbove: CGFloat = 0
    private let alternates = AlternatesView()
    /// The finger whose key is showing its other letters.
    private var alternatesTouch: UITouch?
    private var alternatesTimer: Timer?
    /// The finger the timer is running for.
    private weak var alternatesPending: UITouch?
    static let alternatesDelay: TimeInterval = 0.4
    private var laidOutWidth: CGFloat = 0

    private struct Tracked {
        let touch: UITouch
        var cap: KeyCapView
        /// Already typed, by a later finger landing: lifting this one types nothing.
        var done = false
    }
    /// Fingers on keys, in the order they landed.
    private var tracked: [Tracked] = []

    private var trackpad = TrackpadGesture()
    private var holdTimer: Timer?
    private var deleteTimer: Timer?
    private var deleteCount = 0
    private var popupHide: DispatchWorkItem?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        // iOS sends no touches to fully transparent pixels: the gaps between keys count too.
        backgroundColor = UIColor(white: 0.5, alpha: 0.001)
        addSubview(popup)
        addSubview(alternates)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func show(_ rows: [KeyRow], metrics: KeyMetrics) {
        guard rows != self.rows || metrics != self.metrics else { return }
        // Keys that keep their place keep their finger: rebuilding under a held shift or a
        // rolling letter would drop it.
        let held = tracked.map { $0.cap.key }
        self.rows = rows
        self.metrics = metrics
        caps.forEach { $0.removeFromSuperview() }
        caps = []
        rowRanges = []
        for row in rows {
            let start = caps.count
            for key in row.leading + row.center + row.trailing {
                let cap = KeyCapView(key: key, metrics: metrics)
                cap.activate = { [weak self] in
                    guard let self else { return }
                    self.delegate?.keysView(self, did: .commit(key.action))
                }
                insertSubview(cap, belowSubview: popup)
                caps.append(cap)
            }
            rowRanges.append(start..<caps.count)
        }
        accessibilityElements = caps
        laidOutWidth = 0
        setNeedsLayout()
        layoutIfNeeded()
        // Match the fingers that are down to the new keys by what they do.
        tracked = tracked.enumerated().compactMap { index, item in
            guard let cap = caps.first(where: { $0.key.action == held[index].action }) else { return nil }
            var item = item
            item.cap = cap
            if !cap.key.isCharacter { cap.isPressed = true }
            return item
        }
        if !tracked.contains(where: { $0.cap.key.isCharacter && !$0.done }) { popup.isHidden = true }
        if let touch = alternatesTouch, !tracked.contains(where: { $0.touch === touch }) { endAlternates() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width != laidOutWidth, bounds.width > 0 else { return }
        laidOutWidth = bounds.width
        let gap = metrics.keyGap
        let inner = bounds.width - 2 * metrics.side
        // Ten letters across, or eleven where a language has a row that long.
        let columns = CGFloat(max(rows.map { $0.leading.isEmpty ? $0.center.count : 0 }.max() ?? 10, 10))
        let unit = (inner - (columns - 1) * gap) / columns
        func width(_ key: Key) -> CGFloat { key.units * unit + (key.units - 1) * gap }

        for (index, row) in rows.enumerated() {
            let y = CGFloat(index) * (metrics.keyHeight + metrics.rowGap)
            let views = Array(caps[rowRanges[index]])
            var next = 0
            var left = metrics.side
            for key in row.leading {
                views[next].frame = CGRect(x: left, y: y, width: width(key), height: metrics.keyHeight)
                left += width(key) + gap
                next += 1
            }
            let centerStart = next
            next += row.center.count
            var right = bounds.width - metrics.side
            for (offset, key) in row.trailing.reversed().enumerated() {
                right -= width(key)
                views[views.count - 1 - offset].frame = CGRect(x: right, y: y, width: width(key), height: metrics.keyHeight)
                right -= gap
            }
            if let fill = row.center.first, fill.fills {
                views[centerStart].frame = CGRect(x: left, y: y, width: right - left, height: metrics.keyHeight)
                continue
            }
            let total = row.center.reduce(0) { $0 + width($1) } + CGFloat(row.center.count - 1) * gap
            var x = (bounds.width - total) / 2
            for (offset, key) in row.center.enumerated() {
                views[centerStart + offset].frame = CGRect(x: x, y: y, width: width(key), height: metrics.keyHeight)
                x += width(key) + gap
            }
        }
    }

    /// The key a point belongs to: the nearest one in the row the point is in, so the gaps
    /// between keys and the room beside a short row type too.
    private func cap(at point: CGPoint) -> KeyCapView? {
        guard !rowRanges.isEmpty else { return nil }
        let pitch = metrics.keyHeight + metrics.rowGap
        let row = min(max(Int((point.y + metrics.rowGap / 2) / pitch), 0), rowRanges.count - 1)
        var best: KeyCapView?
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for cap in caps[rowRanges[row]] {
            let distance = max(cap.frame.minX - point.x, point.x - cap.frame.maxX, 0)
            if distance < bestDistance {
                bestDistance = distance
                best = cap
            }
        }
        return best
    }

    private func send(_ event: KeyEvent) {
        delegate?.keysView(self, did: event)
    }

    // MARK: - Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            // A second finger lands while the first is still down: the first key is typed
            // now, so fast typing keeps its order.
            for index in tracked.indices where !tracked[index].done {
                let key = tracked[index].cap.key
                if key.isCharacter {
                    tracked[index].done = true
                    send(.commit(typedAction(for: tracked[index])))
                } else if key.action == .space, !trackpad.isTracking {
                    tracked[index].done = true
                    holdTimer?.invalidate()
                    _ = trackpad.ended()
                    tracked[index].cap.isPressed = false
                    send(.commit(.space))
                }
            }
            hidePopup()
            endAlternates()
            guard !trackpad.isTracking, let cap = cap(at: touch.location(in: self)) else { continue }
            // `show` may replace the keys while this event is handled (shift does).
            let key = cap.key
            tracked.append(Tracked(touch: touch, cap: cap))
            send(.down(key.action))
            switch key.action {
            case .character:
                showPopup(for: cap)
                startAlternatesTimer(for: touch)
            case .delete:
                cap.isPressed = true
                send(.commit(.delete))
                startDeleteRepeat()
            case .shift:
                send(.commit(.shift))
            case .space:
                cap.isPressed = true
                trackpad.began(at: touch.location(in: self), time: touch.timestamp)
                startHoldTimer()
            default:
                cap.isPressed = true
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let index = tracked.firstIndex(where: { $0.touch === touch }), !tracked[index].done else { continue }
            let point = touch.location(in: self)
            let key = tracked[index].cap.key
            if touch === alternatesTouch {
                if alternates.select(at: point.x) { send(.alternateChanged) }
            } else if key.action == .space {
                if case let .move(steps, rows) = trackpad.moved(to: point, time: touch.timestamp) {
                    send(.trackpadMoved(steps, rows: rows))
                }
            } else if key.isCharacter, let under = cap(at: point), under !== tracked[index].cap, under.key.isCharacter {
                // The finger slid to a neighbour before lifting: that is the key meant.
                tracked[index].cap = under
                showPopup(for: under)
                startAlternatesTimer(for: touch)
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let index = tracked.firstIndex(where: { $0.touch === touch }) else { continue }
            let item = tracked.remove(at: index)
            let key = item.cap.key
            item.cap.isPressed = false
            switch key.action {
            case .character:
                if !item.done { send(.commit(typedAction(for: item))) }
                if touch === alternatesTouch || touch === alternatesPending { endAlternates() }
                hidePopup(after: 0.05)
            case .delete:
                stopDeleteRepeat()
            case .shift:
                break
            case .space:
                guard !item.done else { break }
                holdTimer?.invalidate()
                switch trackpad.ended() {
                case .typeSpace: send(.commit(.space))
                case .ended: endTrackpad()
                default: break
                }
            default:
                // Lifting somewhere else takes the press back.
                if cap(at: touch.location(in: self))?.key.action == key.action { send(.commit(key.action)) }
            }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let index = tracked.firstIndex(where: { $0.touch === touch }) else { continue }
            let item = tracked.remove(at: index)
            item.cap.isPressed = false
            if item.cap.key.action == .delete { stopDeleteRepeat() }
            if touch === alternatesTouch { endAlternates() }
            if item.cap.key.action == .space {
                holdTimer?.invalidate()
                if trackpad.cancelled() == .ended { endTrackpad() }
            }
        }
        hidePopup()
    }

    /// Lets go of everything, for when the keyboard goes away under a finger.
    func reset() {
        tracked.forEach { $0.cap.isPressed = false }
        tracked = []
        stopDeleteRepeat()
        holdTimer?.invalidate()
        if trackpad.cancelled() == .ended { endTrackpad() }
        hidePopup()
        endAlternates()
    }

    // MARK: - Popup

    private func showPopup(for cap: KeyCapView) {
        popupHide?.cancel()
        popup.show(cap.key.label, over: cap.frame, in: bounds, top: 2 - roomAbove)
    }

    private func hidePopup(after delay: TimeInterval = 0) {
        popupHide?.cancel()
        guard delay > 0 else {
            popup.isHidden = true
            return
        }
        let work = DispatchWorkItem { [weak self] in self?.popup.isHidden = true }
        popupHide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: - Held letters

    /// What lifting this finger types: its key, or the letter picked from the key's others.
    private func typedAction(for item: Tracked) -> KeyAction {
        if item.touch === alternatesTouch, !alternates.isHidden { return .character(alternates.selectedLetter) }
        return item.cap.key.action
    }

    private func startAlternatesTimer(for touch: UITouch) {
        alternatesTimer?.invalidate()
        alternatesTimer = nil
        alternatesPending = nil
        guard let item = tracked.first(where: { $0.touch === touch }), !item.cap.key.alternates.isEmpty else { return }
        alternatesPending = touch
        let timer = Timer(timeInterval: Self.alternatesDelay, repeats: false) { [weak self, weak touch] _ in
            MainActor.assumeIsolated {
                guard let self, let touch,
                    let item = self.tracked.first(where: { $0.touch === touch }), !item.done,
                    !item.cap.key.alternates.isEmpty
                else { return }
                self.hidePopup()
                self.alternatesPending = nil
                self.alternatesTouch = touch
                self.alternates.show(
                    item.cap.key.alternates, over: item.cap.frame, in: self.bounds, top: 2 - self.roomAbove)
                self.send(.alternateChanged)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        alternatesTimer = timer
    }

    private func endAlternates() {
        alternatesTimer?.invalidate()
        alternatesTimer = nil
        alternatesPending = nil
        alternatesTouch = nil
        alternates.isHidden = true
    }

    // MARK: - Space bar

    private func startHoldTimer() {
        holdTimer?.invalidate()
        let timer = Timer(timeInterval: TrackpadGesture.holdThreshold, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.trackpad.holdTimerFired(time: ProcessInfo.processInfo.systemUptime) == .began {
                    self.setTrackpadLook(true)
                    self.send(.trackpadBegan)
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        holdTimer = timer
    }

    private func endTrackpad() {
        setTrackpadLook(false)
        send(.trackpadEnded)
    }

    private func setTrackpadLook(_ on: Bool) {
        UIView.animate(withDuration: 0.15) {
            self.caps.forEach { $0.contentAlpha = on ? 0 : 1 }
        }
    }

    // MARK: - Delete

    private func startDeleteRepeat() {
        stopDeleteRepeat()
        scheduleDelete(after: 0.4)
    }

    private func scheduleDelete(after delay: TimeInterval) {
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.deleteCount += 1
                self.send(.deleteRepeat(self.deleteCount))
                // Faster the longer it is held.
                let next: TimeInterval = self.deleteCount < 6 ? 0.09 : self.deleteCount < 18 ? 0.06 : self.deleteCount < 24 ? 0.04 : 0.18
                self.scheduleDelete(after: next)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        deleteTimer = timer
    }

    private func stopDeleteRepeat() {
        deleteTimer?.invalidate()
        deleteTimer = nil
        deleteCount = 0
    }
}
