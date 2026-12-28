#!/bin/sh
# Checks the dictionary (spoken words written as something else) on the Mac.
set -e
cd "$(dirname "$0")/.."
mkdir -p build
cp scripts/tests/lexicon_main.swift build/main.swift
swiftc -O Shared/Language.swift Shared/Lexicon.swift Shared/EmojiCatalog.swift Shared/EmojiData.swift Shared/EmojiGame.swift Shared/Correction.swift Shared/BarPlacement.swift App/LexiconImport.swift App/EmojiDeck.swift App/Passage.swift build/main.swift -o build/lexicon-test
build/lexicon-test
