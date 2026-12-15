"""Reproducible, synthetic ASR round-trip. Outputs go under the ignored QA dir."""

import json
import sys
import time
import wave
from speech_fixtures import LINES, ROOT, DEST

sys.path.insert(0, str(ROOT / "radio"))
from local import Worker, recognize

if __name__ == "__main__":
    results = {}
    for lang, fixtures in LINES.items():
        worker = Worker("", "", language=lang)
        try:
            start = time.monotonic()
            while time.monotonic() - start < 20 and worker.status == "loading":
                time.sleep(0.08)
            assert worker.status == "ready"
            results[lang] = {}
            for key, text in fixtures.items():
                with wave.open(str(DEST / f"{lang}-{key}.wav"), "rb") as wav:
                    frame = wav.readframes(wav.getnframes())
                start = time.monotonic()
                heard = recognize(frame, lang, worker)
                dt = time.monotonic() - start
                results[lang][key] = {"heard": heard, "seconds": round(dt, 3)}
                print(lang, key, heard, round(dt, 3), flush=True)
        finally:
            worker.close()
    (DEST / "heard.json").write_text(
        json.dumps(results, ensure_ascii=False, indent=2) + "\n"
    )
