"""End-to-end polarity pairs using disposable, synthetic speech on a Mac.

A neutral re-prompt is acceptable. An unintentionally awarded explanation or
a different proof code for an accurate answer fails this test. No external API.
"""

from collections import Counter
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import time

from teacher_language import GOOD, PAIRS, CARD_TANGENTS, PROOF_TANGENTS, island, command
from local import Worker, hear

ROOT = Path(__file__).resolve().parents[1]
SPEAKERS = {"en": "Daniel" if "--uk" in sys.argv else "Samantha"}


def generate(words, lang, *, speaker=None):
    with tempfile.TemporaryDirectory(prefix="tidewatch-wording-") as tmp:
        aiff = Path(tmp) / "test.aiff"
        subprocess.run(
            [
                "/usr/bin/say",
                "-v",
                speaker or SPEAKERS[lang],
                "-r",
                "155",
                "-o",
                aiff,
                words,
            ],
            check=True,
        )
        return subprocess.check_output(
            [
                "ffmpeg",
                "-nostdin",
                "-v",
                "error",
                "-i",
                aiff,
                "-ac",
                "1",
                "-ar",
                "16000",
                "-f",
                "s16le",
                "-",
            ]
        )


def cases():
    for unit, examples in PAIRS.items():
        for code, positive, negative in examples:
            yield unit, "basis", positive, "accurate", code
            yield unit, "basis", negative, "rejected", None
    for task, groups in (("puzzle", CARD_TANGENTS), ("basis", PROOF_TANGENTS)):
        for unit, examples in enumerate(groups):
            for words in examples:
                yield unit, task, words, "unrelated", None
    natural = json.loads((ROOT / "tests/fixtures/lesson_phrases.json").read_text())
    for kind, task in (("choice", "puzzle"), ("reason", "basis")):
        for unit, examples in enumerate(natural[kind]):
            for code, words in examples:
                yield unit, task, words, kind, code
    for unit, examples in enumerate(natural["ambiguous_or_denied"]):
        for words in examples:
            yield unit, "basis", words, "denied", None


def interpret(pcm, lang, listener, unit, task):
    heard = hear(pcm, lang, listener, task)
    if not heard.get("text"):
        return heard, {}
    return heard, command(
        heard["text"], island(unit, task), alternative=heard.get("alternative", "")
    )["packet"]


def score(pkt, unit, kind, code):
    op = pkt.get("op")
    if kind == "unrelated":
        if op in ("propose", "choose", "proof", "unsure", "experiment", "advance"):
            return "unwanted-mark"
        return "no-mark"
    if kind in ("rejected", "denied"):
        hit = op == "proof" and pkt["value"] in GOOD[unit]
        return "false-credit" if hit else "held"
    if op == "propose":
        return "confirm" if pkt["value"] == code else "restate"
    if op in ("proof", "choose"):
        return "direct" if pkt["value"] == code else "changed"
    if op == "unsure":
        return "changed"
    return "retry"


def main():
    ledger = []
    force_cpu = "--cpu" in sys.argv
    mode = "cpu" if force_cpu else "default"
    if "--uk" in sys.argv:
        mode += "-uk"
    samples = ROOT / "build/qa/synthetic-meaning"
    samples.mkdir(parents=True, exist_ok=True)
    fixtures = {}
    # Generate only the synthetic test script. Never capture a real voice.
    for _, _, words, _, _ in cases():
        lang = "en"
        name = hashlib.sha256((SPEAKERS[lang] + "/155/" + words).encode()).hexdigest()
        target = samples / (name + ".pcm")
        if not target.exists():
            target.write_bytes(generate(words, lang))
        fixtures[words] = target
    print("Generated", len(fixtures), "synthetic phrases", mode, flush=True)
    for lang in SPEAKERS:
        worker = Worker("", "", language=lang, cpu=force_cpu)
        try:
            start = time.monotonic()
            while worker.status == "loading" and time.monotonic() - start < 35:
                time.sleep(0.05)
            assert worker.status == "ready" and worker.paired
            for unit, task, words, kind, code in cases():
                raw = fixtures[words].read_bytes()
                began = time.monotonic()
                try:
                    heard, pkt = interpret(raw, lang, worker, unit, task)
                except RuntimeError as e:
                    print(
                        "Failed synthetic input",
                        lang,
                        unit,
                        words,
                        round(time.monotonic() - began, 2),
                        type(e.__context__).__name__,
                        flush=True,
                    )
                    raise
                verdict = score(pkt, unit, kind, code)
                ledger.append(
                    dict(
                        lang=lang,
                        unit=unit,
                        task=task,
                        kind=kind,
                        words=words,
                        ms=round((time.monotonic() - began) * 1000),
                        synthetic_sha256=hashlib.sha256(raw).hexdigest(),
                        heard=heard,
                        packet=pkt,
                        expected=code,
                        result=verdict,
                    )
                )
                if verdict in ("changed", "false-credit", "retry", "unwanted-mark"):
                    print(lang, unit, verdict, words, heard, pkt, flush=True)
        finally:
            worker.close()
    result = ROOT / ("build/qa/synthetic-meaning-" + mode + ".json")
    result.parent.mkdir(parents=True, exist_ok=True)
    result.write_text(json.dumps(ledger, ensure_ascii=False, indent=2) + "\n")
    counts = Counter(item["result"] for item in ledger)
    print("Synthetic pairs", counts, flush=True)
    assert len(ledger) == sum(1 for _ in cases())
    # Treat a near homophone as a hearing problem, with no lost turn,
    # off-topic reprimand, suggested answer or automatic hint.
    repeated = [r for r in ledger if r["result"] == "retry" and r["heard"].get("text")]
    assert all(
        r["packet"].get("op") == "repair" and r["packet"].get("turn") == 2
        for r in repeated
    ), [r["heard"] for r in repeated if r["packet"].get("op") != "repair"]
    print(
        "Same-seat clarification",
        len(repeated),
        "Empty",
        counts["retry"] - len(repeated),
    )
    for kind, minimum in (("accurate", 0.8), ("choice", 0.65), ("reason", 0.65)):
        group = Counter(item["result"] for item in ledger if item["kind"] == kind)
        print(kind, group)
        assert group["direct"] + group["confirm"] >= minimum * sum(group.values())
    assert (
        not counts["false-credit"]
        and not counts["changed"]
        and not counts["unwanted-mark"]
    )
    print("PASS: no reversed marks on", len(ledger), "synthetic statements")


if __name__ == "__main__":
    main()
