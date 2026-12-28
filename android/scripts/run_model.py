"""Runs the Android app's speech model on a desktop, through the same library (sherpa-onnx), over the
test clips in Resources/BenchClips: python3 run_model.py <model folder> <clips folder>.
Needs: pip install sherpa-onnx==2.0.4 soundfile numpy, and the five model files (see ModelStore.kt)."""
import json, sys, time, resource
import numpy as np, soundfile as sf, sherpa_onnx
m = sys.argv[1]; clips = sys.argv[2]
def make(lang):
    return sherpa_onnx.OfflineRecognizer.from_cohere_transcribe(
        encoder=f"{m}/encoder.onnx", decoder=f"{m}/decoder.onnx", tokens=f"{m}/tokens.txt",
        language=lang, use_punct=True, use_itn=True, num_threads=4)
t = time.time(); recs = {"ko": make("ko")}; print("load ko %.1fs" % (time.time() - t))
recs["en"] = make("en")
manifest = json.load(open(f"{clips}/clips.json"))
items = manifest if isinstance(manifest, list) else manifest.get("clips", manifest)
for c in items:
    name = c["name"] if isinstance(c, dict) else c
    audio, rate = sf.read(f"{clips}/{name}.wav", dtype="float32")
    if audio.ndim > 1: audio = audio[:, 0]
    print(f"\n{name} ({len(audio)/rate:.1f}s) ref: {c.get('reference') if isinstance(c, dict) else ''}")
    for lang, r in recs.items():
        s = r.create_stream(); s.accept_waveform(rate, audio)
        t = time.time(); r.decode_stream(s)
        print(f"  [{lang}] {time.time()-t:.2f}s  {s.result.text}")
print("\npeak RSS MB", resource.getrusage(resource.RUSAGE_SELF).ru_maxrss // 1024)
