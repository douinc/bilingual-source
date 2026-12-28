package so.dou.bilingual.ui

import so.dou.bilingual.uiText
import so.dou.bilingual.R
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import so.dou.bilingual.Settings
import so.dou.bilingual.core.EmojiGame
import so.dou.bilingual.core.Lexicon
import so.dou.bilingual.core.LexiconEntry
import so.dou.bilingual.core.LexiconImport
import so.dou.bilingual.core.LexiconPreset
import so.dou.bilingual.core.TextCleanup
import so.dou.bilingual.core.saying

/** A line being changed: one of the user's own, a new one, or one of the app's. */
private class Editing(val entry: LexiconEntry?, val preset: LexiconPreset?)

/**
 * The dictionary: words of a transcript that are written as something else. The user's own
 * lines, the lines the app brings for the two languages, and filling it with an assistant.
 */
@Composable
fun DictionaryScreen(activity: MainActivity, navigate: (Page) -> Unit) {
    var entries by remember(Settings.keyboardWords.intValue) { mutableStateOf(Settings.lexiconEntries) }
    var disabled by remember { mutableStateOf(Settings.lexiconDisabled) }
    var removed by remember { mutableStateOf(Settings.lexiconRemoved) }
    var changed by remember { mutableStateOf(Settings.lexiconChanged) }
    var editing by remember { mutableStateOf<Editing?>(null) }
    var note by remember { mutableStateOf<String?>(null) }
    var confirmDeleteAll by remember { mutableStateOf(false) }
    val pair = Settings.languages
    // Lines that write emoji are listed in Emoji, with the others for it.
    val words = entries.filterNot { EmojiGame.isEmoji(it.written) }

    fun saveEntries(new: List<LexiconEntry>) {
        entries = new
        Settings.lexiconEntries = new
    }

    var sample by rememberSaveable { mutableStateOf("") }
    var spoken by rememberSaveable { mutableStateOf("") }
    var written by rememberSaveable { mutableStateOf("") }
    var showPrompt by rememberSaveable { mutableStateOf(false) }
    val lexicon = remember(entries, disabled, removed, changed, pair) {
        Lexicon(pair, entries, disabled + removed, changed)
    }
    val focus = LocalFocusManager.current
    val preview = remember { BringIntoViewRequester() }
    var trying by remember { mutableStateOf(false) }
    val imeHeight = WindowInsets.ime.getBottom(LocalDensity.current)
    LaunchedEffect(sample, trying, imeHeight) {
        if (trying && sample.isNotBlank()) preview.bringIntoView()
    }
    val presets = remember(pair) { pair.flatMap(Lexicon::wordPresets) }

    Column(
        Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Section(uiText(R.string.ui_fill_with_assistant)) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                TextButton(onClick = {
                    activity.copy(LexiconImport.prompt(pair))
                    note = uiText(R.string.ui_prompt_copied)
                }) { Text(uiText(R.string.ui_copy_the_prompt)) }
                TextButton({ showPrompt = !showPrompt }) { Text(if (showPrompt) uiText(R.string.ui_hide_prompt) else uiText(R.string.ui_show_prompt)) }
            }
            if (showPrompt) SelectionContainer { Caption(LexiconImport.prompt(pair)) }
            HorizontalDivider()
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(uiText(R.string.ui_paste_the_answer), Modifier.weight(1f))
                FilledTonalButton(onClick = {
                    val lines = LexiconImport.parse(activity.pasted())
                    if (lines.isEmpty()) {
                        note = uiText(R.string.ui_copy_lines_like_on_my_way_omw)
                    } else {
                        val kept = entries.filter { old -> lines.none { it.spoken.equals(old.spoken, ignoreCase = true) } }
                        saveEntries(kept + lines)
                        note = uiText(R.string.ui_imported) + " ${lines.size}"
                    }
                }) { Text(uiText(R.string.ui_paste)) }
            }
            Caption(note ?: uiText(R.string.ui_assistant_help))
        }
        Section(uiText(R.string.ui_try_it)) {
            OutlinedTextField(sample, { sample = it }, Modifier.fillMaxWidth().onFocusChanged { trying = it.isFocused },
                placeholder = { Text(uiText(R.string.ui_type_what_you_would_say)) }, maxLines = 4)
            if (sample.isNotBlank()) SelectionContainer(Modifier.bringIntoViewRequester(preview).padding(bottom = 6.dp)) {
                Text(lexicon.apply(TextCleanup.tidy(sample)), color = MaterialTheme.colorScheme.primary)
            }
        }
        WordGroup(uiText(R.string.ui_custom_words), words.size, initiallyOpen = true) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(spoken, { spoken = it }, Modifier.weight(1f),
                    label = { Text(uiText(R.string.ui_when_i_say)) }, singleLine = true)
                OutlinedTextField(written, { written = it }, Modifier.weight(1f),
                    label = { Text(uiText(R.string.ui_write)) }, singleLine = true)
                TextButton(enabled = spoken.isNotBlank() && written.isNotBlank(), onClick = {
                    saveEntries(entries.saying(spoken.trim(), written.trim()))
                    spoken = ""
                    written = ""
                    focus.clearFocus()
                }) { Text(uiText(R.string.ui_add)) }
            }
            if (words.isEmpty()) Caption(uiText(R.string.ui_for_example_on_my_way_omw))
            for (entry in words) {
                Line(entry.spoken, entry.written) { editing = Editing(entry, null) }
            }
            if (words.isNotEmpty()) TextButton(onClick = { confirmDeleteAll = true }) { Text(uiText(R.string.ui_delete_all_custom_words)) }
            if (words.size < entries.size) {
                HorizontalDivider()
                Destination(R.drawable.ic_emoji, uiText(R.string.ui_emoji), "${entries.size - words.size}") { navigate(Page.Emoji) }
            }
        }
        WordGroup(uiText(R.string.ui_default_words), presets.count { it.id !in removed }) {
            for (language in pair) {
                val visible = presets.filter { it.language == language && it.id !in removed }
                if (visible.isNotEmpty()) Caption(language.displayName)
                for (preset in visible) {
                    val mine = changed[preset.id]
                    val phrase = mine?.spoken ?: preset.spoken[0]
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                        Line(phrase, mine?.written ?: preset.written, Modifier.weight(1f)) {
                            editing = Editing(mine, preset)
                        }
                        Switch(
                            modifier = Modifier.semantics { contentDescription = phrase },
                            checked = preset.id !in disabled,
                            onCheckedChange = { on ->
                                disabled = if (on) disabled - preset.id else disabled + preset.id
                                Settings.lexiconDisabled = disabled
                            },
                        )
                    }
                }
            }
            if (presets.any { it.id in removed }) {
                TextButton(onClick = {
                    removed = removed - presets.map { it.id }.toSet()
                    Settings.lexiconRemoved = removed
                }) { Text(uiText(R.string.ui_restore_deleted_entries)) }
            }
        }
    }

    editing?.let { target ->
        val preset = target.preset
        EntryDialog(
            spoken = target.entry?.spoken ?: preset?.spoken?.get(0) ?: "",
            written = target.entry?.written ?: preset?.written ?: "",
            restore =
                if (preset != null && target.entry != null) {
                    {
                        changed = changed - preset.id
                        Settings.lexiconChanged = changed
                        editing = null
                    }
                } else null,
            delete = {
                if (preset != null) {
                    removed = removed + preset.id
                    Settings.lexiconRemoved = removed
                } else {
                    saveEntries(entries.filter { it.id != target.entry?.id })
                }
                editing = null
            },
            dismiss = { editing = null },
        ) { spoken, written ->
            if (preset != null) {
                // A line of the app, said the user's way from now on.
                changed = changed + (preset.id to LexiconEntry(spoken, written))
                Settings.lexiconChanged = changed
            } else {
                val old = requireNotNull(target.entry)
                saveEntries(entries.filter { it.id == old.id || !it.spoken.equals(spoken, ignoreCase = true) }
                    .map { if (it.id == old.id) old.copy(spoken = spoken, written = written) else it })
            }
            editing = null
        }
    }

    if (confirmDeleteAll) {
        AlertDialog(
            onDismissRequest = { confirmDeleteAll = false },
            title = { Text(uiText(R.string.ui_confirm_delete_custom_words) + " (${words.size})") },
            confirmButton = {
                TextButton(onClick = {
                    saveEntries(entries - words.toSet())
                    confirmDeleteAll = false
                }) { Text(uiText(R.string.ui_delete_all)) }
            },
            dismissButton = { TextButton(onClick = { confirmDeleteAll = false }) { Text(uiText(R.string.ui_cancel)) } },
        )
    }
}

@Composable
private fun WordGroup(title: String, count: Int, initiallyOpen: Boolean = false, content: @Composable () -> Unit) {
    var expanded by rememberSaveable { mutableStateOf(initiallyOpen) }
    val header = remember { BringIntoViewRequester() }
    val density = LocalDensity.current
    LaunchedEffect(expanded) {
        if (expanded && !initiallyOpen) {
            // Reveal the first entries when a group at the bottom opens.
            header.bringIntoView(androidx.compose.ui.geometry.Rect(0f, 0f, 1f, with(density) { 245.dp.toPx() }))
        }
    }
    GardenPanel {
        Row(Modifier.fillMaxWidth().bringIntoViewRequester(header).clickable { expanded = !expanded }.heightIn(min = 62.dp).padding(horizontal = 16.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(title, Modifier.weight(1f), style = MaterialTheme.typography.titleMedium)
            Caption(count.toString())
            Icon(if (expanded) Icons.Rounded.KeyboardArrowDown else Icons.AutoMirrored.Rounded.KeyboardArrowRight,
                if (expanded) uiText(R.string.ui_collapse) else uiText(R.string.ui_expand), tint = MaterialTheme.colorScheme.primary)
        }
        if (expanded) Column(Modifier.padding(start = 16.dp, end = 16.dp, bottom = 14.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) { content() }
    }
}

@Composable
private fun Line(spoken: String, written: String, modifier: Modifier = Modifier, open: () -> Unit) {
    Row(modifier.fillMaxWidth().clickable(onClick = open).padding(vertical = 8.dp)) {
        Text(spoken, Modifier.weight(1f))
        Text(Lexicon.display(written), Modifier.weight(0.65f), textAlign = TextAlign.End, color = MaterialTheme.colorScheme.primary)
    }
}

@Composable
private fun EntryDialog(
    spoken: String,
    written: String,
    restore: (() -> Unit)?,
    delete: () -> Unit,
    dismiss: () -> Unit,
    save: (String, String) -> Unit,
) {
    var said by remember { mutableStateOf(spoken) }
    var wrote by remember { mutableStateOf(if (written == "\n") "" else written) }
    val newline = written == "\n"
    AlertDialog(
        onDismissRequest = dismiss,
        title = { Text(uiText(R.string.ui_edit_word)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(said, { said = it }, label = { Text(uiText(R.string.ui_heard_as)) }, singleLine = true)
                if (newline) {
                    Text(uiText(R.string.ui_written_as_a_new_line))
                } else {
                    OutlinedTextField(wrote, { wrote = it }, label = { Text(uiText(R.string.ui_written_as)) }, singleLine = true)
                }
                Row {
                    TextButton(onClick = delete) { Text(uiText(R.string.ui_delete)) }
                    restore?.let { TextButton(onClick = it) { Text(uiText(R.string.ui_back_to_the_original)) } }
                }
            }
        },
        confirmButton = {
            TextButton(
                enabled = said.isNotBlank() && (newline || wrote.isNotBlank()),
                onClick = { save(said.trim(), if (newline) "\n" else wrote.trim()) },
            ) { Text(uiText(R.string.ui_save)) }
        },
        dismissButton = { TextButton(onClick = dismiss) { Text(uiText(R.string.ui_cancel)) } },
    )
}
