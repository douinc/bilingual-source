#!/bin/bash
# Compiles Vendor/tinyasr, the speech library behind the TinyASR model.
#   scripts/build-tinyasr.sh android NDK OUT   Gradle runs this: OUT/<abi>/libtinyasr_jni.so
#   scripts/build-tinyasr.sh ios               Xcode runs this: $TARGET_TEMP_DIR/libtinyasr.a
#   scripts/build-tinyasr.sh host OUT          OUT/libtinyasr.a for this computer, for the tests
# Uses rustup if it is installed. Otherwise a Mac gets a pinned one inside build/, which leaves the
# Mac's own tools alone.
set -euo pipefail
RUST=1.92.0
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# Xcode's variables would make Rust compile its own tools for the phone.
unset SDKROOT CC CXX LD CFLAGS LDFLAGS RUSTFLAGS CARGO_BUILD_TARGET

rust() {
  PATH="$PATH:$HOME/.cargo/bin"
  if ! command -v rustup > /dev/null; then
    [ "$(uname)" = Darwin ] || { echo "error: install rustup (https://rustup.rs)" >&2; exit 1; }
    export RUSTUP_HOME="$ROOT/build/rust/rustup" CARGO_HOME="$ROOT/build/rust/cargo"
    PATH="$CARGO_HOME/bin:$PATH"
    if ! command -v rustup > /dev/null; then
      case "$(uname -m)" in
        arm64) host=aarch64-apple-darwin sum=20ef5516c31b1ac2290084199ba77dbbcaa1406c45c1d978ca68558ef5964ef5 ;;
        *) host=x86_64-apple-darwin sum=9c331076f62b4d0edeae63d9d1c9442d5fe39b37b05025ec8d41c5ed35486496 ;;
      esac
      mkdir -p "$ROOT/build/rust"
      curl -fsSLo "$ROOT/build/rust/rustup-init" "https://static.rust-lang.org/rustup/archive/1.28.2/$host/rustup-init"
      echo "$sum  $ROOT/build/rust/rustup-init" | shasum -a 256 -c - > /dev/null
      chmod +x "$ROOT/build/rust/rustup-init"
      "$ROOT/build/rust/rustup-init" -y -q --no-modify-path --profile minimal --default-toolchain none
    fi
  fi
  local missing=()
  for target in "$@"; do
    dir="$(rustup run "$RUST" rustc --print target-libdir --target "$target" 2> /dev/null || true)"
    [ -n "$dir" ] && [ -d "$dir" ] || missing+=("$target")
  done
  [ ${#missing[@]} = 0 ] ||
    rustup toolchain install "$RUST" --no-self-update --profile minimal $(printf -- '-t %s ' "${missing[@]}")
}

library() { # TARGET FOLDER: prints the path of the static library
  rustup run "$RUST" cargo rustc --quiet --release --features c-api --crate-type staticlib \
    --manifest-path "$ROOT/Vendor/tinyasr/Cargo.toml" --target "$1" --target-dir "$2" >&2
  echo "$2/$1/release/libtinyasr.a"
}

case "${1:-}" in
  android)
    NDK="${2:?the NDK folder}" OUT="${3:?the folder to write to}"
    rust aarch64-linux-android x86_64-linux-android
    BIN="$(echo "$NDK"/toolchains/llvm/prebuilt/*/bin)"
    for pair in arm64-v8a:aarch64-linux-android x86_64:x86_64-linux-android; do
      abi="${pair%%:*}" target="${pair#*:}"
      lib="$(library "$target" "$OUT/../tinyasr-rust")"
      mkdir -p "$OUT/$abi"
      "$BIN/clang" --target="${target}28" -shared -fPIC -O2 -Wall -Werror -fvisibility=hidden -s \
        -Wl,--exclude-libs,ALL -Wl,--gc-sections -Wl,--no-undefined -Wl,-z,max-page-size=16384 \
        -I "$ROOT/Vendor/tinyasr/include" "$ROOT/android/app/src/main/cpp/tinyasr_jni.c" "$lib" \
        -lm -ldl -llog -o "$OUT/$abi/libtinyasr_jni.so"
    done
    ;;
  ios)
    : "${TARGET_TEMP_DIR:?Xcode sets this}"
    targets=()
    for arch in $ARCHS; do
      case "$PLATFORM_NAME-$arch" in
        iphoneos-arm64) targets+=(aarch64-apple-ios) ;;
        iphonesimulator-arm64) targets+=(aarch64-apple-ios-sim) ;;
        iphonesimulator-x86_64) targets+=(x86_64-apple-ios) ;;
        *) echo "error: TinyASR is not built for $PLATFORM_NAME $arch" >&2; exit 1 ;;
      esac
    done
    rust "${targets[@]}"
    libs=()
    for target in "${targets[@]}"; do libs+=("$(library "$target" "${OBJROOT:-$TARGET_TEMP_DIR}/tinyasr-rust")"); done
    mkdir -p "$TARGET_TEMP_DIR"
    if [ ${#libs[@]} = 1 ]; then cp "${libs[0]}" "$TARGET_TEMP_DIR/libtinyasr.a"
    else lipo -create "${libs[@]}" -output "$TARGET_TEMP_DIR/libtinyasr.a"; fi
    ;;
  host)
    OUT="${2:?the folder to write to}"
    host="$(uname -m | sed 's/arm64/aarch64/')-$([ "$(uname)" = Darwin ] && echo apple-darwin || echo unknown-linux-gnu)"
    rust "$host"
    mkdir -p "$OUT"
    cp "$(library "$host" "$OUT/tinyasr-rust")" "$OUT/libtinyasr.a"
    ;;
  *) sed -n '2,7p' "$0"; exit 1 ;;
esac
