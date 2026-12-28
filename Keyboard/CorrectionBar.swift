import UIKit

/// The few characters being typed in the keyboard's own bar. The typist writes to it as to
/// any text field, so Hangul, capitals and the cursor work the same.
@MainActor
final class DraftProxy: NSObject, UITextDocumentProxy {
    private var before = ""
    private var after = ""
    var onChange: (() -> Void)?

    var text: String { before + after }
    /// The text with the cursor drawn in it.
    var parts: (before: String, after: String) { (before, after) }

    var documentContextBeforeInput: String? { before }
    var documentContextAfterInput: String? { after }
    var selectedText: String? { nil }
    var documentInputMode: UITextInputMode? { nil }
    let documentIdentifier = UUID()
    var hasText: Bool { !text.isEmpty }
    // Names decide their own capitals.
    var autocapitalizationType = UITextAutocapitalizationType.none

    func adjustTextPosition(byCharacterOffset offset: Int) {
        let all = text
        let place = min(max(before.count + offset, 0), all.count)
        before = String(all.prefix(place))
        after = String(all.dropFirst(place))
        onChange?()
    }

    func insertText(_ new: String) {
        guard text.count + new.count <= 80 else { return }
        before += new
        onChange?()
    }

    func deleteBackward() {
        guard !before.isEmpty else { return }
        before.removeLast()
        onChange?()
    }

    func setMarkedText(_ markedText: String, selectedRange: NSRange) {}
    func unmarkText() {}
}

/// Takes the dictation bar's place while a misheard word is corrected: the word as heard, the
/// spelling being typed, and buttons to save or leave.
final class CorrectionBar: UIView {
    var onSave: (() -> Void)?
    var onCancel: (() -> Void)?
    /// A finger landed on one of the buttons.
    var onPress: (() -> Void)?

    private let glass = UIVisualEffectView(effect: UIGlassEffect(style: .regular))
    private let label = UILabel()
    private let cancel = CorrectionBar.button("xmark", id: "kbFixCancel")
    private let save = CorrectionBar.button("checkmark", id: "kbFixSave")

    private static func button(_ symbol: String, id: String) -> UIButton {
        var config = UIButton.Configuration.plain()
        config.image = UIImage(
            systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold))
        config.baseForegroundColor = .label
        config.contentInsets = .zero
        let button = UIButton(configuration: config)
        button.accessibilityIdentifier = id
        return button
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(white: 0.5, alpha: 0.001)
        glass.cornerConfiguration = .capsule()
        addSubview(glass)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        label.lineBreakMode = .byTruncatingHead
        label.accessibilityIdentifier = "kbFix"
        cancel.addAction(UIAction { [weak self] _ in self?.onCancel?() }, for: .touchUpInside)
        save.addAction(UIAction { [weak self] _ in self?.onSave?() }, for: .touchUpInside)
        for button in [cancel, save] {
            button.addAction(UIAction { [weak self] _ in self?.onPress?() }, for: .touchDown)
        }
        for view in [label, cancel, save] { glass.contentView.addSubview(view) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func render(heard: String, draft: DraftProxy) {
        cancel.accessibilityLabel = UIStrings.text("ui_cancel")
        save.accessibilityLabel = UIStrings.text("ui_save")
        save.isEnabled = !draft.text.trimmingCharacters(in: .whitespaces).isEmpty
        let font = UIFont.systemFont(ofSize: 16, weight: .medium)
        let line = NSMutableAttributedString(
            string: heard + "  →  ", attributes: [.font: font, .foregroundColor: UIColor.secondaryLabel])
        func add(_ text: String, _ color: UIColor) {
            line.append(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color]))
        }
        add(draft.parts.before, .label)
        add("|", .tintColor)
        add(draft.parts.after, .label)
        if !draft.hasText { add(" " + UIStrings.text("ui_correct_spelling"), .tertiaryLabel) }
        label.attributedText = line
        label.accessibilityLabel = "\(heard) → \(draft.text)"
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        glass.frame = bounds.insetBy(dx: 6, dy: 0)
        let area = glass.bounds
        cancel.frame = CGRect(x: 2, y: 0, width: 44, height: area.height)
        save.frame = CGRect(x: area.width - 46, y: 0, width: 44, height: area.height)
        label.frame = CGRect(x: 48, y: 0, width: max(area.width - 96, 0), height: area.height)
    }
}

/// The user's saved phrases in the keys' place. A tap writes one.
final class PhrasesPanel: UIView, UITableViewDataSource, UITableViewDelegate {
    var onPick: ((String) -> Void)?
    var phrases: [String] = [] {
        didSet {
            table.reloadData()
            empty.text = UIStrings.text("ui_phrases_empty")
            empty.isHidden = !phrases.isEmpty
        }
    }

    private let table = UITableView(frame: .zero, style: .plain)
    private let empty = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(white: 0.5, alpha: 0.001)
        table.backgroundColor = .clear
        table.dataSource = self
        table.delegate = self
        table.register(UITableViewCell.self, forCellReuseIdentifier: "phrase")
        table.accessibilityIdentifier = "kbPhraseList"
        addSubview(table)
        empty.numberOfLines = 0
        empty.textAlignment = .center
        empty.textColor = .secondaryLabel
        empty.font = .systemFont(ofSize: 15)
        empty.accessibilityIdentifier = "kbPhrasesEmpty"
        addSubview(empty)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        table.frame = bounds
        empty.frame = bounds.insetBy(dx: 32, dy: 0)
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { phrases.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "phrase", for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.text = phrases[indexPath.row]
        content.textProperties.numberOfLines = 2
        cell.contentConfiguration = content
        cell.backgroundColor = .clear
        cell.accessibilityIdentifier = "kbPhrase-\(indexPath.row)"
        cell.accessibilityTraits = .button
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        onPick?(phrases[indexPath.row])
    }
}
