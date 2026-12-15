"""Run inside a staged desktop package with a separate folder of synthetic WAVs.

Decode a fixed clip with both prompts separately, then through the paired
encoder, interleaving silence and an unrelated utterance. No real microphone.
"""

from pathlib import Path
import sys
import time
import wave

sys.path.insert(0, str(Path.cwd() / "radio"))
from local import Worker, PACKED, listener_path

assert (PACKED or sys.platform == "darwin") and len(sys.argv) == 2
print("Audio test:", listener_path().name, flush=True)
for language in ("en",):
    resident = Worker("", "", True, language)
    try:
        started = time.monotonic()
        while resident.status == "loading" and time.monotonic() - started < 90:
            time.sleep(0.1)
        assert resident.status == "ready" and resident.paired, (
            language,
            resident.status,
        )
        total = 0
        slow = fast = 0.0
        reference = {}
        for clip, mode in (("choice2", 1), ("guess", 1), ("twocrates", 3), ("ice", 10)):
            with wave.open(
                str(Path(sys.argv[1]) / f"{language}-{clip}.wav"), "rb"
            ) as stream:
                pcm = stream.readframes(stream.getnframes())
            t = time.monotonic()
            first = resident.listen(pcm)
            other = resident.listen(pcm, mode)
            slow += time.monotonic() - t
            assert first[3] and first[0] >= 3, (language, clip)
            reference[clip] = (pcm, mode, first, other)
        for clip in ("guess", "ice", "twocrates", "choice2", "ice"):
            pcm, mode, first, other = reference[clip]
            t = time.monotonic()
            combined = resident.interpret(pcm, mode, True)
            fast += time.monotonic() - t
            assert combined == [first, other], (
                language,
                clip,
                "changed a transcript or confidence",
                first,
                other,
                combined,
            )
            total += 1
            silent = resident.interpret(bytes(16000), mode, True)
            assert all(not row[3] and not row[0] for row in silent), (
                "carryover after a new empty frame"
            )
        print(
            "PASS:",
            language,
            total,
            "matched and",
            total,
            "silent, seconds/turn",
            round(slow / len(reference), 3),
            "->",
            round(fast / total, 3),
            flush=True,
        )
    finally:
        resident.close()
