package so.dou.bilingual.core

// Mirrors App/Passage.swift.

/**
 * Lines of poems and novels for the speed challenge. Every author died more than 70 years ago:
 * their words are in the public domain. Keep both platforms the same.
 */
data class Passage(val text: String, val source: String) {
    companion object {
        /** Three in each of the pair's languages, the first language's and the second's in turns. */
        fun all(pair: List<Language>): List<Passage> {
            val lists = pair.map(::of)
            return (0 until 3).flatMap { index -> lists.map { it[index] } }
        }

        private fun of(language: Language): List<Passage> =
            when (language) {
                Language.KOREAN -> listOf(
                    Passage("죽는 날까지 하늘을 우러러\n한 점 부끄럼이 없기를,\n잎새에 이는 바람에도\n나는 괴로워했다.",
                        "윤동주, 「서시」"),
                    Passage("나 보기가 역겨워\n가실 때에는\n말없이 고이 보내 드리우리다",
                        "김소월, 「진달래꽃」"),
                    Passage("내 고장 칠월은\n청포도가 익어 가는 시절\n이 마을 전설이 주저리주저리 열리고",
                        "이육사, 「청포도」"),
                )
                Language.ENGLISH -> listOf(
                    Passage("Shall I compare thee to a summer's day?\nThou art more lovely and more temperate.",
                        "William Shakespeare, Sonnet 18"),
                    Passage("Hope is the thing with feathers\nThat perches in the soul,\nAnd sings the tune without the words,\nAnd never stops at all.",
                        "Emily Dickinson"),
                    Passage("It is a truth universally acknowledged, that a single man in possession of a good fortune, must be in want of a wife.",
                        "Jane Austen, Pride and Prejudice"),
                )
                Language.SPANISH -> listOf(
                    Passage("Caminante, son tus huellas\nel camino y nada más;\ncaminante, no hay camino,\nse hace camino al andar.",
                        "Antonio Machado, Proverbios y cantares"),
                    Passage("En un lugar de la Mancha, de cuyo nombre no quiero acordarme, no ha mucho tiempo que vivía un hidalgo",
                        "Miguel de Cervantes, Don Quijote"),
                    Passage("Volverán las oscuras golondrinas\nen tu balcón sus nidos a colgar",
                        "Gustavo Adolfo Bécquer, Rimas"),
                )
                Language.FRENCH -> listOf(
                    Passage("Demain, dès l'aube, à l'heure où blanchit la campagne,\nJe partirai. Vois-tu, je sais que tu m'attends.",
                        "Victor Hugo, Les Contemplations"),
                    Passage("Il pleure dans mon cœur\nComme il pleut sur la ville ;\nQuelle est cette langueur\nQui pénètre mon cœur ?",
                        "Paul Verlaine, Romances sans paroles"),
                    Passage("Maître Corbeau, sur un arbre perché,\nTenait en son bec un fromage.",
                        "Jean de La Fontaine, Fables"),
                )
                Language.GERMAN -> listOf(
                    Passage("Wer reitet so spät durch Nacht und Wind?\nEs ist der Vater mit seinem Kind.",
                        "Johann Wolfgang von Goethe, Erlkönig"),
                    Passage("Ich weiß nicht, was soll es bedeuten,\nDass ich so traurig bin;\nEin Märchen aus alten Zeiten,\nDas kommt mir nicht aus dem Sinn.",
                        "Heinrich Heine, Die Lore-Ley"),
                    Passage("Herr: es ist Zeit. Der Sommer war sehr groß.\nLeg deinen Schatten auf die Sonnenuhren",
                        "Rainer Maria Rilke, Herbsttag"),
                )
                Language.ITALIAN -> listOf(
                    Passage("Nel mezzo del cammin di nostra vita\nmi ritrovai per una selva oscura,\nché la diritta via era smarrita.",
                        "Dante Alighieri, Inferno"),
                    Passage("Sempre caro mi fu quest'ermo colle,\ne questa siepe, che da tanta parte\ndell'ultimo orizzonte il guardo esclude.",
                        "Giacomo Leopardi, L'infinito"),
                    Passage("Quel ramo del lago di Como, che volge a mezzogiorno, tra due catene non interrotte di monti",
                        "Alessandro Manzoni, I promessi sposi"),
                )
                Language.PORTUGUESE -> listOf(
                    Passage("O poeta é um fingidor.\nFinge tão completamente\nQue chega a fingir que é dor\nA dor que deveras sente.",
                        "Fernando Pessoa, Autopsicografia"),
                    Passage("Amor é fogo que arde sem se ver;\nÉ ferida que dói e não se sente;\nÉ um contentamento descontente",
                        "Luís de Camões"),
                    Passage("Minha terra tem palmeiras,\nOnde canta o Sabiá;\nAs aves, que aqui gorjeiam,\nNão gorjeiam como lá.",
                        "Gonçalves Dias, Canção do exílio"),
                )
                Language.DUTCH -> listOf(
                    Passage("Denkend aan Holland\nzie ik brede rivieren\ntraag door oneindig\nlaagland gaan",
                        "Hendrik Marsman, Herinnering aan Holland"),
                    Passage("Een nieuwe lente en een nieuw geluid:\nIk wil dat dit lied klinkt als het gefluit",
                        "Herman Gorter, Mei"),
                    Passage("Ik ben makelaar in koffie, en woon op de Lauriergracht",
                        "Multatuli, Max Havelaar"),
                )
                Language.ARABIC -> listOf(
                    Passage("على قدر أهل العزم تأتي العزائم\nوتأتي على قدر الكرام المكارم",
                        "المتنبي"),
                    Passage("قفا نبك من ذكرى حبيب ومنزل\nبسقط اللوى بين الدخول فحومل",
                        "امرؤ القيس، المعلقة"),
                    Passage("إذا الشعب يوما أراد الحياة\nفلا بد أن يستجيب القدر",
                        "أبو القاسم الشابي، إرادة الحياة"),
                )
                Language.GREEK -> listOf(
                    Passage("Σα βγεις στον πηγαιμό για την Ιθάκη,\nνα εύχεσαι νάναι μακρύς ο δρόμος,\nγεμάτος περιπέτειες, γεμάτος γνώσεις.",
                        "Κ. Π. Καβάφης, Ιθάκη"),
                    Passage("Σε γνωρίζω από την κόψη\nτου σπαθιού την τρομερή,\nσε γνωρίζω από την όψη\nπου με βία μετράει τη γη.",
                        "Διονύσιος Σολωμός, Ύμνος εις την Ελευθερίαν"),
                    Passage("Αρχαίο Πνεύμα αθάνατο, αγνέ πατέρα\nτου ωραίου, του μεγάλου και τ' αληθινού",
                        "Κωστής Παλαμάς, Ολυμπιακός Ύμνος"),
                )
                Language.POLISH -> listOf(
                    Passage("Litwo! Ojczyzno moja! ty jesteś jak zdrowie;\nIle cię trzeba cenić, ten tylko się dowie,\nKto cię stracił.",
                        "Adam Mickiewicz, Pan Tadeusz"),
                    Passage("Gościu, siądź pod mym liściem, a odpoczni sobie!\nNie dojdzie cię tu słońce, przyrzekam ja tobie",
                        "Jan Kochanowski, Na lipę"),
                    Passage("Stoi na stacji lokomotywa,\nCiężka, ogromna i pot z niej spływa",
                        "Julian Tuwim, Lokomotywa"),
                )
                Language.VIETNAMESE -> listOf(
                    Passage("Trăm năm trong cõi người ta,\nChữ tài chữ mệnh khéo là ghét nhau.",
                        "Nguyễn Du, Truyện Kiều"),
                    Passage("Bước tới Đèo Ngang bóng xế tà,\nCỏ cây chen đá, lá chen hoa.",
                        "Bà Huyện Thanh Quan, Qua Đèo Ngang"),
                    Passage("Ao thu lạnh lẽo nước trong veo,\nMột chiếc thuyền câu bé tẻo teo.",
                        "Nguyễn Khuyến, Thu điếu"),
                )
                Language.JAPANESE -> listOf(
                    Passage("吾輩は猫である。名前はまだ無い。どこで生れたかとんと見当がつかぬ。",
                        "夏目漱石『吾輩は猫である』"),
                    Passage("メロスは激怒した。必ず、かの邪智暴虐の王を除かなければならぬと決意した。",
                        "太宰治『走れメロス』"),
                    Passage("雨にも負けず、風にも負けず、雪にも夏の暑さにも負けぬ、丈夫な体を持ち",
                        "宮沢賢治「雨ニモマケズ」"),
                )
                Language.CHINESE -> listOf(
                    Passage("床前明月光，疑是地上霜。\n举头望明月，低头思故乡。",
                        "李白《静夜思》"),
                    Passage("春眠不觉晓，处处闻啼鸟。\n夜来风雨声，花落知多少。",
                        "孟浩然《春晓》"),
                    Passage("白日依山尽，黄河入海流。\n欲穷千里目，更上一层楼。",
                        "王之涣《登鹳雀楼》"),
                )
            }
    }
}
