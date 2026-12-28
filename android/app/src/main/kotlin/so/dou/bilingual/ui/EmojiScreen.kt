package so.dou.bilingual.ui

import android.graphics.Paint
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import so.dou.bilingual.R
import so.dou.bilingual.Settings
import so.dou.bilingual.core.EmojiCatalog
import so.dou.bilingual.core.EmojiGame
import so.dou.bilingual.core.Language
import so.dou.bilingual.core.Lexicon
import so.dou.bilingual.core.LexiconEntry
import so.dou.bilingual.core.TextCleanup
import so.dou.bilingual.core.saying
import so.dou.bilingual.uiText

/** Emoji this device's font can draw: an old system leaves the newest ones as empty boxes. */
internal object Glyphs {
    private val paint = Paint()
    private val known = HashMap<String, Boolean>()

    fun has(symbol: String): Boolean = known.getOrPut(symbol) { paint.hasGlyph(symbol) }
}

/** Voice emoji: the games, the user's own words for emoji, and every emoji with what to say for it. */
@Composable
fun EmojiScreen(navigate: (Page) -> Unit) {
    val pair = remember { Settings.languages }
    var disabled by remember { mutableStateOf(Settings.lexiconDisabled) }
    var removed by remember { mutableStateOf(Settings.lexiconRemoved) }
    var changed by remember { mutableStateOf(Settings.lexiconChanged) }
    // All of the dictionary's own lines: the ones that write emoji are listed here.
    var entries by remember(Settings.keyboardWords.intValue) { mutableStateOf(Settings.lexiconEntries) }
    val words = entries.filter { EmojiGame.isEmoji(it.written) }
    var sample by rememberSaveable { mutableStateOf("") }
    var query by rememberSaveable { mutableStateOf("") }
    var group by rememberSaveable { mutableIntStateOf(0) }
    var opened by rememberSaveable { mutableStateOf<String?>(null) }
    val due = remember { learnQueue().size }
    val riddle = remember { Settings.emojiRiddle }
    val lexicon = remember(entries, disabled, removed, changed) { Lexicon(pair, entries, disabled + removed, changed) }
    val tables = remember { pair.map(EmojiCatalog::table) }

    // The emoji of the chosen group, or the ones a search finds in either language.
    val shown = remember(query, group) {
        val needle = Lexicon.normalize(query.trim())
        if (needle.isEmpty()) {
            tables.first().lines.filter { it.group == group }.map { it.symbol }.filter(Glyphs::has)
        } else {
            val found = LinkedHashMap<String, String>()
            for (table in tables) for (line in table.lines) {
                if (found.size >= 200) break
                val hit = EmojiCatalog.plain(line.symbol) == EmojiCatalog.plain(needle) ||
                    line.spoken.any { needle in Lexicon.normalize(it) }
                if (hit && Glyphs.has(line.symbol)) found.putIfAbsent(EmojiCatalog.plain(line.symbol), line.symbol)
            }
            found.values.toList()
        }
    }

    LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        item {
            GardenPanel {
                Destination(R.drawable.ic_book, uiText(R.string.ui_learnmoji), if (due == 0) "✓" else "$due") { navigate(Page.Learn) }
                HorizontalDivider()
                Destination(R.drawable.ic_mic, uiText(R.string.ui_read_aloud),
                    "${minOf(riddle, EmojiCatalog.riddles.size)}/${EmojiCatalog.riddles.size}") { navigate(Page.Riddles) }
            }
        }
        item {
            Section(uiText(R.string.ui_try_it)) {
                OutlinedTextField(sample, { sample = it }, Modifier.fillMaxWidth(),
                    placeholder = { Text(uiText(R.string.ui_type_what_you_would_say)) }, maxLines = 4)
                if (sample.isNotBlank()) SelectionContainer {
                    Text(lexicon.apply(TextCleanup.tidy(sample)), color = MaterialTheme.colorScheme.primary)
                }
            }
        }
        if (words.isNotEmpty()) item {
            Section(uiText(R.string.ui_my_words)) {
                for (entry in words) {
                    Row(Modifier.fillMaxWidth().clickable { opened = entry.written }.heightIn(min = 48.dp),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                        Text(entry.written, fontSize = 28.sp)
                        Text(entry.spoken, Modifier.weight(1f))
                    }
                }
            }
        }
        item {
            Section(uiText(R.string.ui_all_emoji)) {
                OutlinedTextField(query, { query = it }, Modifier.fillMaxWidth(),
                    placeholder = { Text(uiText(R.string.ui_search_emoji)) }, singleLine = true)
                if (query.isBlank()) LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    items(EmojiCatalog.groups.size) { index ->
                        FilterChip(group == index, { group = index }, label = { Text(EmojiCatalog.groups[index], fontSize = 20.sp) })
                    }
                }
                Caption(uiText(R.string.ui_emoji_footer))
            }
        }
        items(shown, key = { it }) { symbol ->
            GardenPanel {
                Row(Modifier.fillMaxWidth().clickable { opened = symbol }.heightIn(min = 60.dp).padding(horizontal = 16.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Text(symbol, fontSize = 28.sp)
                    Column(Modifier.weight(1f)) {
                        for ((index, table) in tables.withIndex()) {
                            val preset = table.preset(symbol) ?: continue
                            val off = preset.id in disabled || preset.id in removed
                            Text(changed[preset.id]?.spoken ?: preset.spoken[0],
                                style = if (index == 0) MaterialTheme.typography.bodyLarge else MaterialTheme.typography.bodyMedium,
                                color = if (index == 0 && !off) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.onSurfaceVariant,
                                textDecoration = if (off) TextDecoration.LineThrough else null)
                        }
                    }
                }
            }
        }
    }

    opened?.let { symbol ->
        EmojiDialog(symbol, pair, changed, disabled + removed, entries, dismiss = { opened = null }) { phrases, off, mine ->
            for (language in pair) {
                val preset = EmojiCatalog.table(language).preset(symbol) ?: continue
                val text = phrases[preset.id]?.trim().orEmpty()
                changed = if (text.isEmpty() || text == preset.spoken[0]) changed - preset.id
                else if (text == changed[preset.id]?.spoken) changed
                else changed + (preset.id to LexiconEntry(text, preset.written))
                removed = removed - preset.id
                disabled = if (preset.id in off) disabled + preset.id else disabled - preset.id
            }
            entries = mine
            Settings.lexiconChanged = changed
            Settings.lexiconRemoved = removed
            Settings.lexiconDisabled = disabled
            Settings.lexiconEntries = entries
            opened = null
        }
    }
}

/** One emoji: what to say for it in each language, whether that is on, and the user's own words for it. */
@Composable
private fun EmojiDialog(
    symbol: String,
    pair: List<Language>,
    changed: Map<String, LexiconEntry>,
    off: Set<String>,
    entries: List<LexiconEntry>,
    dismiss: () -> Unit,
    save: (Map<String, String>, Set<String>, List<LexiconEntry>) -> Unit,
) {
    val presets = remember(symbol) { pair.mapNotNull { EmojiCatalog.table(it).preset(symbol) } }
    var phrases by remember(symbol) { mutableStateOf(presets.associate { it.id to (changed[it.id]?.spoken ?: it.spoken[0]) }) }
    var disabled by remember(symbol) { mutableStateOf(presets.map { it.id }.filter { it in off }.toSet()) }
    var mine by remember(symbol) { mutableStateOf(entries) }
    var word by remember(symbol) { mutableStateOf("") }
    fun withWord() = if (word.isBlank()) mine else mine.saying(word.trim(), symbol)
    AlertDialog(
        onDismissRequest = dismiss,
        title = { Text(symbol, Modifier.fillMaxWidth(), fontSize = 56.sp, textAlign = TextAlign.Center) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(uiText(R.string.ui_my_words), style = MaterialTheme.typography.titleSmall)
                for (entry in mine.filter { EmojiCatalog.plain(it.written) == EmojiCatalog.plain(symbol) }) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(entry.spoken, Modifier.weight(1f))
                        TextButton({ mine = mine - entry }) { Text(uiText(R.string.ui_delete)) }
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(word, { word = it }, Modifier.weight(1f),
                        label = { Text(uiText(R.string.ui_another_way_to_say_it)) }, singleLine = true)
                    TextButton({
                        mine = withWord()
                        word = ""
                    }, enabled = word.isNotBlank()) { Text(uiText(R.string.ui_add)) }
                }
                for (preset in presets) {
                    HorizontalDivider()
                    OutlinedTextField(phrases[preset.id].orEmpty(), { phrases = phrases + (preset.id to it) },
                        label = { Text(preset.language.displayName) }, singleLine = true)
                    val label = uiText(R.string.ui_use_this_command)
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(label, Modifier.weight(1f))
                        Switch(preset.id !in disabled,
                            { on -> disabled = if (on) disabled - preset.id else disabled + preset.id },
                            Modifier.semantics { contentDescription = "$label, ${preset.language.displayName}" })
                    }
                    if (phrases[preset.id] != preset.spoken[0]) TextButton({ phrases = phrases + (preset.id to preset.spoken[0]) }) {
                        Text(uiText(R.string.ui_back_to_the_original))
                    }
                }
            }
        },
        confirmButton = { TextButton({ save(phrases, disabled, withWord()) }) { Text(uiText(R.string.ui_save)) } },
        dismissButton = { TextButton(dismiss) { Text(uiText(R.string.ui_cancel)) } },
    )
}
