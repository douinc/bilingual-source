# Bilingual

Bilingual is an on-device dictation keyboard for iOS and Android, for people who mix two languages
in one sentence. Speech is transcribed on the phone. Website: https://bilingual.dou.so

This repository holds the source of the released app, one commit per release. Development happens
elsewhere, so the history between releases is not here.

## Build

**Android**: JDK 17 or later and the Android SDK (platform 36).

```sh
cd android
./gradlew :app:assembleDebug
```

The build downloads the sherpa-onnx runtime from its GitHub release. Release builds are unsigned
unless you provide your own key; see `android/app/build.gradle.kts`.

**iOS**: a Mac with Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).
In `project.yml`, replace `DEVELOPMENT_TEAM`, the `so.dou` bundle identifiers and the app group with
your own; the app group is also named in the source. Then:

```sh
scripts/build.sh
```

The speech models are not in this repository. The app downloads them from
[DOU's Hugging Face account](https://huggingface.co/douinc).

## License

Copyright (C) 2026 DOU Inc.

Bilingual is free software: you can redistribute it and/or modify it under the terms of the
[GNU General Public License](LICENSE), version 3 or, at your option, any later version. It comes
with no warranty. Third-party parts keep their own licenses, listed in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Questions: team@dou.so
