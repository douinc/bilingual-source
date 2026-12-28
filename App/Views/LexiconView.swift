import SwiftUI

/// The dictionary: the user's own lines, and the ones the app brings for their two languages.
struct LexiconView: View {
    @State private var entries = SharedSettings.lexiconEntries
    @State private var disabled = SharedSettings.lexiconDisabled
    @State private var changed = SharedSettings.lexiconChanged
    @State private var removed = SharedSettings.lexiconRemoved
    @State private var spoken = ""
    @State private var written = ""
    @State private var sample = ""
    @State private var promptExpanded = false
    @State private var copied = false
    @State private var imported: String?
    @State private var editing: LexiconEntry?
    @State private var editingPreset: LexiconPreset?
    @State private var confirmRemoveAll = false
    @State private var customExpanded = true
    @State private var defaultsExpanded = false
    private let languages = SharedSettings.languages

    private var lexicon: Lexicon {
        Lexicon(languages: languages, entries: entries, disabled: disabled.union(removed), changed: changed)
    }

    /// Lines that write emoji are listed in Emoji, with the others for it.
    private var words: [LexiconEntry] { entries.filter { !EmojiGame.isEmoji($0.written) } }

    private var canAdd: Bool {
        !spoken.trimmingCharacters(in: .whitespaces).isEmpty && !written.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        List {
            Section {
                let prompt = LexiconImport.prompt(for: languages)
                HStack {
                    Button {
                        UIPasteboard.general.string = prompt
                        copied = true
                    } label: {
                        Label(copied ? UIStrings.text("ui_copied") : UIStrings.text("ui_copy_the_prompt"), systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .accessibilityIdentifier("lexiconCopyPrompt")
                    Spacer()
                    Button {
                        withAnimation(.snappy) { promptExpanded.toggle() }
                    } label: {
                        Label(promptExpanded ? UIStrings.text("ui_hide_prompt") : UIStrings.text("ui_show_prompt"),
                              systemImage: promptExpanded ? "chevron.down" : "chevron.right")
                    }
                    .accessibilityIdentifier("lexiconShowPrompt")
                }
                .buttonStyle(.borderless)
                if promptExpanded {
                    Text(verbatim: prompt)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("lexiconPromptText")
                }
                HStack {
                    Text(UIStrings.text("ui_paste_the_answer"))
                    Spacer()
                    PasteButton(payloadType: String.self) { texts in
                        take(texts.joined(separator: "\n"))
                    }
                    .labelStyle(.titleAndIcon)
                    .buttonBorderShape(.capsule)
                    .accessibilityIdentifier("lexiconPaste")
                }
                if let imported {
                    Text(imported)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("lexiconImported")
                }
            } header: {
                Text(UIStrings.text("ui_fill_with_assistant"))
            } footer: {
                Text(UIStrings.text("ui_assistant_help_ios"))
            }

            Section {
                TextField(UIStrings.text("ui_type_what_you_would_say"), text: $sample, axis: .vertical)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("lexiconSample")
                if !sample.isEmpty {
                    Text(lexicon.apply(TextCleanup.tidy(sample)))
                        .foregroundStyle(.tint)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("lexiconResult")
                }
            } header: {
                Text(UIStrings.text("ui_try_it"))
            }

            customWords
            presetList(UIStrings.text("ui_default_words"), id: "lexiconDefaults", expanded: $defaultsExpanded, presets: Lexicon.wordPresets)
        }
        .gardenList()
        .navigationTitle(UIStrings.text("ui_dictionary"))
        .navigationBarTitleDisplayMode(.inline)
        // The keyboard covers half the list: scrolling puts it away.
        .scrollDismissesKeyboard(.immediately)
        .toolbar {
            if customExpanded && !words.isEmpty { EditButton() }
        }
        .sheet(item: $editing) { entry in
            LexiconEntryEditor(entry: entry, deleteTitle: UIStrings.text("ui_delete_this_word")) { changed in
                guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
                // One line for one way of saying it.
                entries[index] = changed
                entries.removeAll {
                    $0.id != changed.id && $0.spoken.caseInsensitiveCompare(changed.spoken) == .orderedSame
                }
            } delete: {
                entries.removeAll { $0.id == entry.id }
            }
        }
        .sheet(item: $editingPreset) { preset in
            let original = LexiconEntry(spoken: preset.spoken[0], written: preset.written)
            LexiconEntryEditor(
                entry: changed[preset.id] ?? original, deleteTitle: UIStrings.text("ui_delete_this_line"),
                resetTitle: changed[preset.id] == nil
                    ? nil : UIStrings.text("ui_back_to_the_original") + " \(original.spoken) → \(Lexicon.display(original.written))"
            ) { mine in
                let same = mine.spoken == original.spoken && mine.written == original.written
                changed[preset.id] = same ? nil : mine
            } delete: {
                delete(preset)
            } reset: {
                changed[preset.id] = nil
            }
        }
        .confirmationDialog(
            UIStrings.text("ui_confirm_delete_custom_words") + " (\(words.count))", isPresented: $confirmRemoveAll, titleVisibility: .visible
        ) {
            Button(UIStrings.text("ui_delete_all"), role: .destructive) {
                entries.removeAll { !EmojiGame.isEmoji($0.written) }
                imported = nil
            }
        } message: {
            Text(UIStrings.text("ui_the_lines_the_app_brings_stay"))
        }
        .onAppear {
            // Back from Emoji, which changes the same lists.
            entries = SharedSettings.lexiconEntries
            changed = SharedSettings.lexiconChanged
            removed = SharedSettings.lexiconRemoved
            disabled = SharedSettings.lexiconDisabled
        }
        .onReceive(NotificationCenter.default.publisher(for: .lexiconChanged)) { _ in
            entries = SharedSettings.lexiconEntries
        }
        .onChange(of: entries) { _, value in SharedSettings.lexiconEntries = value }
        .onChange(of: changed) { _, value in SharedSettings.lexiconChanged = value }
        .onChange(of: removed) { _, value in SharedSettings.lexiconRemoved = value }
        .onChange(of: disabled) { _, value in SharedSettings.lexiconDisabled = value }
    }

    private var customWords: some View {
        Section {
            wordListButton(UIStrings.text("ui_custom_words"), count: words.count, expanded: $customExpanded)
                .accessibilityIdentifier("lexiconCustom")
            if customExpanded {
                HStack(spacing: 10) {
                    TextField(UIStrings.text("ui_when_i_say"), text: $spoken)
                        .accessibilityIdentifier("lexiconSpoken")
                    Image(systemName: "arrow.right")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                    TextField(UIStrings.text("ui_write"), text: $written)
                        .accessibilityIdentifier("lexiconWritten")
                    Button(UIStrings.text("ui_add"), action: add)
                        .disabled(!canAdd)
                        .accessibilityIdentifier("lexiconAdd")
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                ForEach(words) { entry in
                    Button {
                        editing = entry
                    } label: {
                        LexiconLine(spoken: entry.spoken, written: entry.written, opens: true)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("lexiconEntry-\(entry.spoken)")
                }
                .onDelete { offsets in
                    let gone = Set(offsets.map { words[$0].id })
                    entries.removeAll { gone.contains($0.id) }
                }
                if words.count > 1 {
                    Button(UIStrings.text("ui_delete_all_custom_words") + " (\(words.count))", role: .destructive) {
                        confirmRemoveAll = true
                    }
                    .accessibilityIdentifier("lexiconRemoveAll")
                }
                if words.count < entries.count {
                    NavigationLink {
                        EmojiView()
                    } label: {
                        HStack {
                            Label(UIStrings.text("ui_emoji"), systemImage: "face.smiling")
                            Spacer()
                            Text(entries.count - words.count, format: .number).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("lexiconEmoji")
                }
            }
        } footer: {
            if customExpanded {
                Text(UIStrings.text("ui_try_kubernetes_korean_particles_stay_attached_as"))
            }
        }
    }

    @ViewBuilder
    private func presetList(
        _ title: String, id: String, expanded: Binding<Bool>, presets: (Language) -> [LexiconPreset]
    ) -> some View {
        let groups = languages.map { (language: $0, lines: presets($0)) }
        Section {
            let count = groups.flatMap(\.lines).filter { !removed.contains($0.id) }.count
            wordListButton(title, count: count, expanded: expanded)
                .accessibilityIdentifier(id)
        } footer: {
            if expanded.wrappedValue {
                Text(UIStrings.text("ui_tap_to_edit_swipe_to_delete_or"))
            }
        }
        if expanded.wrappedValue {
            ForEach(groups, id: \.language.id) { group in
                let language = group.language
                let lines = group.lines
                Section {
                    ForEach(lines.filter { !removed.contains($0.id) }) { preset in
                        let mine = changed[preset.id]
                        HStack(spacing: 12) {
                            Button {
                                editingPreset = preset
                            } label: {
                                LexiconLine(
                                    spoken: mine?.spoken ?? preset.spoken[0], written: mine?.written ?? preset.written
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("lexiconPreset-\(preset.id)")
                            Toggle(preset.spoken[0], isOn: isOn(preset.id))
                                .labelsHidden()
                                .accessibilityIdentifier("lexiconSwitch-\(preset.id)")
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                delete(preset)
                            } label: {
                                Label(UIStrings.text("ui_delete"), systemImage: "trash")
                            }
                        }
                    }
                    let gone = lines.filter { removed.contains($0.id) }
                    if !gone.isEmpty {
                        Button(UIStrings.text("ui_restore_deleted_entries") + " (\(gone.count))") {
                            removed.subtract(gone.map(\.id))
                        }
                        .accessibilityIdentifier("lexiconRestore-\(language.code)")
                    }
                } header: {
                    Text(language.name)
                }
            }
        }
    }

    private func wordListButton(_ title: String, count: Int, expanded: Binding<Bool>) -> some View {
        Button {
            withAnimation(.snappy) { expanded.wrappedValue.toggle() }
        } label: {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text(count, format: .number)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.footnote.bold())
                    .foregroundStyle(.tint)
                    .rotationEffect(.degrees(expanded.wrappedValue ? 90 : 0))
            }
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(expanded.wrappedValue ? UIStrings.text("ui_expanded") : UIStrings.text("ui_collapsed"))
    }

    /// A line of the app leaves the list; what the user made of it goes with it.
    private func delete(_ preset: LexiconPreset) {
        removed.insert(preset.id)
        changed[preset.id] = nil
        disabled.remove(preset.id)
    }

    private func isOn(_ id: String) -> Binding<Bool> {
        Binding(
            get: { !disabled.contains(id) },
            set: { on in
                if on { disabled.remove(id) } else { disabled.insert(id) }
            })
    }

    /// Adds the lines of an assistant's answer; one for a way of saying that is already
    /// there takes its place.
    private func take(_ text: String) {
        let lines = LexiconImport.parse(text)
        guard !lines.isEmpty else {
            imported = UIStrings.text("ui_no_lines_found_in_what_was_pasted")
            return
        }
        var replaced = 0
        for line in lines {
            let before = entries.count
            entries.removeAll { $0.spoken.caseInsensitiveCompare(line.spoken) == .orderedSame }
            replaced += before - entries.count
            entries.append(line)
        }
        let added = lines.count - replaced
        imported = [
            added > 0 ? UIStrings.text("ui_added") + " \(added)" : nil, replaced > 0 ? UIStrings.text("ui_replaced") + " \(replaced)" : nil,
        ].compactMap { $0 }.joined(separator: ", ").capitalizedFirst + "."
    }

    private func add() {
        let said = spoken.trimmingCharacters(in: .whitespaces)
        let wrote = written.trimmingCharacters(in: .whitespaces)
        guard !said.isEmpty, !wrote.isEmpty else { return }
        entries = entries.saying(said, writes: wrote)
        spoken = ""
        written = ""
    }
}

/// One of the user's lines, to change or remove.
private struct LexiconEntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var spoken: String
    @State private var written: String
    private let entry: LexiconEntry
    private let deleteTitle: String
    /// What the button back to the app's own wording says; `nil` for a line that has none.
    private let resetTitle: String?
    private let save: (LexiconEntry) -> Void
    private let delete: () -> Void
    private let reset: () -> Void

    init(
        entry: LexiconEntry, deleteTitle: String, resetTitle: String? = nil, save: @escaping (LexiconEntry) -> Void,
        delete: @escaping () -> Void, reset: @escaping () -> Void = {}
    ) {
        self.entry = entry
        self.deleteTitle = deleteTitle
        self.resetTitle = resetTitle
        self.save = save
        self.delete = delete
        self.reset = reset
        _spoken = State(initialValue: entry.spoken)
        _written = State(initialValue: entry.written)
    }

    private var said: String { spoken.trimmingCharacters(in: .whitespaces) }
    /// A new line cannot be typed into a field: it stays what it is.
    private var writesSpace: Bool { entry.written.allSatisfy(\.isWhitespace) }
    private var wrote: String { writesSpace ? entry.written : written.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            Form {
                Section(UIStrings.text("ui_when_i_say")) {
                    TextField(UIStrings.text("ui_when_i_say"), text: $spoken)
                        .accessibilityIdentifier("lexiconEditSpoken")
                }
                Section(UIStrings.text("ui_write")) {
                    if writesSpace {
                        Text(UIStrings.text("ui_a_new_line"))
                            .foregroundStyle(.secondary)
                    } else {
                        TextField(UIStrings.text("ui_write"), text: $written)
                            .accessibilityIdentifier("lexiconEditWritten")
                    }
                }
                Section {
                    if let resetTitle {
                        Button(resetTitle) {
                            reset()
                            dismiss()
                        }
                        .accessibilityIdentifier("lexiconEditReset")
                    }
                    Button(role: .destructive) {
                        delete()
                        dismiss()
                    } label: {
                        Label(deleteTitle, systemImage: "trash")
                            .foregroundStyle(.red)
                    }
                    .accessibilityIdentifier("lexiconEditDelete")
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .navigationTitle(UIStrings.text("ui_word"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(UIStrings.text("ui_cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(UIStrings.text("ui_save")) {
                        save(LexiconEntry(id: entry.id, spoken: said, written: wrote))
                        dismiss()
                    }
                    .disabled(said.isEmpty || wrote.isEmpty)
                    .accessibilityIdentifier("lexiconEditSave")
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct LexiconLine: View {
    let spoken: String
    let written: String
    /// Shows that a tap opens the line.
    var opens = false

    var body: some View {
        HStack {
            Text(spoken)
            Spacer(minLength: 12)
            Text(Lexicon.display(written))
                .font(.body.monospaced())
                .foregroundStyle(.secondary)
            if opens {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
