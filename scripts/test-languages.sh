#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p build
out=$(mktemp -d "$PWD/build/languages.XXXXXXXX")
trap 'rm -rf "$out"' EXIT
cp scripts/tests/language_main.swift "$out/main.swift"
swiftc Shared/Language.swift Keyboard/KeyboardLayout.swift "$out/main.swift" -o "$out/check"
"$out/check"
