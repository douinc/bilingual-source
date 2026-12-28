import SwiftUI

/// The phrases the keyboard's Saved phrases button offers: an address, an email, a reply.
struct PhrasesView: View {
    private struct Phrase: Identifiable, Equatable {
        let id = UUID()
        var text: String
    }

    @State private var phrases = SharedSettings.phrases.map { Phrase(text: $0) }
    @State private var new = ""

    private var canAdd: Bool { !new.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        List {
            Section {
                HStack(spacing: 10) {
                    TextField(UIStrings.text("ui_new_phrase"), text: $new, axis: .vertical)
                        .accessibilityIdentifier("phraseField")
                    Button(UIStrings.text("ui_add")) {
                        phrases.append(Phrase(text: new.trimmingCharacters(in: .whitespacesAndNewlines)))
                        new = ""
                    }
                    .buttonStyle(.borderless)
                    .disabled(!canAdd)
                    .accessibilityIdentifier("phraseAdd")
                }
                ForEach($phrases) { $phrase in
                    TextField(UIStrings.text("ui_new_phrase"), text: $phrase.text, axis: .vertical)
                }
                .onDelete { phrases.remove(atOffsets: $0) }
                .onMove { phrases.move(fromOffsets: $0, toOffset: $1) }
            } footer: {
                Text(UIStrings.text("ui_phrases_help"))
            }
        }
        .gardenList()
        .navigationTitle(UIStrings.text("ui_saved_phrases"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { if !phrases.isEmpty { EditButton() } }
        .onChange(of: phrases) { _, value in SharedSettings.phrases = value.map(\.text) }
    }
}
