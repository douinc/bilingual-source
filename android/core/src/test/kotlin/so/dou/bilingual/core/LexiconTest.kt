package so.dou.bilingual.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class LexiconTest {
    private fun check(lexicon: Lexicon, text: String, want: String) = assertEquals(want, lexicon.apply(text), text)

    @Test
    fun emojiStops() {
        val lexicon = Lexicon(Language.defaultPair, entries = listOf(
            LexiconEntry("coder", "👩🏽‍💻"), LexiconEntry("room", "Studio 3"),
        ))
        check(lexicon, "Thanks heart emoji. See you.", "Thanks ❤️ See you.")
        check(lexicon, "하트 이모지 마침표.", "❤️.")
        check(lexicon, "heart emoji...", "❤️...")
        check(lexicon, "heart emoji .", "❤️")
        check(lexicon, "Thanks 😊.", "Thanks 😊")
        check(lexicon, "coder. room.", "👩🏽‍💻 Studio 3.")
        for (enabled in listOf(true, false)) {
            check(lexicon, TextCleanup.finish("heart emoji.", enabled), "❤️")
        }
    }

    @Test
    fun voiceEmoji() {
        val first = setOf("❤️", "😊", "👍", "🔥", "😢", "😂", "😍", "🙏", "👏", "🎉", "✨", "👋")
        for (language in Language.entries) {
            val presets = emojiPresets(language)
            assertTrue(presets.size >= 1800 && presets.map { it.written }.containsAll(first), language.name)
            assertEquals(presets.size, presets.map { it.id }.toSet().size, language.name)
            val lexicon = Lexicon(listOf(language))
            for (preset in presets) for (phrase in preset.spoken) {
                check(lexicon, phrase, preset.written)
                check(lexicon, "$phrase.", preset.written)
                check(lexicon, "$phrase。", preset.written)
                check(lexicon, "a $phrase! b", "a ${preset.written}! b")
            }
            val table = EmojiCatalog.table(language)
            for (symbol in EmojiCatalog.popular + EmojiCatalog.riddles.flatten()) {
                assertTrue(table.line(symbol) != null, "$symbol in ${language.name}")
            }
        }
        val pair = Language.defaultPair
        val heart = emojiPresets(Language.ENGLISH).first { it.written == "❤️" }
        assertEquals("en:heart emoji", heart.id)
        check(Lexicon(pair), "heart heart emoji 하트 이모지", "heart ❤️ ❤️")
        check(Lexicon(pair, disabled = setOf(heart.id)), "heart emoji red heart emoji", "heart emoji red heart emoji")
        check(Lexicon(pair, changed = mapOf(heart.id to LexiconEntry("my heart", "💚"))), "my heart", "💚")
        check(Lexicon(pair, LexiconImport.parse("wave -> 👋🏽")), "wave", "👋🏽")
        // The wider list: Unicode's names, friendlier ones, flags, long names, Korean without spaces.
        check(Lexicon(pair), "melting face emoji 녹는 얼굴 이모지 녹는얼굴이모지", "🫠 🫠 🫠")
        check(Lexicon(pair), "face with tears of joy emoji", "😂")
        check(Lexicon(pair), "South Korea flag emoji 대한민국 국기 이모지", "🇰🇷 🇰🇷")
        check(Lexicon(pair), "smiling face with heart-eyes emoji smiling face with heart eyes emoji", "😍 😍")
        check(Lexicon(listOf(Language.GERMAN)), "Rakete-Emoji Rakete Emoji", "🚀 🚀")
        check(Lexicon(listOf(Language.JAPANESE, Language.CHINESE)), "ロケットの絵文字 火箭表情", "🚀 🚀")
        val rocket = "en:rocket emoji"
        check(Lexicon(listOf(Language.ENGLISH), disabled = setOf(rocket)), "rocket emoji", "rocket emoji")
        val lift = LexiconEntry("lift off emoji", "🚀")
        check(Lexicon(listOf(Language.ENGLISH), changed = mapOf(rocket to lift)), "rocket emoji lift off emoji.", "rocket emoji 🚀")
        check(Lexicon(emptyList()), "heart emoji", "heart emoji")
    }

    @Test
    fun games() {
        val pair = Language.defaultPair
        val lexicon = Lexicon(pair)
        assertEquals(listOf("🫠"), EmojiGame.named("Melting face.", lexicon, pair))
        assertEquals(listOf("🫠"), EmojiGame.named("녹는 얼굴", lexicon, pair))
        assertEquals(listOf("🔥", "❤"), EmojiGame.named("fire emoji 하트 이모지", lexicon, pair))
        assertTrue(EmojiGame.named("no idea", lexicon, pair).isEmpty())
        assertEquals(listOf("❤", "🇰🇷", "👩🏽‍💻", "1⃣", "🔥"), EmojiGame.emoji("a ❤️🇰🇷 b 👩🏽‍💻 1️⃣ 2 🔥."))
        assertTrue(EmojiGame.isGuess("beer", "🍺", lexicon, pair))
        assertTrue(!EmojiGame.isGuess("녹는 이모지요", "🫠", lexicon, pair))
        assertTrue(EmojiGame.isGuess("녹는", "🫠", lexicon, pair))
        assertTrue(EmojiGame.isGuess("Heart emoji.", "❤️", lexicon, pair))
        assertTrue(!EmojiGame.isGuess("a", "🍺", lexicon, pair))
        assertTrue(!EmojiGame.isGuess("wine", "🍺", lexicon, pair))
        assertEquals(Language.KOREAN, EmojiGame.language("녹는 얼굴", pair))
        assertEquals(Language.ENGLISH, EmojiGame.language("melting", pair))
        val riddle = listOf("🔥", "🏠", "💀")
        assertEquals(2, EmojiGame.lit(riddle, EmojiGame.emoji(lexicon.apply("fire emoji house emoji"))))
        assertEquals(0, EmojiGame.lit(riddle, EmojiGame.emoji(lexicon.apply("house emoji skull emoji"))))
        assertEquals(3, EmojiGame.lit(riddle, listOf("🔥", "🔥", "🏠", "💀")))
        assertEquals(1, EmojiGame.lit(listOf("❤️"), EmojiGame.emoji("❤️")))
        assertEquals(355, EmojiGame.day(java.time.LocalDate.of(2026, 12, 22)))
        assertEquals(1.0, EmojiGame.accuracy("Hello, world!", "hello world"))
        assertEquals(0.75, EmojiGame.accuracy("abcd", "abxd"))
        assertEquals(0.0, EmojiGame.accuracy("abcd", ""))
        for (language in Language.entries - Language.ENGLISH) {
            val passages = Passage.all(listOf(language, Language.ENGLISH))
            assertEquals(6, passages.map { it.text }.toSet().size)
            assertTrue(passages.all { it.source.isNotEmpty() && it.text.length in 10..160 })
        }
        for (written in listOf("❤️", "❤", "👩🏽‍💻", "🔥 🔥", "1️⃣", "©️", "🇰🇷")) assertTrue(EmojiGame.isEmoji(written), written)
        for (written in listOf("", " ", "1", "ok 👍", "©", "™", "→", "ㅋㅋ", "!")) assertTrue(!EmojiGame.isEmoji(written), written)
    }

    /** The same steps as scripts/tests/lexicon_main.swift. */
    @Test
    fun learnmoji() {
        val all = listOf("❤️", "🔥", "🏠", "💀", "🍺", "🫠", "🚀", "👍")
        var deck = EmojiDeck()
        assertEquals(all.take(5), deck.queue(10, all))
        deck = deck.answer("❤️", true, 10).answer("🔥", false, 10).answer("🔥", true, 10)
        assertEquals(EmojiDeck.Card(3, 14), deck.cards["❤"])
        assertEquals(EmojiDeck.Card(0, 11), deck.cards["🔥"])
        assertEquals(listOf("🏠", "💀", "🍺"), deck.queue(10, all))
        for (symbol in listOf("🏠", "💀", "🍺")) deck = deck.answer(symbol, true, 10)
        assertTrue(deck.queue(10, all).isEmpty())
        assertEquals(listOf("🫠", "🚀", "👍"), deck.queue(10, all, more = true))
        deck = deck.finish(10).finish(10)
        assertEquals(listOf("🔥", "🫠", "🚀", "👍"), deck.queue(11, all))
        deck = deck.answer("🔥", true, 11).finish(11)
        assertEquals(EmojiDeck.Card(1, 12), deck.cards["🔥"])
        assertEquals(listOf(2, 2, 0), listOf(11, 12, 13).map(deck::streak))
        assertEquals(5, deck.known)
        assertEquals(EmojiDeck.Card(7, 84), EmojiDeck(mapOf("🔥" to EmojiDeck.Card(7, 20))).answer("🔥", true, 20).cards["🔥"])
    }

    @Test
    fun applying() {
        val mine = listOf(
            LexiconEntry("쿠버네티스", "Kubernetes"),
            LexiconEntry("디플로이먼트", "deployment"),
            LexiconEntry("kubernetes", "Kubernetes"),
            LexiconEntry("하하", "하하"),
            LexiconEntry("슬래시", "/"),
        )
        val ko = Lexicon(listOf(Language.KOREAN, Language.ENGLISH), entries = mine)

        // Marks join the word before; the model's own full stop gives way.
        check(ko, "안녕하세요 느낌표", "안녕하세요!")
        check(ko, "안녕하세요 느낌표.", "안녕하세요!")
        check(ko, "좋아요. 느낌표", "좋아요!")
        check(ko, "진짜요, 물음표. 네 마침표", "진짜요? 네.")
        check(ko, "뭐라고? 느낌표", "뭐라고?!")
        check(ko, "글쎄. 쩜쩜쩜", "글쎄...")
        check(ko, "글쎄 쩜쩜", "글쎄..")
        check(ko, "글쎄 쩜 쩜 쩜", "글쎄...")
        check(ko, "음... 물음표", "음...?")
        check(ko, "느낌표", "!")
        // Only whole words.
        check(ko, "느낌표를 붙여 주세요", "느낌표를 붙여 주세요")
        check(ko, "점점 좋아진다", "점점 좋아진다")
        check(ko, "물결표시", "물결표시")
        // Laughter.
        check(ko, "진짜 웃겨 크크", "진짜 웃겨 ㅋㅋ")
        check(ko, "진짜 웃겨 크크크.", "진짜 웃겨 ㅋㅋㅋ.")
        check(ko, "크 크 크 웃기다", "ㅋㅋㅋ 웃기다")
        check(ko, "크크크크", "크크크크")
        // The user's line wins over the one the app brings.
        check(ko, "하하 그래", "하하 그래")
        check(ko, "하하하 그래", "ㅎㅎㅎ 그래")
        // Brackets and quotation marks.
        check(ko, "회의 괄호 열고 내일 괄호 닫고 참석", "회의 (내일) 참석")
        check(ko, "회의 괄호열고 내일 괄호닫고.", "회의 (내일).")
        check(ko, "대괄호 열고 공지 대괄호 닫고 내일 휴무", "[공지] 내일 휴무")
        check(ko, "꺾쇠 열고 제목 꺽새 닫고", "<제목>")
        check(ko, "그가 따옴표 안녕 따옴표 라고 했다", "그가 \"안녕\" 라고 했다")
        check(ko, "50 퍼센트.", "50%.")
        check(ko, "아이디 골뱅이 지메일", "아이디@지메일")
        check(ko, "안녕 물결", "안녕~")
        check(ko, "첫째. 줄 바꿈. 둘째", "첫째.\n둘째")
        check(ko, "첫째 줄바꿈 둘째", "첫째\n둘째")
        check(ko, "앤드 슬래시 오어", "앤드/오어")
        // The user's words keep a particle; a mark with one is a word.
        check(ko, "쿠버네티스를 디플로이먼트에서 본다", "Kubernetes를 deployment에서 본다")
        check(ko, "쿠버네티스.", "Kubernetes.")
        check(ko, "kubernetes가 죽었어", "Kubernetes가 죽었어")
        check(ko, "퍼센트를 계산", "퍼센트를 계산")
        // English, whatever the capitals.
        check(ko, "That's great exclamation mark. And then", "That's great! And then")
        check(ko, "Really Question Mark", "Really?")
        check(ko, "wait dot dot dot what", "wait... what")
        check(ko, "see open paren note close paren.", "see (note).")
        check(ko, "he said open quote hi close quote.", "he said \"hi\".")
        check(ko, "one new line two", "one\ntwo")
        check(ko, "name at sign example", "name@example")
        check(ko, "a new deadline", "a new deadline")
        check(ko, "오늘 미팅에서 deployment pipeline 얘기했는데", "오늘 미팅에서 deployment pipeline 얘기했는데")

        // Lines turned off, and the other languages.
        val off = Lexicon(listOf(Language.KOREAN, Language.ENGLISH), disabled = setOf("ko:하하", "en:comma"))
        check(off, "하하 comma", "하하 comma")
        check(off, "하하하", "ㅎㅎㅎ")

        // A line of the app the user rewrote: said their way only, joined as before.
        val rewritten = Lexicon(
            listOf(Language.KOREAN, Language.ENGLISH),
            changed = mapOf("ko:쩜쩜쩜" to LexiconEntry("점 세 개", "..."), "ko:크크" to LexiconEntry("크크", "ㅋ")))
        check(rewritten, "글쎄 점 세 개", "글쎄...")
        check(rewritten, "글쎄 쩜쩜쩜", "글쎄 쩜쩜쩜")
        check(rewritten, "웃겨 크크", "웃겨 ㅋ")
        check(rewritten, "안녕 느낌표", "안녕!")

        val es = Lexicon(listOf(Language.SPANISH, Language.FRENCH))
        check(es, "Hola signo de exclamación.", "Hola!")
        check(es, "hola signo de exclamacion", "hola!")
        check(es, "Bonjour point d’exclamation", "Bonjour\u202F!")
        check(es, "Ça va point d'interrogation.", "Ça va\u202F?")
        check(es, "uno coma dos", "uno, dos")
        check(es, "느낌표", "느낌표")

        val de = Lexicon(listOf(Language.GERMAN, Language.DUTCH))
        check(de, "Hallo ausrufezeichen", "Hallo!")
        check(de, "Klammer auf morgen Klammer zu", "(morgen)")
        check(de, "hallo vraagteken", "hallo?")

        check(Lexicon(listOf()), "느낌표", "느낌표")
    }

    @Test
    fun meetingTheField() {
        for ((character, want) in listOf('!' to true, ')' to true, '\n' to true, '@' to true, '\u202F' to true, '(' to false, 'ㅋ' to false)) {
            assertEquals(want, Lexicon.joinsToPrevious(character), "joinsToPrevious $character")
        }
        for ((character, want) in listOf('(' to true, '@' to true, ' ' to true, '\n' to true, ')' to false, '요' to false)) {
            assertEquals(want, Lexicon.joinsToNext(character), "joinsToNext $character")
        }
    }

    private val answer =
        """
        Here is your list -- copy it into Bilingual:

        ```
        쿠버네티스 -> Kubernetes
        - 깃헙 → GitHub
        2. `깃허브` => `GitHub`
        * "kates" -> "k8s"
        post gress -> Postgres
        Kates -> K8s
        a -> b -> c
        no separator here
         ->
        ```
        Let me know if you want more!
        """
            .trimIndent()

    @Test
    fun pastedAnswer() {
        val parsed = LexiconImport.parse(answer).map { "${it.spoken}=${it.written}" }
        assertEquals(
            listOf("쿠버네티스=Kubernetes", "깃헙=GitHub", "깃허브=GitHub", "post gress=Postgres", "Kates=K8s", "a=b -> c"),
            parsed,
        )
        assertTrue(LexiconImport.parse("nothing to see\n\n```\n```").isEmpty())
        val pasted = Lexicon(listOf(Language.KOREAN, Language.ENGLISH), entries = LexiconImport.parse(answer))
        check(pasted, "깃헙에 올린 post gress 설정", "GitHub에 올린 Postgres 설정")
    }

    /** The prompt's own examples come back as lines, and name the languages. */
    @Test
    fun prompt() {
        for (pair in listOf(listOf(Language.KOREAN, Language.ENGLISH), listOf(Language.SPANISH, Language.ENGLISH))) {
            val prompt = LexiconImport.prompt(pair)
            val block = prompt.split("```")
            assertEquals(3, block.size)
            assertTrue(LexiconImport.parse(block[1]).size >= 2)
            assertTrue(prompt.contains(pair[0].displayName))
        }
    }

    /** What the keyboard's Add to dictionary button takes as the misheard word. */
    @Test
    fun corrections() {
        assertEquals(Correction("쿠버네티스를", "", ", ", false), Correction.of(null, "오늘 쿠버네티스를, "))
        assertEquals(Correction("C++", "(", ")", false), Correction.of("", "say (C++)"))
        assertEquals(Correction("post gress", "", " ", true), Correction.of("post gress ", "x"))
        for (none in listOf(null, "", " ", "...", "one\n", "今日はいい天気")) assertEquals(null, Correction.of(null, none), "$none")
        assertEquals(null, Correction.of("two\nlines", null))
        assertEquals(null, Correction.of("a".repeat(41), null))
        assertEquals("天気", Correction.of("天気", null)?.heard)

        fun line(heard: String, written: String) = Correction(heard, "", "", false).entry(written)?.let { "${it.spoken}=${it.written}" }
        assertEquals("쿠버네티스=Kubernetes", line("쿠버네티스를", "Kubernetes를"))
        assertEquals("쿠버네티스=Kubernetes", line("쿠버네티스", " Kubernetes "))
        assertEquals("나는=너는", line("나는", "너는"))
        assertEquals(null, line("same", "same"))
        assertEquals(null, line("same", " "))
    }

    @Test
    fun barButtons() {
        fun list(vararg stored: String) = BarPlacement.list(stored.toList()).map { it.stored }
        assertEquals(BarPlacement.standard, BarPlacement.list(null))
        assertEquals(listOf("paste:left", "dictionary:left", "phrases:off"), list("paste:left", "x:left", "dictionary:left", "paste:right", "phrases"))
        assertEquals(listOf(BarButton.PASTE, BarButton.DICTIONARY), BarPlacement.list(listOf("paste:left", "dictionary:left")).on(BarSide.LEFT))
    }
}
