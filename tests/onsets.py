"""Probe very early English replies through the local decoder and game rules.

Use the narrator environment (NumPy) on macOS after tests/speech_fixtures.py.
Only synthetic voices. No classroom files, browser, network or microphone.
"""

from collections import Counter
import json
import time
from speech_actions import Worker, board, command, hear, synth
from speech_fixtures import DEST, ISLAND_LINES, LINES, VOYAGE_LIMIT, VOYAGE_REPLIES
from teacher_speech import generate
from room_noise import contexts, outcome
from voyage_replies import CASES

ONSETS = (0, 12, 32, 52, 70, 80, 107, 124, 138, 162, 182, 196)
SHORT = {
    "skip",
    "take",
    "continue_story",
    "leap",
    "old_lab",
    "new_lab",
    "onlysky",
    "hold",
    "onecrate",
    "top",
    "bottom",
    "middle",
    "yes",
    "no",
    "resume",
    "pause",
}
WORDS = LINES["en"] | ISLAND_LINES["en"] | VOYAGE_REPLIES | VOYAGE_LIMIT


def cases():
    for task, key, expected, state in contexts():
        if key in SHORT:
            yield task, key, expected, state
    for key, (task, loads, intent) in CASES.items():
        state = board(task, "load" if loads else "lesson", key)
        state["loads"] = loads
        expected = (
            "repair1"
            if intent is None
            else f"choose{loads.index(intent) if loads else intent}"
        )
        yield task, key, expected, state


def run(worker, voice):
    rows = []
    for task, key, expected, state in cases():
        raw = (
            synth(key, "en")
            if voice == "Samantha"
            else generate(WORDS[key], "en", speaker=voice)
        )
        for ms in ONSETS:
            pcm = bytes(ms * 32) + raw + bytes(480 * 32)
            heard = hear(pcm, "en", worker, task)
            packet = {}
            if heard["text"]:
                packet = (
                    command(
                        heard["text"], state, alternative=heard.get("alternative", "")
                    )["packet"]
                    or {}
                )
            actual = packet.get("action") or packet.get("op", "miss") + str(
                packet.get("value", "")
            )
            verdict = outcome(actual, expected)
            if verdict == "direct" and expected == "repair1":
                verdict = "unavailable"
            rows.append(
                dict(
                    key=key,
                    onset_ms=ms,
                    heard=heard,
                    expected=expected,
                    actual=actual,
                    verdict=verdict,
                )
            )
    return rows


if __name__ == "__main__":
    assert len(list(cases())) == len(SHORT | set(CASES)) == 23
    worker = Worker("", "", language="en")
    try:
        start = time.monotonic()
        while worker.status == "loading" and time.monotonic() - start < 30:
            time.sleep(0.05)
        assert worker.status == "ready" and worker.paired
        samples = {name: run(worker, name) for name in ("Samantha", "Daniel")}
    finally:
        worker.close()
    (DEST / "onsets.json").write_text(json.dumps(samples, indent=2) + "\n")
    for name, rows in samples.items():
        counts = Counter(r["verdict"] for r in rows)
        print(name, counts)
        assert len(rows) == 276
        assert not counts["changed"] and not counts["other_prompt"]
        assert counts["unavailable"] == len(ONSETS)
        assert counts["retry"] <= len(rows) * 0.04
        for r in rows:
            if r["key"] in ("pause", "twocrates"):
                assert r["verdict"] in ("direct", "confirm"), r
    print("PASS: 552 synthetic inputs across two voices and twelve onset times.")
