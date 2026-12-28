#!/usr/bin/env python3
"""Builds the synthetic test clips in Resources/BenchClips with the macOS voices.

A Korean voice reads English words the Korean way, which a speech model rightly writes in
Hangul. So a mixed clip is spliced from segments: the Korean voice for Korean, the English
voice for English. Run on a Mac: python3 scripts/make_clips.py
"""
import array
import json
import pathlib
import subprocess
import tempfile
import wave

RATE = 16000
VOICES = {"ko": "Yuna", "en": "Samantha"}
OUT = pathlib.Path(__file__).resolve().parent.parent / "Resources" / "BenchClips"

CLIPS = [
    ("mix1", "mixed", [("ko", "오늘 미팅에서"), ("en", "deployment pipeline"), ("ko", "얘기했는데"),
                       ("en", "latency"), ("ko", "가 너무 높아서"), ("en", "caching layer"),
                       ("ko", "를 추가하기로 했어요.")]),
    ("mix2", "mixed", [("ko", "이번"), ("en", "sprint"), ("ko", "에는"), ("en", "pull request"),
                       ("ko", "리뷰를 먼저 끝내고"), ("en", "staging"), ("ko", "서버에"), ("en", "deploy"),
                       ("ko", "할게요.")]),
    ("mix3", "mixed", [("ko", "그"), ("en", "feature"), ("ko", "는 아직"), ("en", "beta"), ("ko", "라서"),
                       ("en", "feedback"), ("ko", "받고 다음 주에"), ("en", "release"), ("ko", "하려고요.")]),
    ("mix4", "mixed", [("en", "Can you send me the"), ("ko", "회의록"), ("en", "after the meeting?"),
                       ("ko", "내일까지 필요해요.")]),
    ("mixshort", "mixed", [("ko", "그거 완전"), ("en", "nice"), ("ko", "하네요.")]),
    ("ko1", "korean", [("ko", "내일 오후 세 시에 강남역에서 만나서 같이 저녁 먹을까요?")]),
    ("en1", "english", [("en", "Let's schedule the design review for Thursday afternoon and share the notes with the team.")]),
]


def speak(language, text, folder):
    aiff = folder / "segment.aiff"
    wav = folder / "segment.wav"
    subprocess.run(["say", "-v", VOICES[language], "-o", str(aiff), text], check=True)
    subprocess.run(["afconvert", "-f", "WAVE", "-d", f"LEI16@{RATE}", "-c", "1", str(aiff), str(wav)], check=True)
    with wave.open(str(wav)) as handle:
        samples = array.array("h", handle.readframes(handle.getnframes()))
    return trim(samples)


def trim(samples, threshold=350, margin=RATE // 40):
    loud = [i for i, value in enumerate(samples) if abs(value) > threshold]
    if not loud:
        return samples
    return samples[max(0, loud[0] - margin): min(len(samples), loud[-1] + margin)]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    manifest = []
    gap = array.array("h", [0] * (RATE // 20))
    with tempfile.TemporaryDirectory() as temp:
        folder = pathlib.Path(temp)
        for name, kind, segments in CLIPS:
            audio = array.array("h", [0] * (RATE // 5))
            for index, (language, text) in enumerate(segments):
                if index:
                    audio.extend(gap)
                audio.extend(speak(language, text, folder))
            audio.extend([0] * (RATE // 5))
            with wave.open(str(OUT / f"{name}.wav"), "wb") as handle:
                handle.setnchannels(1)
                handle.setsampwidth(2)
                handle.setframerate(RATE)
                handle.writeframes(audio.tobytes())
            reference = ""
            for language, text in segments:
                joins = language == "ko" and text[0] in "가는를에라" and reference
                reference += text if joins or not reference else " " + text
            manifest.append({"name": name, "kind": kind, "reference": reference})
            print(f"{name}: {len(audio) / RATE:.1f} s  {reference}")
    (OUT / "clips.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    main()
