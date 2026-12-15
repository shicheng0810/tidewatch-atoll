"""Render only reviewed English lines. Keep optional ASR round-trip evidence outside the game."""

from pathlib import Path
import argparse
import difflib
import hashlib
import json
import re
import subprocess as sp
import sys
import time

from cue_text import normalized

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "radio"))
from speaker import Speaker, DATA, RATE, VOICE, SEGMENT  # noqa: E402

SOURCE = ROOT / "game/content/radio.json"
DEST = ROOT / "game/audio/radio"
LOG = ROOT / "build/radio-lines"
WHISPER = DATA / "build/bin/whisper-cli"
ASR = DATA / "ggml-base.en.bin"


def listen(filename):
    pcm = sp.check_output(
        [
            "ffmpeg",
            "-loglevel",
            "error",
            "-i",
            str(filename),
            "-ar",
            "16000",
            "-ac",
            "1",
            "-f",
            "wav",
            "-",
        ]
    )
    return (
        sp.check_output(
            [
                str(WHISPER),
                "-m",
                str(ASR),
                "-ng",
                "-nt",
                "-np",
                "-l",
                "en",
                "-t",
                "4",
                "-bs",
                "1",
                "-bo",
                "1",
                "-otxt",
                "-of",
                "-",
                "-f",
                "-",
            ],
            input=pcm,
            stderr=sp.DEVNULL,
            timeout=15,
        )
        .decode()
        .strip()
    )


def reading(synth, text, take, slow):
    # A very short phrase can be unclear at a uniformly low speed. A list
    # assigns one take per sentence. A null keeps that sentence at normal
    # speed while the rest of the explanation uses a separate slower take.
    if slow and isinstance(take, list):
        sentences = SEGMENT.findall(text)
        if len(sentences) != len(take):
            raise ValueError("Expected one take per sentence")
        for line, index in zip(sentences, take):
            yield from synth.stream(
                line, 0 if index is None else index, slow=index is not None
            )
    else:
        yield from synth.stream(text, take, slow=slow)


def render(synth, key, text, take, slow=False):
    import numpy as np

    start = time.monotonic()
    stream = reading(synth, text, take, slow)
    first = next(stream)
    initial = time.monotonic() - start
    signal = np.concatenate([first, *stream])
    elapsed = time.monotonic() - start
    loud = np.flatnonzero(abs(signal) > 0.004)
    assert len(loud) > RATE // 12
    signal = signal[max(0, loud[0] - 1200) : loud[-1] + 5500]
    file = LOG / (key + ".ogg")
    import soundfile

    raw = sp.check_output(
        [
            "ffmpeg",
            "-v",
            "error",
            "-nostdin",
            "-y",
            "-f",
            "f32le",
            "-ac",
            "1",
            "-ar",
            str(RATE),
            "-i",
            "-",
            "-af",
            "highpass=f=72,loudnorm=I=-17:LRA=8:TP=-2.5,apad=pad_dur=0.10",
            "-ar",
            str(RATE),
            "-ac",
            "1",
            "-f",
            "f32le",
            "-",
        ],
        input=signal.astype("<f4").tobytes(),
    )
    output = np.frombuffer(raw, dtype="<f4")
    # The synthesized stream and the decoded Vorbis file need not have
    # identical peaks. Re-encode from PCM, never from another lossy file.
    for _ in range(4):
        soundfile.write(file, output, RATE, format="OGG", subtype="VORBIS")
        peak = float(np.max(np.abs(soundfile.read(file, dtype="float32")[0])))
        if peak <= 0.89:
            break
        output = output * (0.78 / peak)
    else:
        raise ValueError("Encoded level out of bounds")
    heard = listen(file)
    rate = difflib.SequenceMatcher(a=normalized(text), b=normalized(heard)).ratio()
    digest = hashlib.sha256(file.read_bytes()).hexdigest()
    report = dict(
        voice=VOICE,
        slow=slow,
        take=take,
        text=text,
        heard=heard,
        score=round(rate, 4),
        first=round(initial, 3),
        elapsed=round(elapsed, 3),
        seconds=round(len(signal) / RATE, 3),
        sha256=digest,
    )
    (LOG / (key + ".json")).write_text(json.dumps(report, indent=2) + "\n")
    print(key, round(rate, 3), round(elapsed, 2), heard, flush=True)
    (DEST / (key + ".ogg")).write_bytes(file.read_bytes())


def main():
    global LOG, DEST
    args = argparse.ArgumentParser()
    args.add_argument("names", nargs="*")
    args.add_argument("--take", type=int)
    args.add_argument("--missing", action="store_true")
    args.add_argument(
        "--slow", action="store_true", help="Record a slower, independent reading"
    )
    cfg = args.parse_args()
    if cfg.slow:
        LOG = LOG.with_name("radio-slow")
        DEST = DEST.with_name("slow")
    lines = json.loads(SOURCE.read_text())
    recipe = ROOT / "radio" / ("takes_slow.json" if cfg.slow else "takes.json")
    takes = json.loads(recipe.read_text()) if recipe.exists() else {}
    DEST.mkdir(exist_ok=True)
    LOG.mkdir(exist_ok=True, parents=True)
    synth = Speaker()
    for name in cfg.names or lines:
        assert name in lines and re.fullmatch("[a-z_]+", name)
        out = DEST / (name + ".ogg")
        receipt = LOG / (name + ".json")
        take = takes.get(name, 0) if cfg.take is None else cfg.take
        if cfg.missing and out.is_file() and receipt.is_file():
            check = json.loads(receipt.read_text())
            if (
                check["voice"] == VOICE
                and check["text"] == lines[name]
                and check.get("slow", False) is cfg.slow
                and check["take"] == take
                and check["sha256"] == hashlib.sha256(out.read_bytes()).hexdigest()
            ):
                continue
        render(synth, name, lines[name], take, slow=cfg.slow)


if __name__ == "__main__":
    main()
