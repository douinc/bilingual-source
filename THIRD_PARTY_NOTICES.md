# Third-party notices

## Short10 Core ML encoder

The bundled graph and manifest are from [douinc Short10](https://huggingface.co/douinc/cohere-transcribe-2.0-nano-coreml-short10/tree/7522da3b1b2cffd8f562d03fe7502674e90267e7).
See the bundled [attribution](Resources/Short10-NOTICE.txt) and [Apache 2.0 license](Resources/Short10-LICENSE.txt).

## OpenWhispr

The space-bar trackpad gesture (`Keyboard/Trackpad.swift`) follows
`openwhispr-mobile/plugins/keyboard-extension/ios/TrackpadModel.swift` of
[OpenWhispr](https://github.com/OpenWhispr/openwhispr). The touch routing, the key sizes and
several workarounds in `Keyboard/` were learned from the same keyboard.
`Keyboard/WebMicCapture.swift` is adapted from its `WebAudioCapture.swift`, which OpenWhispr
adapted from [ios-keyboard-dictation](https://github.com/stephancill/ios-keyboard-dictation)
(MIT License, Copyright (c) 2026 Stephan Cilliers; the same terms as below).

MIT License

Copyright (c) 2026 Gizmo Labs Inc.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## Nano Compact

The iOS app links [sherpa-onnx 2.0.4](https://github.com/k2-fsa/sherpa-onnx/tree/v2.0.4)
([Apache 2.0](https://github.com/k2-fsa/sherpa-onnx/blob/v2.0.4/LICENSE)) and
[ONNX Runtime](https://github.com/microsoft/onnxruntime) (MIT).

The optional [Nano Compact model](https://huggingface.co/douinc/cohere-transcribe-2.0-nano-sherpa-onnx-compact/tree/ce314e84b6375d25219ad377a70b16bfa87210be)
derives from Cohere Transcribe 2 Nano, copyright Cohere / Cohere Labs. See the
[Apache 2.0 license](licenses/nano-compact/LICENSE) and [conversion credits](licenses/nano-compact/NOTICE.md).

MIT License

Copyright (c) Microsoft Corporation

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## FluidAudio

The iOS app and its keyboard link [FluidAudio 0.18.6](https://github.com/FluidInference/FluidAudio/tree/v0.18.6),
copyright FluidInference, under the
[Apache License 2.0](https://github.com/FluidInference/FluidAudio/blob/v0.18.6/LICENSE).
Its own third-party notices are in its
[ThirdPartyLicenses](https://github.com/FluidInference/FluidAudio/tree/v0.18.6/ThirdPartyLicenses) folder.

## Unicode emoji data

The emoji names in `Shared/EmojiData.swift` and `android/core/src/main/resources/emoji/` are made by
`scripts/emoji.py` from Unicode's emoji list and CLDR annotations.

UNICODE LICENSE V3

COPYRIGHT AND PERMISSION NOTICE

Copyright © 1991-2026 Unicode, Inc.

NOTICE TO USER: Carefully read the following legal agreement. BY
DOWNLOADING, INSTALLING, COPYING OR OTHERWISE USING DATA FILES, AND/OR
SOFTWARE, YOU UNEQUIVOCALLY ACCEPT, AND AGREE TO BE BOUND BY, ALL OF THE
TERMS AND CONDITIONS OF THIS AGREEMENT. IF YOU DO NOT AGREE, DO NOT
DOWNLOAD, INSTALL, COPY, DISTRIBUTE OR USE THE DATA FILES OR SOFTWARE.

Permission is hereby granted, free of charge, to any person obtaining a
copy of data files and any associated documentation (the "Data Files") or
software and any associated documentation (the "Software") to deal in the
Data Files or Software without restriction, including without limitation
the rights to use, copy, modify, merge, publish, distribute, and/or sell
copies of the Data Files or Software, and to permit persons to whom the
Data Files or Software are furnished to do so, provided that either (a)
this copyright and permission notice appear with all copies of the Data
Files or Software, or (b) this copyright and permission notice appear in
associated Documentation.

THE DATA FILES AND SOFTWARE ARE PROVIDED "AS IS", WITHOUT WARRANTY OF ANY
KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT OF
THIRD PARTY RIGHTS.

IN NO EVENT SHALL THE COPYRIGHT HOLDER OR HOLDERS INCLUDED IN THIS NOTICE
BE LIABLE FOR ANY CLAIM, OR ANY SPECIAL INDIRECT OR CONSEQUENTIAL DAMAGES,
OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS,
WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION,
ARISING OUT OF OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THE DATA
FILES OR SOFTWARE.

Except as contained in this notice, the name of a copyright holder shall
not be used in advertising or otherwise to promote the sale, use or other
dealings in these Data Files or Software without prior written
authorization of the copyright holder.

## TinyASR

Both apps contain [TinyASR](https://github.com/dkaraush/tinyasr) (`Vendor/tinyasr`), under the
[GNU General Public License](Vendor/tinyasr/LICENSE), version 3 or later. The optional TinyASR models,
which the apps download from [DOU's copy](https://huggingface.co/buckets/douinc/TinyASR-bucket), have the
same license. Because of it the source of the apps is public at
[douinc/bilingual-source](https://github.com/douinc/bilingual-source).

The models were trained primarily on [YODAS v3](https://huggingface.co/datasets/espnet/yodas3) (ESPnet,
[CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)), a corpus of Creative Commons-licensed YouTube
audio; see the dataset card for per-source attribution. Voice activity detection uses
[Silero VAD](https://github.com/snakers4/silero-vad):

MIT License

Copyright (c) 2020-present Silero Team

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.