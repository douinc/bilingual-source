package so.dou.bilingual.ui

import so.dou.bilingual.uiText
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.compose.animation.Crossfade
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.outlined.Email
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import so.dou.bilingual.R
import so.dou.bilingual.Settings
import androidx.compose.ui.unit.sp
import so.dou.bilingual.core.EmojiCatalog
import so.dou.bilingual.core.Passage
import so.dou.bilingual.core.Language
import so.dou.bilingual.core.emojiPresets

private const val STEPS = 5

@Composable
fun OnboardingScreen(activity: MainActivity, finish: () -> Unit) {
    var step by rememberSaveable { mutableIntStateOf(0) }
    var first by rememberSaveable { mutableStateOf(Settings.languages[0]) }
    var second by rememberSaveable { mutableStateOf(Settings.languages[1]) }
    val pair = listOf(first, second)
    val shortcut = remember(first) { EmojiCatalog.table(first).preset("❤️") ?: emojiPresets(first).first() }
    val green = MaterialTheme.colorScheme.primary
    val skip = {
        Settings.languages = pair
        finish()
    }
    BackHandler { if (step > 0) step-- else skip() }

    BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        val compact = maxHeight < 530.dp
        Column(Modifier.widthIn(max = 560.dp).fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.fillMaxWidth().padding(horizontal = 12.dp)) {
                if (step > 0) IconButton({ step-- }, Modifier.align(Alignment.CenterStart)) {
                    Icon(Icons.AutoMirrored.Rounded.ArrowBack, uiText(R.string.ui_back), tint = green)
                }
                Row(Modifier.align(Alignment.Center).semantics { contentDescription = uiText(R.string.ui_step) + " ${step + 1}/$STEPS" },
                    horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    repeat(STEPS) {
                        Spacer(Modifier.size(26.dp, 5.dp).background(green.copy(alpha = if (step >= it) 1f else 0.18f), CircleShape))
                    }
                }
                TextButton(skip, Modifier.align(Alignment.CenterEnd)) { Text(uiText(R.string.ui_skip)) }
            }
            Crossfade(step, Modifier.weight(1f).fillMaxWidth(), label = "Onboarding") { page ->
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(24.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically)) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Image(painterResource(R.drawable.garden_bilingualleaves), null, Modifier.size(64.dp))
                        Text("Bilingual", fontWeight = FontWeight.SemiBold, color = green)
                    }
                    val (title, detail) = when (page) {
                        0 -> uiText(R.string.ui_choose_your_languages) to uiText(R.string.ui_choose_two_of_14_languages) + " " + pair.typingGuide
                        1 -> uiText(R.string.ui_make_words_your_own) to
                            uiText(R.string.ui_try_this_voice_emoji_in_your_first)
                        2 -> uiText(R.string.ui_say_an_emoji) to uiText(R.string.ui_say_an_emoji_detail)
                        3 -> uiText(R.string.ui_voice_is_faster) to uiText(R.string.ui_voice_is_faster_detail)
                        else -> uiText(R.string.ui_offline_by_design) to
                            uiText(R.string.ui_download_the_speech_model_once_then_dictate)
                    }
                    ProvideTextStyle(LocalTextStyle.current.copy(textAlign = TextAlign.Center)) { GardenTitle(title) }
                    Text(detail, textAlign = TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    GardenPanel {
                        when (page) {
                            0 -> Column(Modifier.padding(horizontal = 18.dp)) {
                                LanguageRows(pair) { first = it[0]; second = it[1] }
                            }
                            1 -> Row(Modifier.fillMaxWidth().padding(20.dp),
                                horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                                Column(Modifier.weight(1f)) { Caption(uiText(R.string.ui_when_i_say)); Text(shortcut.spoken.first(), fontWeight = FontWeight.SemiBold) }
                                Text("→", modifier = Modifier.padding(horizontal = 12.dp), color = green)
                                Column { Caption(uiText(R.string.ui_write)); Text(shortcut.written, fontWeight = FontWeight.SemiBold) }
                            }
                            2 -> Column(Modifier.fillMaxWidth().padding(20.dp), horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                                val sequence = EmojiCatalog.riddles[10]
                                Text(sequence.joinToString("  "), fontSize = 44.sp)
                                Text(sequence.mapNotNull { EmojiCatalog.table(first).line(it)?.spoken?.firstOrNull() }.joinToString(" · "),
                                    fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
                            }
                            3 -> Column(Modifier.fillMaxWidth().padding(20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                Text(uiText(R.string.ui_speed_challenge), color = green, fontWeight = FontWeight.SemiBold)
                                Text(Passage.all(pair)[0].text, fontWeight = FontWeight.SemiBold)
                            }
                            else -> Column(Modifier.fillMaxWidth().padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                                Text(uiText(R.string.ui_found_a_bug_or_need_help))
                                TextButton(onClick = {
                                    try {
                                        activity.startActivity(Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:team@dou.so")))
                                    } catch (_: ActivityNotFoundException) {
                                        activity.copy("team@dou.so")
                                        Toast.makeText(activity, uiText(R.string.ui_email_address_copied), Toast.LENGTH_SHORT).show()
                                    }
                                }) {
                                    Icon(Icons.Outlined.Email, null)
                                    Spacer(Modifier.width(8.dp))
                                    Text("team@dou.so")
                                }
                            }
                        }
                    }
                    if (page == 2) Text(uiText(R.string.ui_emoji_games_hint),
                        style = MaterialTheme.typography.bodyMedium, textAlign = TextAlign.Center)
                    if (page == 1) Text(uiText(R.string.ui_use_try_it_in_dictionary_to_check),
                        style = MaterialTheme.typography.bodyMedium, textAlign = TextAlign.Center)
                }
            }
            Button(onClick = {
                if (step == 0) Settings.languages = pair
                if (step < STEPS - 1) step++ else finish()
            }, modifier = Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 12.dp).heightIn(min = 54.dp)) {
                Text(if (step == STEPS - 1) uiText(R.string.ui_get_started) else uiText(R.string.ui_continue), style = MaterialTheme.typography.titleMedium)
            }
            Box(Modifier.widthIn(max = if (compact) 180.dp else 560.dp)) { Meadow(step) }
        }
    }
}

@Composable
fun LanguageRows(pair: List<Language>, update: (List<Language>) -> Unit) {
    for (slot in 0..1) {
        if (slot == 1) HorizontalDivider()
        Row(Modifier.heightIn(min = 62.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(if (slot == 0) uiText(R.string.ui_primary) else uiText(R.string.ui_secondary), Modifier.weight(1f), fontWeight = FontWeight.SemiBold)
            LanguagePicker(pair[slot]) { chosen ->
                update(if (chosen == pair[1 - slot]) pair.reversed() else pair.toMutableList().apply { set(slot, chosen) })
            }
        }
    }
}
