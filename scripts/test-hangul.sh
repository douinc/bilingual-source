#!/bin/sh
# Checks the Hangul composer on the Mac, without a simulator.
set -e
cd "$(dirname "$0")/.."
mkdir -p build
cp scripts/tests/hangul_main.swift build/main.swift
swiftc -O Keyboard/Hangul.swift build/main.swift -o build/hangul-test
build/hangul-test
