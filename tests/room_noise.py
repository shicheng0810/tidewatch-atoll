"""Acoustic stress probe using only synthetic speech. No microphone or network.

These are repeatable perturbations in a mono 16 kHz stream before local VAD and
ASR. They cannot estimate recognition on children or describe a specific room.
SNR uses all samples, including pauses. The fixed taps simulate early reflections.
"""

from collections import Counter
import json
import time
import numpy as np
from speech_actions import CASES, Worker, board, command, hear, synth
from island_speech import CASES as ISLANDS, visible
from speech_fixtures import DEST

PROFILES = {
    "desk": (20, [(0, 1), (144, 0.13), (472, -0.075), (944, 0.045)]),
    "hall": (10, [(0, 1), (352, 0.25), (752, -0.16), (1424, 0.09), (2080, 0.07)]),
}


def simulate(raw, profile, seed):
    snr, taps = PROFILES[profile]
    x = np.frombuffer(raw, dtype="<i2").astype(np.float64)
    n = len(x) + taps[-1][0]
    clean = np.zeros(n)
    for delay, scale in taps:
        clean[delay : delay + len(x)] += x * scale
    rng = np.random.default_rng(seed)
    bed = rng.standard_normal(n)
    # Mix broadband hiss and a low-frequency fan-like noise floor.
    bed += np.convolve(bed, np.ones(18) / 3, mode="same")
    bed *= (np.mean(clean**2) / np.mean(bed**2)) ** 0.5 * 10 ** (-snr / 20)
    mixed = clean + bed
    mixed *= 22800 / max(22800, np.max(np.abs(mixed)))
    return mixed.round().astype("<i2").tobytes()


def contexts():
    for (task, phase), cases in CASES.items():
        for key, want in cases.items():
            ear = "load" if task == "pick" and phase == "load" else task
            yield ear, key, want, board(task, phase, key)
    for (task, skill), cases in ISLANDS.items():
        for key, want in cases.items():
            yield task, key, want, visible(task, skill)


def outcome(got, want):
    if got == want:
        return "direct"
    if got == want.replace("choose", "propose").replace("notice", "propose").replace(
        "experiment", "propose"
    ):
        return "confirm"
    if got.startswith(("propose", "suggest")):
        return "other_prompt"
    if got in (
        "ice",
        "wind",
        "twins",
        "thin",
        "slow",
        "normal",
        "teacher",
    ) or got.startswith(
        (
            "choose",
            "verify",
            "advance",
            "notice",
            "experiment",
            "proof",
            "evidence",
            "unsure",
            "change",
            "new",
            "pause",
            "resume",
            "restart",
            "return",
            "port",
        )
    ):
        return "changed"
    return "retry"


def test(lang):
    worker = Worker("", "", language=lang)
    try:
        begin = time.monotonic()
        while time.monotonic() - begin < 35 and worker.status == "loading":
            time.sleep(0.05)
        assert worker.status == "ready"
        for profile in PROFILES:
            summary = Counter()
            for index, (task, key, want, view) in enumerate(contexts()):
                raw = simulate(synth(key, lang), profile, 9191 + index)
                result = hear(raw, lang, worker, task)
                words, alt = result["text"], result.get("alternative", "")
                pkt = (
                    (command(words, view, alternative=alt)["packet"] or {})
                    if words
                    else {}
                )
                got = pkt.get("action") or pkt.get("op", "miss") + str(
                    pkt.get("value", "")
                )
                status = outcome(got, want)
                summary[status] += 1
                if status in ("changed", "other_prompt"):
                    print(lang, profile, key, want, got, words, alt, flush=True)
                yield dict(
                    profile=profile,
                    lang=lang,
                    key=key,
                    expected=want,
                    actual=got,
                    status=status,
                    asr=result,
                )
            print(lang, profile, dict(summary), flush=True)
    finally:
        worker.close()


if __name__ == "__main__":
    rows = list(test("en"))
    (DEST / "noise.json").write_text(
        json.dumps(rows, indent=2, ensure_ascii=False) + "\n"
    )
    assert (
        len(rows) == 186
    )  # 93 distinct commands, including vocabulary and listening help
    assert Counter(r["profile"] for r in rows) == {name: 93 for name in PROFILES}
    failures = [r for r in rows if r["status"] == "changed"]
    print(
        "Noise stress", len(rows), "samples,", len(failures), "unexpected state changes"
    )
    assert not failures
