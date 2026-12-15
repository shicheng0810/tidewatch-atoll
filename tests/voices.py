"""Verify assets as shipped. --accept records a clean synthetic-only ASR pass.
--decode uses the narrator environment to check every actual waveform.
"""

import argparse
import ast
import hashlib
import json
import re
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from cue_text import normalized as normalize  # noqa: E402

ASSETS = ROOT / "game/audio"
CLIPS = ASSETS / "radio"
SLOW = ASSETS / "slow"
TEXT = ROOT / "game/content/radio.json"
MANIFEST = ROOT / "radio/cues.json"
VOICE = "Kokoro-82M-v1.0-af_heart"
A4 = 432
PITCHED = [
    "sailing_home",
    "fog_front",
    "tick",
    "pick",
    "pip",
    "coin",
    "right",
    "oops",
    "depart",
    "open",
    "home",
    "flag",
    "gloss",
    "pixel",
    "marrow",
]
UNTUNED = ["surf", "rain", "splash", "thunder"]


def digest(data):
    return hashlib.sha256(data).hexdigest()


def check_assets(accept):
    captions = json.loads(TEXT.read_text())
    assert len(captions) >= 245
    assert set(PITCHED + UNTUNED) == {f.stem for f in ASSETS.glob("*.ogg")}
    summary = {
        "v": 2,
        "voice": VOICE,
        "english": "Whisper base.en, normalized word spelling (case, punctuation and spacing ignored, familiar numerals and percent signs expanded)",
        "cues": {},
    }
    for directory, prefix, recipe, records in (
        (CLIPS, "", "takes.json", "radio-lines"),
        (SLOW, "slow/", "takes_slow.json", "radio-slow"),
    ):
        assert set(captions) == {f.stem for f in directory.glob("*.ogg")}, directory
        takes = json.loads((ROOT / "radio" / recipe).read_text())
        assert set(takes) <= set(captions)
        for k, t in sorted(captions.items()):
            assert re.fullmatch("[a-z_]+", k) and 0 < len(t) <= 160
            clip = directory / (k + ".ogg")
            raw = clip.read_bytes()
            assert (
                raw.startswith(b"OggS") and b"vorbis" in raw[:128] and len(raw) > 3000
            )
            assert "loop=false" in clip.with_suffix(".ogg.import").read_text()
            summary["cues"][prefix + k] = [
                digest(t.encode()),
                digest(raw),
                takes.get(k, 0),
            ]
            if accept:
                report = json.loads(
                    (ROOT / "build" / records / (k + ".json")).read_text()
                )
                assert (
                    report["text"] == t
                    and report["sha256"] == digest(raw)
                    and report["voice"] == VOICE
                    and report.get("slow", False) is (directory == SLOW)
                ), k
                assert report["score"] == 1 and normalize(t) == normalize(
                    report["heard"]
                ), k
                assert (
                    report["take"] == takes.get(k, 0) and 0.4 < report["seconds"] <= 20
                ), k
    if accept:
        MANIFEST.write_text(json.dumps(summary, indent=2, ensure_ascii=False) + "\n")
    assert summary == json.loads(MANIFEST.read_text()), (
        "Re-render updated cues and verify before release"
    )
    # Use just the isolated tuning function. Never execute score.py in a test,
    # since its main body writes music over the development assets.
    source = ast.parse((ROOT / "tools/score.py").read_text())
    fn = next(
        n for n in source.body if isinstance(n, ast.FunctionDef) and n.name == "wave"
    )
    scope = {"__builtins__": {}}
    exec(compile(ast.Module(body=[fn], type_ignores=[]), "reference", "exec"), scope)
    assert scope["wave"](69) == A4 and scope["wave"](81) == 2 * A4
    print(
        "PASS:",
        len(captions),
        "English prompts, two independent readings and ASR receipts each,",
        len(PITCHED),
        "pitched tracks at A4 =",
        A4,
        "Hz,",
        len(UNTUNED),
        "environmental effects",
    )


MOTION = ROOT / "game/content/voice_motion.json"


def levels(samples, rate):
    """One 0..9 syllable envelope every 40 ms, from the *final* mono Ogg."""
    import numpy as np

    stride = rate // 25
    source = samples[:, 0].astype(np.float64)
    signal = np.pad(source, (0, -len(source) % stride))
    rms = np.sqrt(np.square(signal.reshape(-1, stride)).mean(axis=1))
    # A soft knee keeps quiet vowels visible without magnifying the noise floor.
    envelope = np.clip((np.log10(1 + 65 * rms) - 0.13) * 9.8, 0, 9)
    return "".join(str(int(x)) for x in np.rint(envelope))


def decode(accept):
    import numpy as np
    import soundfile as sf

    envelopes = {}
    files = sorted(ASSETS.rglob("*.ogg"))
    durations = {}
    for clip in files:
        samples, rate = sf.read(clip, dtype="float32", always_2d=True)
        assert np.isfinite(samples).all() and np.max(np.abs(samples)) > 0.04, clip.name
        if clip.parent in (CLIPS, SLOW):
            assert rate == 24000 and samples.shape[1] == 1
            assert 0.35 < len(samples) / rate < 20, clip.name
            assert np.max(np.abs(samples)) <= 0.89, clip.name
            key = ("slow/" if clip.parent == SLOW else "") + clip.stem
            envelopes[key] = levels(samples, rate)
            durations[key] = len(samples) / rate
        else:
            assert rate == 32000
    if accept:
        MOTION.write_text(json.dumps(envelopes, sort_keys=True, indent=2) + "\n")
    assert json.loads(MOTION.read_text()) == envelopes, (
        "Motion must follow the delivered recordings"
    )
    ratios = []
    for key in json.loads(TEXT.read_text()):
        ratio = durations["slow/" + key] / durations[key]
        assert 1.125 <= ratio <= 1.43, (key, ratio)
        ratios.append(ratio)
    print(
        "Slow/normal time ratios (min, median, max):",
        *(round(n, 3) for n in (min(ratios), np.median(ratios), max(ratios))),
    )
    peaks = {}
    for cue, midi in [("right", 69), ("pick", 69), ("pip", 74), ("coin", 81)]:
        y, rate = sf.read(ASSETS / (cue + ".ogg"), dtype="float32")
        t = y[: round(rate * (0.057 if cue == "pick" else 0.078))]
        spectrum = abs(np.fft.rfft(t * np.hanning(len(t)), n=rate * 8))
        found = round(spectrum.argmax() / 8, 3)
        frequency = 432 * 2 ** ((midi - 69) / 12)
        assert abs(found - frequency) < 1.5, (cue, found, frequency)
        peaks[cue] = found
    print(
        "PASS: decoded",
        len(files),
        "files,",
        round(sum(durations.values()), 1),
        "s of voice, measured first notes",
        peaks,
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--accept", action="store_true")
    parser.add_argument("--decode", action="store_true")
    args = parser.parse_args()
    check_assets(args.accept)
    if args.decode:
        decode(args.accept)
    motion = json.loads(MOTION.read_text())
    keys = set(json.loads(TEXT.read_text()))
    assert set(motion) == keys | {"slow/" + k for k in keys}
    assert all(
        re.fullmatch("[0-9]{8,500}", x) and max(x) >= "5" for x in motion.values()
    )
