import SwiftUI

/// Voice emoji: the games, the user's own words for emoji, and every emoji with what to say for it.
struct EmojiView: View {
    @State private var disabled = SharedSettings.lexiconDisabled
    @State private var removed = SharedSettings.lexiconRemoved
    @State private var changed = SharedSettings.lexiconChanged
    /// All of the dictionary's own lines: the ones that write emoji are listed here.
    @State private var entries = SharedSettings.lexiconEntries
    /// Emoji Learnmoji still asks today.
    @State private var due = 0
    @State private var riddle = EmojiStore.riddle
    @State private var sample = ""
    @State private var query = ""
    @State private var group = 0
    @State private var opened: EmojiChoice?
    private let languages = SharedSettings.languages

    private var lexicon: Lexicon {
        Lexicon(languages: languages, entries: entries, disabled: disabled.union(removed), changed: changed)
    }

    private var words: [LexiconEntry] { entries.filter { EmojiGame.isEmoji($0.written) } }

    /// The emoji of the chosen group, or the ones a search finds in either language.
    private var shown: [String] {
        let tables = languages.map(EmojiCatalog.table)
        let needle = Lexicon.normalize(query.trimmingCharacters(in: .whitespaces))
        guard !needle.isEmpty else {
            return tables.first?.lines.filter { $0.group == group }.map(\.symbol) ?? []
        }
        var seen = Set<String>()
        var found = [String]()
        for table in tables {
            for line in table.lines where found.count < 200 {
                let hit = EmojiCatalog.plain(line.symbol) == EmojiCatalog.plain(needle)
                    || line.spoken.contains { Lexicon.normalize($0).contains(needle) }
                if hit, seen.insert(EmojiCatalog.plain(line.symbol)).inserted { found.append(line.symbol) }
            }
        }
        return found
    }

    var body: some View {
        List {
            Section {
                NavigationLink {
                    EmojiLearnView()
                } label: {
                    game("graduationcap", UIStrings.text("ui_learnmoji"), due == 0 ? "✓" : "\(due)")
                }
                .accessibilityIdentifier("emojiLearn")
                NavigationLink {
                    EmojiRiddleView()
                } label: {
                    game("text.bubble", UIStrings.text("ui_read_aloud"),
                         "\(min(riddle, EmojiCatalog.riddles.count))/\(EmojiCatalog.riddles.count)")
                }
                .accessibilityIdentifier("emojiRiddles")
            } header: {
                Text(UIStrings.text("ui_play"))
            }

            Section {
                TextField(UIStrings.text("ui_type_what_you_would_say"), text: $sample, axis: .vertical)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("emojiSample")
                if !sample.isEmpty {
                    Text(lexicon.apply(TextCleanup.tidy(sample)))
                        .foregroundStyle(.tint)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("emojiResult")
                }
            } header: {
                Text(UIStrings.text("ui_try_it"))
            }

            if !words.isEmpty {
                Section {
                    ForEach(words) { entry in
                        Button {
                            opened = EmojiChoice(symbol: entry.written)
                        } label: {
                            HStack(spacing: 14) {
                                Text(entry.written).font(.system(size: 30))
                                Text(entry.spoken)
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("emojiWord-\(entry.spoken)")
                    }
                    .onDelete { offsets in
                        let gone = Set(offsets.map { words[$0].id })
                        entries.removeAll { gone.contains($0.id) }
                    }
                } header: {
                    Text(UIStrings.text("ui_my_words"))
                }
            }

            Section {
                TextField(UIStrings.text("ui_search_emoji"), text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("emojiSearch")
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Picker(UIStrings.text("ui_all_emoji"), selection: $group) {
                        ForEach(EmojiCatalog.groups.indices, id: \.self) { index in
                            Text(EmojiCatalog.groups[index]).tag(index)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .accessibilityIdentifier("emojiGroup")
                }
                ForEach(shown, id: \.self) { symbol in
                    row(symbol)
                }
            } header: {
                Text(UIStrings.text("ui_all_emoji"))
            } footer: {
                Text(UIStrings.text("ui_emoji_footer"))
            }
        }
        .gardenList()
        .navigationTitle(UIStrings.text("ui_emoji"))
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.immediately)
        .sheet(item: $opened) { choice in
            EmojiDetail(symbol: choice.symbol, languages: languages, changed: $changed, disabled: $disabled,
                        removed: $removed, entries: $entries)
        }
        .onAppear {
            // Back from a game.
            entries = SharedSettings.lexiconEntries
            due = EmojiStore.queue().count
            riddle = EmojiStore.riddle
        }
        .onChange(of: changed) { _, value in SharedSettings.lexiconChanged = value }
        .onChange(of: removed) { _, value in SharedSettings.lexiconRemoved = value }
        .onChange(of: disabled) { _, value in SharedSettings.lexiconDisabled = value }
        .onReceive(NotificationCenter.default.publisher(for: .lexiconChanged)) { _ in
            entries = SharedSettings.lexiconEntries
        }
        .onChange(of: entries) { _, value in SharedSettings.lexiconEntries = value }
    }

    private func game(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(Color.botanical).frame(width: 26)
            Text(title).font(.headline)
            Spacer()
            Text(detail).foregroundStyle(.secondary).monospacedDigit()
        }
        .frame(minHeight: 36)
    }

    private func row(_ symbol: String) -> some View {
        Button {
            opened = EmojiChoice(symbol: symbol)
        } label: {
            HStack(spacing: 14) {
                Text(symbol).font(.system(size: 30))
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(languages) { language in
                        if let preset = EmojiCatalog.table(for: language).preset(for: symbol) {
                            let off = disabled.contains(preset.id) || removed.contains(preset.id)
                            Text(changed[preset.id]?.spoken ?? preset.spoken[0])
                                .font(language == languages.first ? .body : .subheadline)
                                .foregroundStyle(off ? HierarchicalShapeStyle.tertiary : language == languages.first ? .primary : .secondary)
                                .strikethrough(off)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("emoji-\(symbol)")
    }
}

private struct EmojiChoice: Identifiable {
    let symbol: String
    var id: String { symbol }
}

/// One emoji: what to say for it in each language, whether that is on, and the
/// user's own words for it.
private struct EmojiDetail: View {
    @Environment(\.dismiss) private var dismiss
    let symbol: String
    let languages: [Language]
    @Binding var changed: [String: LexiconEntry]
    @Binding var disabled: Set<String>
    @Binding var removed: Set<String>
    @Binding var entries: [LexiconEntry]
    @State private var word = ""
    /// What the fields hold, by `LexiconPreset.id`.
    @State private var phrases: [String: String] = [:]

    private var presets: [LexiconPreset] {
        languages.compactMap { EmojiCatalog.table(for: $0).preset(for: symbol) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(symbol)
                        .font(.system(size: 72))
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
                Section(UIStrings.text("ui_my_words")) {
                    ForEach(words) { entry in
                        HStack {
                            Text(entry.spoken)
                            Spacer()
                            Button(role: .destructive) {
                                entries.removeAll { $0.id == entry.id }
                            } label: {
                                Image(systemName: "trash").frame(minWidth: 44, minHeight: 32)
                            }
                            .accessibilityLabel(UIStrings.text("ui_delete") + " " + entry.spoken)
                            .accessibilityIdentifier("emojiWordDelete-\(entry.spoken)")
                        }
                    }
                    HStack {
                        TextField(UIStrings.text("ui_another_way_to_say_it"), text: $word)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onSubmit(addWord)
                            .accessibilityIdentifier("emojiWordField")
                        Button(UIStrings.text("ui_add"), action: addWord)
                            .disabled(word.trimmingCharacters(in: .whitespaces).isEmpty)
                            .accessibilityIdentifier("emojiWordAdd")
                    }
                    .buttonStyle(.borderless)
                }
                ForEach(presets) { preset in
                    Section {
                        TextField(UIStrings.text("ui_when_i_say"), text: Binding(
                            get: { phrases[preset.id] ?? changed[preset.id]?.spoken ?? preset.spoken[0] },
                            set: { phrases[preset.id] = $0 }))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("emojiPhrase-\(preset.language.code)")
                        Toggle(UIStrings.text("ui_use_this_command"), isOn: Binding(
                            get: { !disabled.contains(preset.id) && !removed.contains(preset.id) },
                            set: { on in
                                removed.remove(preset.id)
                                if on { disabled.remove(preset.id) } else { disabled.insert(preset.id) }
                            }))
                            .accessibilityIdentifier("emojiSwitch-\(preset.language.code)")
                        if changed[preset.id] != nil {
                            Button(UIStrings.text("ui_back_to_the_original") + " \(preset.spoken[0])") {
                                changed[preset.id] = nil
                                phrases[preset.id] = nil
                            }
                        }
                    } header: {
                        Text(preset.language.name)
                    }
                }
            }
            .navigationTitle(UIStrings.text("ui_emoji"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(UIStrings.text("ui_done")) {
                        save()
                        dismiss()
                    }
                    .accessibilityIdentifier("emojiDetailDone")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var words: [LexiconEntry] {
        entries.filter { EmojiCatalog.plain($0.written) == EmojiCatalog.plain(symbol) }
    }

    private func addWord() {
        let said = word.trimmingCharacters(in: .whitespaces)
        guard !said.isEmpty else { return }
        entries = entries.saying(said, writes: symbol)
        word = ""
    }

    private func save() {
        addWord()
        for preset in presets {
            guard let text = phrases[preset.id]?.trimmingCharacters(in: .whitespaces) else { continue }
            if text.isEmpty || text == preset.spoken[0] {
                changed[preset.id] = nil
            } else if text != changed[preset.id]?.spoken {
                changed[preset.id] = LexiconEntry(spoken: text, written: preset.written)
            }
        }
    }
}
