#!/bin/sh
# Checks the space bar's trackpad on the Mac, without a simulator: the gesture and the
# cursor's moves along and across rows.
set -e
cd "$(dirname "$0")/.."
mkdir -p build
cp scripts/tests/trackpad_main.swift build/main.swift
swiftc -O Keyboard/Trackpad.swift build/main.swift -o build/trackpad-test
build/trackpad-test
