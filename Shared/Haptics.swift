import UIKit

/// How strongly keys and buttons tap back.
enum HapticStrength: String, CaseIterable {
    case off, light, medium, strong
}

/// The taps of the keyboard, and of the setting that lets the user feel them.
@MainActor
final class Haptics {
    var strength: HapticStrength {
        didSet { if strength != oldValue { impact = Self.generator(strength) } }
    }
    private var impact: UIImpactFeedbackGenerator
    private let selection = UISelectionFeedbackGenerator()

    init(_ strength: HapticStrength = .medium) {
        self.strength = strength
        impact = Self.generator(strength)
    }

    private static func generator(_ strength: HapticStrength) -> UIImpactFeedbackGenerator {
        UIImpactFeedbackGenerator(style: strength == .strong ? .medium : .light)
    }

    func prepare() {
        if strength != .off { impact.prepare() }
    }

    func tap() {
        let intensity: CGFloat
        switch strength {
        case .off: return
        case .light: intensity = 0.4
        case .medium: intensity = 0.7
        case .strong: intensity = 1
        }
        impact.impactOccurred(intensity: intensity)
        impact.prepare()
    }

    func selectionChanged() {
        if strength != .off { selection.selectionChanged() }
    }
}
