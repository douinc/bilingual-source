#!/bin/sh
# Checks the replays of the games and writes sample GIFs to build/replay, on a booted Simulator.
set -e
cd "$(dirname "$0")/.."
mkdir -p build/replay
cp scripts/tests/replay_main.swift build/replay/main.swift
xcrun --sdk iphonesimulator swiftc -O -target "$(uname -m)-apple-ios26.0-simulator" \
  Shared/Language.swift Shared/Lexicon.swift Shared/EmojiCatalog.swift Shared/EmojiData.swift Shared/Haptics.swift \
  Shared/UIStrings.swift Shared/AppGroup.swift Shared/BarPlacement.swift App/Passage.swift App/Replay.swift \
  App/Views/GardenStyle.swift App/Views/ReplayCard.swift build/replay/main.swift -o build/replay/test
xcrun simctl spawn booted "$PWD/build/replay/test" "$PWD/build/replay"
