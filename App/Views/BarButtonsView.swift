import SwiftUI

/// The round buttons beside the keyboard's dictation bar: which side each is on, and their order.
struct BarButtonsView: View {
    @State private var buttons = SharedSettings.barButtons

    var body: some View {
        List {
            Section {
                preview
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
            Section {
                ForEach($buttons) { $item in
                    HStack(spacing: 12) {
                        Image(systemName: item.button.symbol)
                            .foregroundStyle(Color.botanical)
                            .frame(width: 26)
                        Picker(item.button.title, selection: $item.side) {
                            Text(UIStrings.text("ui_left")).tag(BarSide.left)
                            Text(UIStrings.text("ui_right")).tag(BarSide.right)
                            Text(UIStrings.text("ui_off")).tag(BarSide.off)
                        }
                        .accessibilityIdentifier("barButton-\(item.button.rawValue)")
                    }
                }
                .onMove { buttons.move(fromOffsets: $0, toOffset: $1) }
            } footer: {
                Text(UIStrings.text("ui_bar_buttons_order") + "\n\n" + UIStrings.text("ui_bar_buttons_help"))
            }
        }
        // The handles for the order are always there.
        .environment(\.editMode, .constant(.active))
        .gardenList()
        .navigationTitle(UIStrings.text("ui_bar_buttons"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: buttons) { _, value in SharedSettings.barButtons = value }
    }

    /// The row above the keys as it will look.
    private var preview: some View {
        HStack(spacing: 6) {
            circles(.left)
            Label(UIStrings.text("ui_dictate"), systemImage: "mic.fill")
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: .capsule)
            circles(.right)
        }
        .animation(.snappy, value: buttons)
        // Left is left in every language.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func circles(_ side: BarSide) -> some View {
        ForEach(buttons.on(side), id: \.self) { button in
            Image(systemName: button.symbol)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 30, height: 30)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: .circle)
        }
    }
}

extension BarButton {
    var title: String {
        switch self {
        case .paste: UIStrings.text("ui_paste")
        case .dictionary: UIStrings.text("ui_add_to_dictionary")
        case .phrases: UIStrings.text("ui_saved_phrases")
        }
    }
}
