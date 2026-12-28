import Foundation

/// What a round button beside the dictation bar does.
enum BarButton: String, CaseIterable {
    case dictionary, phrases, paste

    var symbol: String {
        switch self {
        case .dictionary: "character.book.closed"
        case .phrases: "text.quote"
        case .paste: "doc.on.clipboard"
        }
    }
}

/// Where a round button is: on one side of the bar, or not shown.
enum BarSide: String, CaseIterable {
    case left, right, off
}

/// One round button and its place. In a list of them, the buttons of a side stand from left
/// to right in the list's order.
struct BarPlacement: Equatable, Identifiable {
    let button: BarButton
    var side: BarSide

    var id: BarButton { button }
    var stored: String { "\(button.rawValue):\(side.rawValue)" }

    static let standard = [
        BarPlacement(button: .dictionary, side: .left), BarPlacement(button: .phrases, side: .off),
        BarPlacement(button: .paste, side: .right),
    ]

    /// Every button once: as stored, then the ones it does not name, not shown.
    static func list(stored: [String]?) -> [BarPlacement] {
        guard let stored else { return standard }
        var list = [BarPlacement]()
        for item in stored {
            let parts = item.split(separator: ":").map(String.init)
            guard parts.count == 2, let button = BarButton(rawValue: parts[0]), let side = BarSide(rawValue: parts[1]),
                !list.contains(where: { $0.button == button })
            else { continue }
            list.append(BarPlacement(button: button, side: side))
        }
        return list + BarButton.allCases.filter { button in !list.contains { $0.button == button } }
            .map { BarPlacement(button: $0, side: .off) }
    }
}

extension [BarPlacement] {
    func on(_ side: BarSide) -> [BarButton] { filter { $0.side == side }.map(\.button) }
}
