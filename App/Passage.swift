import Foundation

/// Lines of poems and novels for the speed challenge. Every author died more than 70 years ago:
/// their words are in the public domain. Keep both platforms the same.
struct Passage: Equatable {
    let text: String
    let source: String

    /// Three in each of the pair's languages, the first language's and the second's in turns.
    static func all(for pair: [Language]) -> [Passage] {
        let lists = pair.map(of)
        return (0..<3).flatMap { index in lists.map { $0[index] } }
    }

    private static func of(_ language: Language) -> [Passage] {
        switch language {
        case .korean:
            return [
                Passage(text: "죽는 날까지 하늘을 우러러\n한 점 부끄럼이 없기를,\n잎새에 이는 바람에도\n나는 괴로워했다.",
                        source: "윤동주, 「서시」"),
                Passage(text: "나 보기가 역겨워\n가실 때에는\n말없이 고이 보내 드리우리다",
                        source: "김소월, 「진달래꽃」"),
                Passage(text: "내 고장 칠월은\n청포도가 익어 가는 시절\n이 마을 전설이 주저리주저리 열리고",
                        source: "이육사, 「청포도」"),
            ]
        case .english:
            return [
                Passage(text: "Shall I compare thee to a summer's day?\nThou art more lovely and more temperate.",
                        source: "William Shakespeare, Sonnet 18"),
                Passage(text: "Hope is the thing with feathers\nThat perches in the soul,\nAnd sings the tune without the words,\nAnd never stops at all.",
                        source: "Emily Dickinson"),
                Passage(text: "It is a truth universally acknowledged, that a single man in possession of a good fortune, must be in want of a wife.",
                        source: "Jane Austen, Pride and Prejudice"),
            ]
        case .spanish:
            return [
                Passage(text: "Caminante, son tus huellas\nel camino y nada más;\ncaminante, no hay camino,\nse hace camino al andar.",
                        source: "Antonio Machado, Proverbios y cantares"),
                Passage(text: "En un lugar de la Mancha, de cuyo nombre no quiero acordarme, no ha mucho tiempo que vivía un hidalgo",
                        source: "Miguel de Cervantes, Don Quijote"),
                Passage(text: "Volverán las oscuras golondrinas\nen tu balcón sus nidos a colgar",
                        source: "Gustavo Adolfo Bécquer, Rimas"),
            ]
        case .french:
            return [
                Passage(text: "Demain, dès l'aube, à l'heure où blanchit la campagne,\nJe partirai. Vois-tu, je sais que tu m'attends.",
                        source: "Victor Hugo, Les Contemplations"),
                Passage(text: "Il pleure dans mon cœur\nComme il pleut sur la ville ;\nQuelle est cette langueur\nQui pénètre mon cœur ?",
                        source: "Paul Verlaine, Romances sans paroles"),
                Passage(text: "Maître Corbeau, sur un arbre perché,\nTenait en son bec un fromage.",
                        source: "Jean de La Fontaine, Fables"),
            ]
        case .german:
            return [
                Passage(text: "Wer reitet so spät durch Nacht und Wind?\nEs ist der Vater mit seinem Kind.",
                        source: "Johann Wolfgang von Goethe, Erlkönig"),
                Passage(text: "Ich weiß nicht, was soll es bedeuten,\nDass ich so traurig bin;\nEin Märchen aus alten Zeiten,\nDas kommt mir nicht aus dem Sinn.",
                        source: "Heinrich Heine, Die Lore-Ley"),
                Passage(text: "Herr: es ist Zeit. Der Sommer war sehr groß.\nLeg deinen Schatten auf die Sonnenuhren",
                        source: "Rainer Maria Rilke, Herbsttag"),
            ]
        case .italian:
            return [
                Passage(text: "Nel mezzo del cammin di nostra vita\nmi ritrovai per una selva oscura,\nché la diritta via era smarrita.",
                        source: "Dante Alighieri, Inferno"),
                Passage(text: "Sempre caro mi fu quest'ermo colle,\ne questa siepe, che da tanta parte\ndell'ultimo orizzonte il guardo esclude.",
                        source: "Giacomo Leopardi, L'infinito"),
                Passage(text: "Quel ramo del lago di Como, che volge a mezzogiorno, tra due catene non interrotte di monti",
                        source: "Alessandro Manzoni, I promessi sposi"),
            ]
        case .portuguese:
            return [
                Passage(text: "O poeta é um fingidor.\nFinge tão completamente\nQue chega a fingir que é dor\nA dor que deveras sente.",
                        source: "Fernando Pessoa, Autopsicografia"),
                Passage(text: "Amor é fogo que arde sem se ver;\nÉ ferida que dói e não se sente;\nÉ um contentamento descontente",
                        source: "Luís de Camões"),
                Passage(text: "Minha terra tem palmeiras,\nOnde canta o Sabiá;\nAs aves, que aqui gorjeiam,\nNão gorjeiam como lá.",
                        source: "Gonçalves Dias, Canção do exílio"),
            ]
        case .dutch:
            return [
                Passage(text: "Denkend aan Holland\nzie ik brede rivieren\ntraag door oneindig\nlaagland gaan",
                        source: "Hendrik Marsman, Herinnering aan Holland"),
                Passage(text: "Een nieuwe lente en een nieuw geluid:\nIk wil dat dit lied klinkt als het gefluit",
                        source: "Herman Gorter, Mei"),
                Passage(text: "Ik ben makelaar in koffie, en woon op de Lauriergracht",
                        source: "Multatuli, Max Havelaar"),
            ]
        case .arabic:
            return [
                Passage(text: "على قدر أهل العزم تأتي العزائم\nوتأتي على قدر الكرام المكارم",
                        source: "المتنبي"),
                Passage(text: "قفا نبك من ذكرى حبيب ومنزل\nبسقط اللوى بين الدخول فحومل",
                        source: "امرؤ القيس، المعلقة"),
                Passage(text: "إذا الشعب يوما أراد الحياة\nفلا بد أن يستجيب القدر",
                        source: "أبو القاسم الشابي، إرادة الحياة"),
            ]
        case .greek:
            return [
                Passage(text: "Σα βγεις στον πηγαιμό για την Ιθάκη,\nνα εύχεσαι νάναι μακρύς ο δρόμος,\nγεμάτος περιπέτειες, γεμάτος γνώσεις.",
                        source: "Κ. Π. Καβάφης, Ιθάκη"),
                Passage(text: "Σε γνωρίζω από την κόψη\nτου σπαθιού την τρομερή,\nσε γνωρίζω από την όψη\nπου με βία μετράει τη γη.",
                        source: "Διονύσιος Σολωμός, Ύμνος εις την Ελευθερίαν"),
                Passage(text: "Αρχαίο Πνεύμα αθάνατο, αγνέ πατέρα\nτου ωραίου, του μεγάλου και τ' αληθινού",
                        source: "Κωστής Παλαμάς, Ολυμπιακός Ύμνος"),
            ]
        case .polish:
            return [
                Passage(text: "Litwo! Ojczyzno moja! ty jesteś jak zdrowie;\nIle cię trzeba cenić, ten tylko się dowie,\nKto cię stracił.",
                        source: "Adam Mickiewicz, Pan Tadeusz"),
                Passage(text: "Gościu, siądź pod mym liściem, a odpoczni sobie!\nNie dojdzie cię tu słońce, przyrzekam ja tobie",
                        source: "Jan Kochanowski, Na lipę"),
                Passage(text: "Stoi na stacji lokomotywa,\nCiężka, ogromna i pot z niej spływa",
                        source: "Julian Tuwim, Lokomotywa"),
            ]
        case .vietnamese:
            return [
                Passage(text: "Trăm năm trong cõi người ta,\nChữ tài chữ mệnh khéo là ghét nhau.",
                        source: "Nguyễn Du, Truyện Kiều"),
                Passage(text: "Bước tới Đèo Ngang bóng xế tà,\nCỏ cây chen đá, lá chen hoa.",
                        source: "Bà Huyện Thanh Quan, Qua Đèo Ngang"),
                Passage(text: "Ao thu lạnh lẽo nước trong veo,\nMột chiếc thuyền câu bé tẻo teo.",
                        source: "Nguyễn Khuyến, Thu điếu"),
            ]
        case .japanese:
            return [
                Passage(text: "吾輩は猫である。名前はまだ無い。どこで生れたかとんと見当がつかぬ。",
                        source: "夏目漱石『吾輩は猫である』"),
                Passage(text: "メロスは激怒した。必ず、かの邪智暴虐の王を除かなければならぬと決意した。",
                        source: "太宰治『走れメロス』"),
                Passage(text: "雨にも負けず、風にも負けず、雪にも夏の暑さにも負けぬ、丈夫な体を持ち",
                        source: "宮沢賢治「雨ニモマケズ」"),
            ]
        case .chinese:
            return [
                Passage(text: "床前明月光，疑是地上霜。\n举头望明月，低头思故乡。",
                        source: "李白《静夜思》"),
                Passage(text: "春眠不觉晓，处处闻啼鸟。\n夜来风雨声，花落知多少。",
                        source: "孟浩然《春晓》"),
                Passage(text: "白日依山尽，黄河入海流。\n欲穷千里目，更上一层楼。",
                        source: "王之涣《登鹳雀楼》"),
            ]
        }
    }
}
