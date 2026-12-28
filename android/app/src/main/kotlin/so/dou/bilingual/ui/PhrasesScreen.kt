package so.dou.bilingual.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import so.dou.bilingual.R
import so.dou.bilingual.Settings
import so.dou.bilingual.uiText

/** The phrases the keyboard's Saved phrases button offers: an address, an email, a reply. */
@Composable
fun PhrasesScreen() {
    var phrases by remember { mutableStateOf(Settings.phrases) }
    var new by rememberSaveable { mutableStateOf("") }
    fun save(list: List<String>) {
        phrases = list
        Settings.phrases = list
    }
    Column(
        Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Section(uiText(R.string.ui_saved_phrases)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                OutlinedTextField(new, { new = it }, Modifier.weight(1f), placeholder = { Text(uiText(R.string.ui_new_phrase)) }, maxLines = 4)
                TextButton({
                    save(phrases + new.trim())
                    new = ""
                }, enabled = new.isNotBlank()) { Text(uiText(R.string.ui_add)) }
            }
            phrases.forEachIndexed { index, phrase ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(phrase, { text -> save(phrases.toMutableList().also { it[index] = text }) }, Modifier.weight(1f), maxLines = 4)
                    TextButton({ save(phrases.filterIndexed { at, _ -> at != index }) }) { Text(uiText(R.string.ui_delete)) }
                }
            }
            Text(uiText(R.string.ui_phrases_help), style = MaterialTheme.typography.bodySmall)
        }
    }
}
