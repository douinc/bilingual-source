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
