#!/usr/bin/env python3
"""Writes the voice emoji of all 14 dictation languages for iOS and Android.

    scripts/emoji.py            # downloads the pinned Unicode data into build/emoji-cache

Sources: Unicode's emoji list (which emoji, in which order and group), CLDR's names of
them in each language, and the files in scripts/emoji/:

- curated.tsv: phrases written by hand. They come first; the first one is shown and is
  the id a user's edit is saved under, so it must not change.
- popular.txt: the emoji Learnmoji teaches first.
- riddles.txt: the sequences to read aloud.

Output: Shared/EmojiData.swift and android/core/src/main/resources/emoji/. Both hold the
same text: a line `#<group>` starts a group, a line `<emoji>\t<phrase>|<phrase>` is one
emoji with the ways to say it.
"""
import json
import re
import sys
import tarfile
import unicodedata
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / "build/emoji-cache"
CLDR = "49.0.0"
EMOJI = "16.0"
SOURCES = {
    "annotations.tgz": f"https://registry.npmjs.org/cldr-annotations-full/-/cldr-annotations-full-{CLDR}.tgz",
    "derived.tgz": f"https://registry.npmjs.org/cldr-annotations-derived-full/-/cldr-annotations-derived-full-{CLDR}.tgz",
    "emoji-test.txt": f"https://unicode.org/Public/emoji/{EMOJI}/emoji-test.txt",
}
LANGUAGES = "ko en es fr de it pt nl ar el pl vi ja zh".split()
# How a name becomes a command. Kept in step with EmojiCatalog on both platforms.
COMMAND = {
    "ko": "{} 이모지", "en": "{} emoji", "es": "emoji de {}", "fr": "émoji {}", "de": "{} Emoji",
    "it": "emoji {}", "pt": "emoji de {}", "nl": "{} emoji", "ar": "إيموجي {}", "el": "emoji {}",
    "pl": "emoji {}", "vi": "emoji {}", "ja": "{}の絵文字", "zh": "{}表情",
}
FLAG = {
    "ko": "{} 국기", "en": "{} flag", "es": "bandera de {}", "fr": "drapeau {}", "de": "Flagge {}",
    "it": "bandiera {}", "pt": "bandeira {}", "nl": "vlag {}", "ar": "علم {}", "el": "σημαία {}",
    "pl": "flaga {}", "vi": "cờ {}", "ja": "{}の旗", "zh": "{}国旗",
}
GROUPS = [
    "Smileys & Emotion", "People & Body", "Animals & Nature", "Food & Drink", "Travel & Places",
    "Activities", "Objects", "Symbols", "Flags",
]
# EmojiCatalog.maxWords on both platforms.
MAX_WORDS = 10
SKIN = {chr(point) for point in range(0x1F3FB, 0x1F400)}


def fetch():
    CACHE.mkdir(parents=True, exist_ok=True)
    for name, url in SOURCES.items():
        target = CACHE / name
        if not target.exists():
            print("fetching", url)
            urllib.request.urlretrieve(url, target)


def names(archive, folder, section, language):
    with tarfile.open(CACHE / archive) as tar:
        data = json.load(tar.extractfile(f"package/{folder}/{language}/annotations.json"))
    return {key.replace("\ufe0f", ""): value["tts"][0]
            for key, value in data[section]["annotations"].items() if value.get("tts")}


def emoji_list():
    """(symbol, group index) of every emoji a keyboard offers, without skin tones."""
    group, out = None, []
    for line in (CACHE / "emoji-test.txt").read_text().splitlines():
        if line.startswith("# group:"):
            name = line.split(":", 1)[1].strip()
            group = GROUPS.index(name) if name in GROUPS else None
        elif group is not None and "; fully-qualified" in line:
            symbol = "".join(chr(int(point, 16)) for point in line.split(";")[0].split())
            if not SKIN & set(symbol):
                out.append((symbol, group))
    return out


def clean(name):
    """A name as someone would say it: no brackets, colons or quotation marks."""
    name = re.sub(r"[“”\"«»„‟()（）:：,،、!?¡¿;]", " ", name.replace("\u202f", " ").replace("\u00a0", " "))
    return " ".join(name.split())


def key(phrase):
    """As Lexicon.normalize does, closely enough to tell two phrases apart."""
    folded = unicodedata.normalize("NFD", phrase.replace("’", "'").casefold())
    folded = "".join(c for c in folded if unicodedata.category(c) != "Mn")
    return unicodedata.normalize("NFC", " ".join(folded.split()))


def table(language, emoji, curated):
    base = names("annotations.tgz", "annotations", "annotations", language)
    derived = names("derived.tgz", "annotationsDerived", "annotationsDerived", language)
    taken, lines, group = {}, [], None
    for (_, symbol), phrases in curated.items():
        for phrase in phrases:
            taken[key(phrase)] = symbol
    for symbol, index in emoji:
        bare = symbol.replace("\ufe0f", "")
        phrases = list(curated.get((language, symbol), []))
        name = base.get(bare)
        if name is None and GROUPS[index] == "Flags" and re.search("[:：]", derived.get(bare, "")):
            name = FLAG[language].format(clean(re.split("[:：]", derived[bare], maxsplit=1)[1]))
        if name and clean(name):
            spoken = [COMMAND[language].format(clean(name))]
            if "-" in spoken[0]:
                spoken.append(spoken[0].replace("-", " "))
            for phrase in spoken:
                # Lexicon looks at most MAX_WORDS words ahead.
                # A full stop inside a name ("EE. UU.") is not told from the model's own.
                if len(phrase.split()) > MAX_WORDS or "." in phrase or "&" in phrase:
                    continue
                if taken.setdefault(key(phrase), symbol) == symbol and key(phrase) not in map(key, phrases):
                    phrases.append(phrase)
        if not phrases:
            continue
        if index != group:
            group = index
            lines.append(f"#{index}")
        assert not any(c in phrase for phrase in phrases for c in "|\t\n\\\""), phrases
        lines.append(symbol + "\t" + "|".join(phrases))
    return lines


def symbols(path):
    return [line.split() for line in (ROOT / "scripts/emoji" / path).read_text().splitlines()
            if line.strip() and not line.startswith("#")]


def main():
    fetch()
    emoji = emoji_list()
    curated = {}
    for line in (ROOT / "scripts/emoji/curated.tsv").read_text().splitlines():
        if line.strip() and not line.startswith("#"):
            language, symbol, phrases = line.split("\t")
            curated[(language, symbol)] = phrases.split("|")
    tables = {language: table(language, emoji, {k: v for k, v in curated.items() if k[0] == language})
              for language in LANGUAGES}
    popular = [symbol for line in symbols("popular.txt") for symbol in line]
    riddles = symbols("riddles.txt")
    assert len(set(popular)) == len(popular), "popular.txt repeats an emoji"
    for language, lines in tables.items():
        known = {line.split("\t")[0] for line in lines}
        missing = [s for s in popular + [s for riddle in riddles for s in riddle] if s not in known]
        assert not missing, (language, missing)
        print(language, len(known), "emoji")

    resources = ROOT / "android/core/src/main/resources/emoji"
    resources.mkdir(parents=True, exist_ok=True)
    texts = {language: "\n".join(lines) for language, lines in tables.items()}
    texts["popular"] = " ".join(popular)
    texts["riddles"] = "\n".join(" ".join(riddle) for riddle in riddles)
    for name, text in texts.items():
        (resources / f"{name}.txt").write_text(text + "\n")

    swift = ["// Generated by scripts/emoji.py from Unicode CLDR " + CLDR + " and scripts/emoji/. Do not edit.",
             "", "enum EmojiData {",
             "    static func table(_ code: String) -> String {", "        switch code {"]
    swift += [f'        case "{language}": return {language}' for language in LANGUAGES]
    swift += ['        default: return ""', "        }", "    }", ""]
    for name, text in texts.items():
        swift += [f'    {"static" if name in ("popular", "riddles") else "private static"} let {name} = """', text, '"""', ""]
    swift[-1] = "}"
    (ROOT / "Shared/EmojiData.swift").write_text("\n".join(swift) + "\n")


if __name__ == "__main__":
    sys.exit(main())
