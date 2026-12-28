#!/bin/sh
# Checks the TinyASR engine on this computer (a Mac or Linux) with the app's test clips. Models are
# kept in build/tinyasr-models/TinyASR, about 76 MB, fetched the first time.
set -eu
cd "$(dirname "$0")/.."
out=build/tinyasr-test models=build/tinyasr-models
mkdir -p "$out" "$models/TinyASR"
for name in ko.tzf en-es-it-pt.tzf silero_vad.onnx tinylid.bin; do
  [ -e "$models/TinyASR/$name" ] && continue
  curl -fsSL "https://huggingface.co/buckets/douinc/TinyASR-bucket/resolve/models/$name.gz" | gunzip > "$models/TinyASR/$name.part"
  mv "$models/TinyASR/$name.part" "$models/TinyASR/$name"
done
scripts/build-tinyasr.sh host "$out"
cp scripts/tests/tinyasr_main.swift "$out/main.swift"
sed -n '/^enum LanguageMode/,/^}/p' Shared/AppGroup.swift > "$out/LanguageMode.swift"
swiftc -O -I Vendor/tinyasr/include Shared/Language.swift Shared/TinyASR.swift App/Engines/TinyEngine.swift \
  "$out/LanguageMode.swift" "$out/main.swift" -L "$out" -ltinyasr -o "$out/check"
"$out/check" "$models" Resources/BenchClips

# The same through Android's bridge, on this computer's Java: scripts/test-tinyasr.sh android
[ "${1:-}" = android ] || exit 0
java="${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(command -v javac)")")")}"
case "$(uname)" in Darwin) md=darwin lib=libtinyasr_jni.dylib ;; *) md=linux lib=libtinyasr_jni.so ;; esac
cc -shared -fPIC -O2 -Wall -Werror -I "$java/include" -I "$java/include/$md" -I Vendor/tinyasr/include \
  android/app/src/main/cpp/tinyasr_jni.c "$out/libtinyasr.a" -lm -lpthread -o "$out/$lib"
root="$PWD"
cd android
./gradlew :app:testDebugUnitTest --tests '*TinyAsrTest' -PtinyasrLib="$root/$out" -PtinyasrModels="$root/$models/TinyASR"
