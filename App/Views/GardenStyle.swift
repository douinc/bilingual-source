import SwiftUI

extension Color {
    static let forest = Color(red: 0.12, green: 0.32, blue: 0.26)
    static let botanical = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.69, green: 0.86, blue: 0.76, alpha: 1)
            : UIColor(Color.forest)
    })
    static let gardenBackground = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.06, green: 0.09, blue: 0.08, alpha: 1)
            : UIColor(red: 0.946, green: 0.96, blue: 0.94, alpha: 1)
    })
}

extension View {
    func gardenList() -> some View {
        scrollContentBackground(.hidden)
            .background(Color.gardenBackground)
    }

    func gardenPanel(radius: CGFloat = 22) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(Color(uiColor: .secondarySystemGroupedBackground))
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.botanical.opacity(0.14)))
            .shadow(color: .forest.opacity(0.05), radius: 8, y: 3)
    }
}

struct Meadow: View {
    var showFerns = true
    var showFlowers = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Image("Hills").resizable().scaledToFit()
            if showFerns {
                Image("Ferns").resizable().scaledToFit().transition(growth)
            }
            if showFlowers {
                Image("Flowers").resizable().scaledToFit().transition(growth)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private var growth: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity)
    }
}
