"""An offline English voice for Pixel. One fixed public Kokoro v1.0 style.

The parent only sends reviewed classroom prompts. No requests to model hubs,
voice sampling or room speech reach this worker. IPA is generated locally.
"""

import ctypes
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / ".cache/voice"
MODEL = DATA / "kokoro82"
VOICE = "Kokoro-82M-v1.0-af_heart"
RATE = 24000
# Tempo variants to aid comprehension of difficult short cues during QA.
TEMPO = (0.97, 0.93, 1.02, 0.90, 1.0, 0.95, 1.04, 0.88, 1.06, 0.91, 0.99, 0.94)
# Separate studio takes for listening support. Never stretch the final recording.
SLOW_TEMPO = (
    0.795,
    0.78,
    0.8,
    0.775,
    0.79,
    0.785,
    0.77,
    0.805,
    0.76,
    0.835,
    0.825,
    0.847,
    0.858,
    0.752,
    0.743,
    0.73,
)
SEGMENT = re.compile(r"[^?!.]+[?!.]*")
VOWELS = {
    "aɪ": "I",
    "aʊ": "W",
    "eɪ": "A",
    "ɔɪ": "Y",
    "oʊ": "O",
    "əʊ": "O",
    "tʃ": "ʧ",
    "dʒ": "ʤ",
    "ɚ": "əɹ",
    "ɐ": "ə",
    "ː": "",
    "ɝ": "ɜɹ",
    "ɜːɹ": "ɜɹ",
    "ɜː": "ɜɹ",
    "r": "ɹ",
}
SOUNDS = re.compile("|".join(sorted(VOWELS, key=len, reverse=True)))


class Speaker:
    def __init__(self):
        from espeakng_loader import load_library, get_data_path
        import numpy as np
        import onnxruntime as ort

        self.np = np
        self.lib = lib = load_library()
        # Synchronous phonetic conversion only. Never request speaker playback.
        lib.espeak_Initialize.argtypes = [
            ctypes.c_int,
            ctypes.c_int,
            ctypes.c_char_p,
            ctypes.c_int,
        ]
        lib.espeak_SetVoiceByName.argtypes = [ctypes.c_char_p]
        if lib.espeak_Initialize(
            2, 0, get_data_path().encode(), 0
        ) < 0 or lib.espeak_SetVoiceByName(b"en-us"):
            raise RuntimeError("English pronunciation unavailable")
        lib.espeak_TextToPhonemes.argtypes = [
            ctypes.POINTER(ctypes.c_char_p),
            ctypes.c_int,
            ctypes.c_int,
        ]
        lib.espeak_TextToPhonemes.restype = ctypes.c_char_p
        self.codes = json.loads((MODEL / "tokenizer.json").read_text())["model"][
            "vocab"
        ]
        self.styles = np.fromfile(MODEL / "voices/af_heart.bin", dtype="<f4").reshape(
            510, 1, 256
        )
        options = ort.SessionOptions()
        options.intra_op_num_threads = 4
        options.inter_op_num_threads = 1
        options.add_session_config_entry("session.intra_op.allow_spinning", "0")
        self.session = ort.InferenceSession(
            str(MODEL / "onnx/model.onnx"), options, providers=["CPUExecutionProvider"]
        )

    def phones(self, text):
        segments = []
        for phrase in re.split(r"([,.?!;:])", text):
            if not phrase.strip():
                continue
            if phrase in ",.?!;:":
                segments.append(phrase)
                continue
            # Expand acronyms so an all-caps, one-word line is not ambiguous.
            phrase = re.sub(r"\bAI\b", "A I", phrase.strip())
            phrase = re.sub(r"\bGLOSS\b", "Gloss", phrase)
            ptr = ctypes.c_char_p(phrase.encode("utf-8"))
            while ptr.value:
                raw = self.lib.espeak_TextToPhonemes(ctypes.byref(ptr), 1, 2)
                if not raw:
                    raise ValueError("empty pronunciation")
                ipa = SOUNDS.sub(lambda m: VOWELS[m[0]], raw.decode("utf-8"))
                # In this story wind is always the weather noun, never a verb.
                ipa = (
                    ipa.replace("wˈInd", "wˈɪnd")
                    .replace("ʔn̩", "tən")
                    .replace("bˈY", "bˈui")
                )
                segments.append(" " + ipa.strip())
        return "".join(segments).strip()

    def stream(self, text, take=0, *, slow=False):
        tempos = SLOW_TEMPO if slow else TEMPO
        if not 1 <= len(text) <= 160 or not 0 <= take < len(tempos):
            raise ValueError("Invalid line or tempo")
        np = self.np
        for phrase in SEGMENT.findall(text):
            phones = self.phones(phrase)
            ids = [self.codes[p] for p in phones if p in self.codes]
            if not 1 <= len(ids) < 510:
                raise ValueError("phoneme count")
            inputs = {
                "input_ids": np.array([[0, *ids, 0]], np.int64),
                "style": self.styles[len(ids)],
                "speed": np.array([tempos[take]], np.float32),
            }
            waveform = self.session.run(["waveform"], inputs)[0].reshape(-1)
            if not len(waveform) or not np.isfinite(waveform).all():
                raise ValueError("Audio format")
            yield waveform.astype(np.float32)


def serve():
    import base64
    import json
    import select
    import sys

    synth = Speaker()
    for _ in synth.stream("Radio check."):
        pass
    print('{"ready":true}', flush=True)
    for line in sys.stdin:
        try:
            text = json.loads(line)
            if text is None:
                continue
            for y in synth.stream(text):
                if select.select([sys.stdin], [], [], 0.0)[0]:
                    # The parent only sends a cancel while a line is in progress.
                    break
                pcm = (
                    synth.np.rint(31000 * synth.np.tanh(y * 1.86))
                    .astype("<i2")
                    .tobytes()
                )
                print(base64.b64encode(pcm).decode("ascii"), flush=True)
        except Exception:
            pass
        print(".", flush=True)


if __name__ == "__main__":
    serve()
