# TinyASR

`src/`, `include/*.h`, `Cargo.toml` and `LICENSE` are unchanged from
[dkaraush/tinyasr](https://github.com/dkaraush/tinyasr) at 39021c5372df3d311c9968583c60331e03ab097b
(GPL-3.0-or-later). `include/module.modulemap` is ours: it lets Swift import the two headers.

`scripts/build-tinyasr.sh` compiles it for both apps. The models are not here; the apps download them.
