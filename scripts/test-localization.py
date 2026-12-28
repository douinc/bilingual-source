"""Check app and keyboard localization coverage without platform build tools."""
import json
import re
from pathlib import Path
from xml.etree import ElementTree

root = Path(__file__).resolve().parents[1]
main = root / "android/app/src/main"
tags = set("en ko ja zh-Hans zh-Hant es fr de it pt nl ar el pl vi".split())
for source in [root / "Shared/UIStrings.swift", next(main.rglob("InterfaceLanguage.kt"))]:
    choices = next(line for line in source.read_text().splitlines() if " choices = " in line)
    assert set(re.findall(r'"([^"]+)"', choices)) == tags, source

for name in ("InfoPlist", "Localizable"):
    catalog = json.loads((root / f"Shared/{name}.xcstrings").read_text())
    assert catalog["sourceLanguage"] == "en"
    for key, entry in catalog["strings"].items():
        values = entry["localizations"]
        assert set(values) == tags, (key, tags ^ set(values))
        for tag, value in values.items():
            assert value["stringUnit"]["value"].strip(), (tag, key)
    if name == "InfoPlist":
        assert {"NSMicrophoneUsageDescription", "NSSpeechRecognitionUsageDescription"} <= catalog["strings"].keys()

swift = {key for folder in ("App", "Keyboard", "Shared")
         for path in (root / folder).rglob("*.swift")
         for key in re.findall(r'UIStrings\.text\("([^"]+)"', path.read_text())}
assert swift == catalog["strings"].keys(), swift ^ catalog["strings"].keys()

kotlin = {key for path in main.rglob("*.kt")
          for key in re.findall(r'R\.string\.(ui_\w+)', path.read_text())}
for tag in tags:
    suffix = {"en": "", "zh-Hans": "-b+zh+Hans", "zh-Hant": "-b+zh+Hant"}.get(tag, "-" + tag)
    entries = ElementTree.parse(main / f"res/values{suffix}/interface.xml").getroot()
    keys = {item.attrib["name"] for item in entries}
    assert keys == kotlin, (tag, keys ^ kotlin)
    assert len(keys) == len(entries) and all((item.text or "").strip() for item in entries), tag
print(f"{len(tags)} locales verified for {len(swift)} iOS strings, iOS permissions and {len(kotlin)} Android strings")
