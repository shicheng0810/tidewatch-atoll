"""Vary the timing of the same synthetic reply without relaxing recognition.

The WAV starts 0–196 ms after the listening gate. Test the raw two-word
answer separately from its sentence starters. No loopback or microphone.
"""

from collections import Counter
import json
import time

from speech_actions import Worker, hear, command, board, synth, DEST
from speech_fixtures import VOYAGE_REPLIES, VOYAGE_LIMIT

CASES = {
    "too_many": ("freight", [1, 2, 3], None),
    "twocrates": ("freight", [1, 2, 3], 2),
    "choose_two": ("freight", [1, 2, 3], 2),
    "load_two": ("freight", [0, 1, 2, 3], 2),
    "choose_none": ("freight", [0, 1], 0),
    "hold_none": ("freight", [0, 1, 2, 3], 0),
    "let_go": ("collect", [], 0),
}


def evaluate(clip, worker):
    task, loads, intended = CASES[clip]
    state = board(task, "load" if loads else "lesson", clip)
    state["loads"] = loads
    expected = loads.index(intended) if loads and intended is not None else intended
    source = synth(clip, "en")
    rows = []
    # At 16 kHz, one ms of mono s16 PCM occupies 32 bytes.
    for onset in range(0, 200, 4):
        pcm = bytes(32 * onset) + source + bytes(32 * 480)
        heard = hear(pcm, "en", worker, task)
        packet = {}
        if heard["text"]:
            packet = command(
                heard["text"], state, alternative=heard.get("alternative", "")
            )["packet"]
        if intended is None and packet.get("op") == "repair" and packet["value"] == 1:
            outcome = "unavailable"
        elif packet.get("op") in ("choose", "propose"):
            assert packet.get("value") == expected, (clip, onset, heard, packet)
            assert packet.get("turn") == state["turn"], (clip, onset, packet)
            outcome = packet["op"]
        else:
            assert (
                not packet
                or packet.get("op") == "repair"
                or packet.get("action") == "refocus"
            ), (clip, onset, heard, packet)
            outcome = "retry"
        rows.append(dict(onset_ms=onset, heard=heard, action=packet, result=outcome))
    totals = Counter(r["result"] for r in rows)
    print(clip, totals, flush=True)
    assert totals["retry"] <= 5, clip
    if clip in ("twocrates", "choose_two", "too_many"):
        # The short answer used to fall below threshold at 32 or 52 ms.
        assert totals["retry"] == 0, clip
    return rows


if __name__ == "__main__":
    assert set(VOYAGE_REPLIES | VOYAGE_LIMIT) == set(CASES) - {"twocrates"}
    worker = Worker("", "", language="en")
    try:
        start = time.monotonic()
        while time.monotonic() - start < 30 and worker.status == "loading":
            time.sleep(0.05)
        assert worker.status == "ready" and worker.paired
        results = {name: evaluate(name, worker) for name in CASES}
        (DEST / "voyage-replies.json").write_text(json.dumps(results, indent=2) + "\n")
        print(
            "PASS:",
            sum(map(len, results.values())),
            "timed voyage replies, no changed moves.",
        )
    finally:
        worker.close()
