"""Create the fictional second speaker for the English teacher films.

All sentences are scripted. No audio capture. The movie uses the same WAVs
that were played into the isolated test tab during recording.
"""

import hashlib
import json
from pathlib import Path
import subprocess
import sys
import urllib.request

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "radio"))
from speaker import DATA, RATE, Speaker  # noqa: E402

SOURCE = "https://huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX/resolve/1939ad2a8e416c0acfeecc08a694d14ef25f2231/voices/am_michael.bin"
DIGEST = "1d1f21dd8da39c30705cd4c75d039d265e9bc4a2a93ed09bc9e1b1225eb95ba1"
DEST = ROOT / "build/lesson-camera/learner"
SCRIPT = {
    "choice1": "I'll pick number one.",
    "choice2": "I choose number two.",
    "choice3": "I think it's number three.",
    "ready": "I'm ready.",
    "ten_again": "Let's try ten nights.",
    "hundred": "Try a hundred nights.",
    "ice": "Let's try the ice route.",
    "yes": "Yes, please.",
    "box": "I'll put one lantern in the box.",
    "deck": "Let's put three on deck.",
    "left": "Go to the left.",
    "middle": "Go to the middle.",
    "right": "Go right.",
    "trivia": "Can we talk about dinosaurs?",
    "continue": "Keep sailing.",
    "changed": "The weather was different.",
    "because": "There were three clear days in our log.",
    "always": "It will definitely glow.",
    "chance": "It could go either way.",
    "port": "Return to port.",
}


def verify(raw):
    if len(raw) != 522240 or hashlib.sha256(raw).hexdigest() != DIGEST:
        raise ValueError("The second speaker does not match the approved voice file.")


def render():
    model = DATA / "demo/am_michael.bin"
    if not model.is_file():
        with urllib.request.urlopen(SOURCE, timeout=60) as reader:
            raw = reader.read(522241)
        verify(raw)
        model.parent.mkdir(parents=True, exist_ok=True)
        model.write_bytes(raw)
    verify(model.read_bytes())
    speaker = Speaker()
    speaker.styles = np.fromfile(model, dtype="<f4").reshape(510, 1, 256)
    DEST.mkdir(exist_ok=True, parents=True)
    lines = {}
    for name, words in SCRIPT.items():
        take = 4
        pcm = np.concatenate(list(speaker.stream(words, take)))
        out = DEST / ("en-" + name + ".wav")
        subprocess.run(
            [
                "ffmpeg",
                "-nostdin",
                "-y",
                "-loglevel",
                "error",
                "-f",
                "f32le",
                "-ac",
                "1",
                "-ar",
                str(RATE),
                "-i",
                "-",
                "-af",
                "highpass=f=70,loudnorm=I=-18:LRA=8:TP=-2.5",
                "-ar",
                "16000",
                "-ac",
                "1",
                "-c:a",
                "pcm_s16le",
                out,
            ],
            input=pcm.astype("<f4").tobytes(),
            check=True,
        )
        sound, hz = sf.read(out)
        assert hz == 16000 and sound.ndim == 1 and 0.4 < len(sound) / hz < 5.5
        assert 0.14 < np.max(np.abs(sound)) <= 0.93
        lines[name] = dict(
            words=words,
            sha256=hashlib.sha256(out.read_bytes()).hexdigest(),
            seconds=len(sound) / hz,
        )
    (DEST / "takes.json").write_text(json.dumps(lines, indent=2) + "\n")
    print("PASS:", len(lines), "English rehearsal lines. No room audio.")


if __name__ == "__main__":
    render()
