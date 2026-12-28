# NOTICE

This package is a derivative of:

- `CohereLabs/cohere-transcribe-2.0-nano` — original model and weights,
  Copyright Cohere / Cohere Labs, Apache License 2.0.
- `whisperian/cohere-transcribe-2.0-nano-onnx` — ONNX conversion and 4-bit
  quantization, Apache License 2.0.
- `melser/cohere-transcribe-2.0-nano-onnx` — republication, Apache License 2.0.
- `Sporer/sherpa-onnx-cohere-transcribe-2.0-nano-int4` — sherpa-onnx graph
  layout (`export_sherpa.py`), Apache License 2.0.

Changes in the upstream choppli export:

- Copied the decoder's int4 initializers into its `If` (prefill/step) subgraphs
  so ONNX Runtime 1.28.2 can create the session. No weight value was modified.
- `decoder.onnx.data` therefore contains duplicate copies of the decoder
  weights (99 MB → 297 MB).

The model is provided "as is", without warranty. Not affiliated with or
endorsed by Cohere.

## douinc compact export

Source: [choppli/choppli-cohere-transcribe-2-nano-sherpa at 9a7bd08](https://huggingface.co/choppli/choppli-cohere-transcribe-2-nano-sherpa/tree/9a7bd0840fd99dc24dd6191544b72938b94448f1).

douinc modified decoder.onnx and decoder.onnx.data. The compact layout preserves
branch-local tensor declarations and shares identical external weight ranges.
The encoder, token list and all tensor values are unchanged.
