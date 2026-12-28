#!/usr/bin/env bash
# Optional first argument is the original q8 cohere_encoder.mlmodelc/weights/weight.bin.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
work=$(mktemp -d "$PWD/build/short10.XXXXXXXX")
trap 'find "$work" -depth -delete' EXIT
cp scripts/tests/short10_main.swift "$work/main.swift"
swiftc Shared/Short10.swift "$work/main.swift" -o "$work/check"
"$work/check" "$work" "$@"
check_digest() {
    printf '%s  %s\n' "$1" "$2" | shasum -a 256 -c -
}
check_digest d04de82072899f76761b974214983b50eb2cca644a786a0dd798e6bb065f9dfe Resources/Short10Graph.bin
check_digest 39d7b825350e6086529cc5aff5b360278262876130399d327bf47947281669bb Resources/Short10Manifest.json
if [[ $# == 1 ]]; then
    check_digest 6c7432dab450c7ada136c3b7efaceaac68cbddfba32c0cf664b07e79c8229475 "$1"
    check_digest 237a1f5967008b6b29f8851169d4506f41bb24fda2c0315a3992d14c0b3687c4 "$work/weight.bin"
fi
