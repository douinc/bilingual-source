package so.dou.bilingual.ui

import android.os.SystemClock
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.util.Locale
import so.dou.bilingual.R
import so.dou.bilingual.Settings
import so.dou.bilingual.core.EmojiCatalog
import so.dou.bilingual.core.EmojiDeck
import so.dou.bilingual.core.EmojiGame
import so.dou.bilingual.core.Language
import so.dou.bilingual.core.Lexicon
import so.dou.bilingual.core.Passage
import so.dou.bilingual.core.Replay
import so.dou.bilingual.core.RiddleClock
import so.dou.bilingual.core.saying
import so.dou.bilingual.speech.Dictation
import so.dou.bilingual.uiText

/** One dictation for a game: tap to speak, tap to finish. What is heard goes to `heard`, not the draft. */
@Composable
fun VoiceButton(activity: MainActivity, title: String = uiText(R.string.ui_say_it), heard: (String) -> Unit) {
    val latest by rememberUpdatedState(heard)
    DisposableEffect(Unit) {
        activity.game = { latest(it) }
        onDispose {
            activity.game = null
            Dictation.cancel()
        }
    }
    val revision = activity.revision
    val state = Dictation.state
    val idle = state == Dictation.State.IDLE
    val blocker = remember(revision) { Dictation.blocker }
    val colors = MaterialTheme.colorScheme
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (state == Dictation.State.RECORDING) LinearProgressIndicator(progress = { Dictation.level }, modifier = Modifier.fillMaxWidth())
        Button(onClick = activity::toggleDictation, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
            enabled = blocker == null && state != Dictation.State.TRANSCRIBING,
            colors = ButtonDefaults.buttonColors(containerColor = if (idle) colors.primary else colors.error)) {
            Icon(painterResource(if (idle) R.drawable.ic_mic else R.drawable.ic_stop), null, Modifier.size(20.dp))
            Text(" " + when (state) {
                Dictation.State.IDLE -> title
                Dictation.State.RECORDING -> uiText(R.string.ui_stop)
                Dictation.State.TRANSCRIBING -> uiText(R.string.ui_working_status)
            })
        }
        (blocker?.failure ?: activity.failure)?.let { Text(it, color = colors.error, textAlign = TextAlign.Center) }
    }
}

/** Grey and faint until `on`: an emoji that has not been said yet. */
private fun Modifier.vivid(on: Boolean): Modifier =
    if (on) this
    else drawWithContent {
        val paint = Paint().apply {
            colorFilter = ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) })
            alpha = 0.32f
        }
        drawIntoCanvas { canvas ->
            canvas.saveLayer(Rect(0f, 0f, size.width, size.height), paint)
            drawContent()
            canvas.restore()
        }
    }

@Composable
private fun Game(content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp), content = content)
}

/** What to say for an emoji, in each of the user's languages. */
@Composable
private fun EmojiAnswer(symbol: String, pair: List<Language>) {
    for (language in pair) {
        val line = EmojiCatalog.table(language).line(symbol) ?: continue
        Column(Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.secondaryContainer, RoundedCornerShape(14.dp))
            .padding(horizontal = 14.dp, vertical = 10.dp)) {
            Caption(language.displayName)
            Text(line.spoken[0], fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
private fun Verdict(right: Boolean) {
    Text(if (right) "✓ " + uiText(R.string.ui_you_got_it) else uiText(R.string.ui_now_you_know),
        color = if (right) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.error, fontWeight = FontWeight.SemiBold)
}

/** What Learnmoji asks today: the most wanted emoji first, then all the others. */
internal fun learnQueue(deck: EmojiDeck = Settings.emojiDeck, more: Boolean = false): List<String> {
    var all = EmojiCatalog.popular.filter(Glyphs::has)
    // The whole list is only needed once the popular ones have all been asked.
    if (all.count { EmojiCatalog.plain(it) !in deck.cards } < EmojiDeck.NEW_PER_DAY) {
        val popular = all.map(EmojiCatalog::plain).toSet()
        all = all + EmojiCatalog.table(Settings.languages[0]).lines.map { it.symbol }
            .filter { EmojiCatalog.plain(it) !in popular && Glyphs.has(it) }
    }
    return deck.queue(EmojiGame.day(), all, more)
}

/**
 * A few emoji a day to name aloud: the ones that are due again, then new ones. One emoji and
 * one thing to do at a time; `EmojiDeck` decides when each comes back.
 */
@Composable
fun EmojiLearnScreen(activity: MainActivity, back: () -> Unit) {
    val pair = remember { Settings.languages }
    var deck by remember { mutableStateOf(Settings.emojiDeck) }
    var queue by rememberSaveable { mutableStateOf(learnQueue(deck)) }
    var index by rememberSaveable { mutableIntStateOf(0) }
    var revealed by rememberSaveable { mutableStateOf(false) }
    var guess by rememberSaveable { mutableStateOf("") }
    var right by rememberSaveable { mutableStateOf(false) }
    var savedWords by rememberSaveable { mutableStateOf(false) }
    val quiet = MaterialTheme.colorScheme.onSurfaceVariant

    fun next(symbol: String) {
        val day = EmojiGame.day()
        // Their own words for it now write it: that is knowing it.
        val knows = right || savedWords
        deck = deck.answer(symbol, knows, day)
        // A miss is asked once more before the day is done.
        if (!knows) queue = queue + symbol
        index += 1
        if (index >= queue.size) deck = deck.finish(day)
        Settings.emojiDeck = deck
        revealed = false
        guess = ""
        right = false
        savedWords = false
    }

    val symbol = queue.getOrNull(index)
    Column(Modifier.fillMaxSize().padding(20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        if (symbol != null) LinearProgressIndicator(progress = { index.toFloat() / queue.size }, modifier = Modifier.fillMaxWidth())
        Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(vertical = 20.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (symbol == null) {
                Text("🌱", fontSize = 64.sp)
                Text(uiText(R.string.ui_done_for_today), style = MaterialTheme.typography.headlineSmall, textAlign = TextAlign.Center)
                Text(uiText(R.string.ui_streak) + " ${deck.streak(EmojiGame.day())}", fontWeight = FontWeight.SemiBold)
                Text(uiText(R.string.ui_emoji_you_know) + " ${deck.known}", fontWeight = FontWeight.SemiBold)
                Text(uiText(R.string.ui_learnmoji_how), color = quiet, textAlign = TextAlign.Center)
                return@Column
            }
            Text(symbol, fontSize = 104.sp)
            if (!revealed) {
                Text(uiText(R.string.ui_how_would_you_say_it), style = MaterialTheme.typography.headlineSmall, textAlign = TextAlign.Center)
                Text(uiText(R.string.ui_guess_in_either_language), color = quiet, textAlign = TextAlign.Center)
                return@Column
            }
            Verdict(right)
            if (guess.isNotEmpty()) Caption(uiText(R.string.ui_heard) + " " + guess)
            EmojiAnswer(symbol, pair)
            // A wrong guess as a command of the user's own: "puppy eyes" is "puppy eyes emoji".
            val bare = guess.trim { it in ".。!?！？,，、 " }
            if (savedWords) {
                Text("✓ " + uiText(R.string.ui_saved))
            } else if (!right && bare.isNotEmpty() && EmojiGame.emoji(bare).isEmpty()) {
                val language = EmojiGame.language(bare, pair)
                val affix = Lexicon.normalize(EmojiCatalog.command("", language)).trim()
                val mine = if (affix in Lexicon.normalize(bare)) bare else EmojiCatalog.command(bare, language)
                TextButton({
                    Settings.lexiconEntries = Settings.lexiconEntries.saying(mine, symbol)
                    savedWords = true
                }) { Text(uiText(R.string.ui_use_my_words) + " “$mine”", textAlign = TextAlign.Center) }
            }
        }
        val wide = Modifier.fillMaxWidth().heightIn(min = 52.dp)
        if (symbol == null) {
            Button(back, wide) { Text(uiText(R.string.ui_done)) }
            TextButton({
                queue = learnQueue(deck, more = true)
                index = 0
            }) { Text(uiText(R.string.ui_learn_more)) }
        } else if (revealed) {
            Button({ next(symbol) }, wide) { Text(uiText(R.string.ui_next)) }
        } else {
            VoiceButton(activity) { text ->
                guess = text
                right = EmojiGame.isGuess(text, symbol, Settings.lexicon, pair)
                revealed = true
            }
            TextButton({ revealed = true }) { Text(uiText(R.string.ui_show_answer)) }
        }
    }
}

private val clockSaver = listSaver<RiddleClock, Double>(
    save = { listOf(it.seconds(SystemClock.elapsedRealtime())) + it.lit },
    restore = { RiddleClock(it.drop(1), it[0]) })

/** The times and counts of the steps, in turns. */
private val stepsSaver = listSaver<List<Replay.Step>, Double>(
    save = { steps -> steps.flatMap { listOf(it.time, it.count.toDouble()) } },
    restore = { flat -> flat.chunked(2) { Replay.Step(it[0], it[1].toInt()) } })

/** A row of emoji to dictate in order. Each one is grey until it is said, then it lights up. */
@Composable
fun EmojiRiddleScreen(activity: MainActivity) {
    val pair = remember { Settings.languages }
    var index by remember { mutableIntStateOf(Settings.emojiRiddle) }
    var lit by rememberSaveable { mutableIntStateOf(0) }
    // How many were lit when the dictation that is running began.
    var base by remember { mutableIntStateOf(0) }
    var hint by rememberSaveable { mutableStateOf(false) }
    val sequence = EmojiCatalog.riddles.getOrNull(index)
    var clock by rememberSaveable(stateSaver = clockSaver) { mutableStateOf(RiddleClock()) }

    // From the start in one go, or on from where the last try stopped.
    fun hear(text: String) {
        val all = sequence ?: return
        val said = EmojiGame.emoji(text)
        val start = minOf(base, all.size)
        val count = maxOf(lit, EmojiGame.lit(all, said), start + EmojiGame.lit(all.drop(start), said))
        clock.light(count, SystemClock.elapsedRealtime())
        lit = count
    }
    fun next() {
        index += 1
        Settings.emojiRiddle = index
        lit = 0
        base = 0
        hint = false
        clock = RiddleClock()
    }

    // The text shown while speaking has been through the dictionary: emoji light up live.
    val revision = activity.revision
    val recording = Dictation.state == Dictation.State.RECORDING
    LaunchedEffect(recording) {
        if (recording) {
            base = lit
            clock.start(SystemClock.elapsedRealtime())
        } else {
            clock.stop(SystemClock.elapsedRealtime())
        }
    }
    val partial = remember(revision) { Dictation.partial }
    LaunchedEffect(partial) { if (partial.isNotEmpty()) hear(partial) }

    Game {
        if (sequence == null) {
            Text("🎉", fontSize = 72.sp)
            Text(uiText(R.string.ui_all_riddles_done), style = MaterialTheme.typography.headlineSmall, textAlign = TextAlign.Center)
            Button({
                index = 0
                Settings.emojiRiddle = 0
            }) { Text(uiText(R.string.ui_start_over)) }
            return@Game
        }
        Text("${index + 1}/${EmojiCatalog.riddles.size}", color = MaterialTheme.colorScheme.onSurfaceVariant, fontWeight = FontWeight.SemiBold)
        if (lit < sequence.size) {
            GardenPanel {
                Row(Modifier.fillMaxWidth().padding(vertical = 18.dp), horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically) {
                    val gotIt = uiText(R.string.ui_you_got_it)
                    for ((position, symbol) in sequence.withIndex()) {
                        val on = position < lit
                        val scale by animateFloatAsState(if (on) 1f else 0.86f, label = "lit")
                        Text(symbol, fontSize = if (sequence.size > 4) 40.sp else 50.sp,
                            modifier = Modifier.padding(horizontal = 4.dp)
                                .graphicsLayer {
                                    scaleX = scale
                                    scaleY = scale
                                }
                                .vivid(on)
                                .semantics { if (on) stateDescription = gotIt })
                    }
                }
            }
            RunningTime(recording) { clock.seconds(SystemClock.elapsedRealtime()) }
            Text(uiText(R.string.ui_riddle_intro), color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
        }
        if (lit >= sequence.size) {
            Verdict(true)
            val table = EmojiCatalog.table(pair.first())
            ReplayCard(activity,
                Replay(Replay.Game.Emoji(sequence, sequence.map { table.line(it)?.spoken?.firstOrNull() ?: it }, clock.lit),
                    Replay.Labels(uiText(R.string.ui_read_aloud), uiText(R.string.ui_you_got_it))),
                sequence.joinToString("") + " ${Replay.milliseconds(clock.lit.lastOrNull() ?: 0.0)} s\nhttps://bilingual.dou.so")
            Button(::next, Modifier.fillMaxWidth().heightIn(min = 52.dp)) { Text(uiText(R.string.ui_next)) }
        } else {
            VoiceButton(activity, heard = ::hear)
            TextButton(::next) { Text(uiText(R.string.ui_skip)) }
        }
        TextButton({ hint = !hint }) { Text(uiText(R.string.ui_how_to_say_it)) }
        if (hint) for (language in pair) {
            Text(sequence.mapNotNull { EmojiCatalog.table(language).line(it)?.spoken?.firstOrNull() }.joinToString(" · "),
                Modifier.fillMaxWidth(), style = MaterialTheme.typography.bodyMedium)
        }
    }
}

/** Say a few lines of literature, then type them: how much faster the user's voice is than their thumbs. */
@Composable
fun SpeedChallengeScreen(activity: MainActivity) {
    val pair = remember { Settings.languages }
    val passages = remember { Passage.all(pair) }
    // Other lines each day.
    var number by rememberSaveable { mutableIntStateOf(maxOf(0, EmojiGame.day())) }
    var spoken by rememberSaveable { mutableStateOf<String?>(null) }
    var spokenSeconds by rememberSaveable { mutableDoubleStateOf(0.0) }
    var typed by rememberSaveable { mutableStateOf("") }
    var began by rememberSaveable { mutableLongStateOf(0L) }
    var typedSeconds by rememberSaveable { mutableStateOf<Double?>(null) }
    // How much was typed when, for the replay.
    var steps by rememberSaveable(stateSaver = stepsSaver) { mutableStateOf(emptyList<Replay.Step>()) }
    val passage = passages[number % passages.size]
    val sentence = passage.text
    val colors = MaterialTheme.colorScheme

    fun restart() {
        spoken = null
        typed = ""
        began = 0L
        typedSeconds = null
        steps = emptyList()
    }
    fun finishTyping() {
        if (typedSeconds != null || began == 0L) return
        val seconds = maxOf((SystemClock.elapsedRealtime() - began) / 1000.0, 0.1)
        // All there but for a mark or two: the replay ends with every letter lit.
        val whole = EmojiGame.accuracy(sentence, typed) >= 0.97
        steps = steps + Replay.Step(seconds, if (whole) sentence.length else minOf(typed.length, sentence.length))
        typedSeconds = seconds
    }

    @Composable
    fun stat(label: String, seconds: Double, text: String) {
        GardenPanel {
            Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(label, Modifier.weight(1f), fontWeight = FontWeight.SemiBold)
                Text("${Replay.milliseconds(seconds)} s · ${Math.round(EmojiGame.accuracy(sentence, text) * 100)}%",
                    color = colors.onSurfaceVariant)
            }
        }
    }

    Game {
        val said = spoken
        val typing = typedSeconds
        if (said != null && typing != null) {
            val byVoice = typing >= spokenSeconds
            val ratio = if (byVoice) typing / spokenSeconds else spokenSeconds / typing
            val headline = String.format(Locale.US, "%.1f×", ratio)
            val label = if (byVoice) uiText(R.string.ui_faster_by_voice) else uiText(R.string.ui_faster_by_typing)
            val detail = "${uiText(R.string.ui_speaking)} ${Replay.milliseconds(spokenSeconds)} s · " +
                "${uiText(R.string.ui_typing)} ${Replay.milliseconds(typing)} s"
            ReplayCard(activity,
                Replay(Replay.Game.Speed(sentence, passage.source, spokenSeconds, typing, steps),
                    Replay.Labels(uiText(R.string.ui_speed_challenge), label, uiText(R.string.ui_speaking), uiText(R.string.ui_typing), headline)),
                listOf("Bilingual · " + uiText(R.string.ui_speed_challenge), "$headline $label", detail, "https://bilingual.dou.so").joinToString("\n"))
            stat(uiText(R.string.ui_speaking), spokenSeconds, said)
            stat(uiText(R.string.ui_typing), typing, typed)
            TextButton({
                number += 1
                restart()
            }) { Text(uiText(R.string.ui_try_another)) }
            return@Game
        }
        Text(if (said == null) uiText(R.string.ui_speed_intro) else uiText(R.string.ui_now_type_it), color = colors.onSurfaceVariant, textAlign = TextAlign.Center)
        GardenPanel {
            Column(Modifier.fillMaxWidth().padding(18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                // Lit as far as it is typed.
                Text(buildAnnotatedString {
                    append(sentence)
                    if (said != null) addStyle(SpanStyle(color = colors.onSurfaceVariant.copy(alpha = 0.5f)), minOf(typed.length, sentence.length), sentence.length)
                }, style = MaterialTheme.typography.titleMedium, fontFamily = FontFamily.Monospace, lineHeight = 28.sp)
                Caption(passage.source)
            }
        }
        if (said == null) {
            val recording = remember(activity.revision) { Dictation.state == Dictation.State.RECORDING }
            var speakingBegan by remember { mutableLongStateOf(0L) }
            LaunchedEffect(recording) { speakingBegan = if (recording) SystemClock.elapsedRealtime() else 0L }
            RunningTime(recording) { if (speakingBegan > 0) (SystemClock.elapsedRealtime() - speakingBegan) / 1000.0 else 0.0 }
            VoiceButton(activity) { text ->
                spoken = text
                spokenSeconds = maxOf(Dictation.lastSeconds, 0.1)
            }
            return@Game
        }
        RunningTime(began > 0) { if (began > 0) (SystemClock.elapsedRealtime() - began) / 1000.0 else 0.0 }
        OutlinedTextField(typed, { text ->
            if (began == 0L && text.isNotEmpty()) began = SystemClock.elapsedRealtime()
            typed = text
            if (began > 0) steps = steps + Replay.Step((SystemClock.elapsedRealtime() - began) / 1000.0, minOf(text.length, sentence.length))
            // The whole sentence is there: stop the clock without waiting for Done.
            if (EmojiGame.accuracy(sentence, text) >= 0.97) finishTyping()
        }, Modifier.fillMaxWidth(), placeholder = { Text(uiText(R.string.ui_type_the_sentence)) }, minLines = 3)
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            TextButton(::restart) { Text(uiText(R.string.ui_try_again)) }
            TextButton(::finishTyping, enabled = typed.isNotEmpty()) { Text(uiText(R.string.ui_done)) }
        }
    }
}
