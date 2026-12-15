"""Synthetic audio through the same acoustic and dialogue stack as /api/ask.
A repeat is counted separately from a correct first try or a dangerous wrong vote.
"""

from collections import Counter
import sys
import time
import wave
import statistics
import json
import array
import math
import random
from speech_fixtures import LINES, ROOT, DEST

sys.path.insert(0, str(ROOT / "radio"))
from local import Worker, hear
from server import command
from coach import PORTS, HELP

CASES = {
    ("pick", "claim"): {
        "choice1": "choose0",
        "choice2": "choose1",
        "choice3": "choose2",
        "guess": "choose1",
        "sure": "choose0",
        "even": "choose2",
        "hint": "hint",
        "count": "count",
        "trivia": "refocus",
        "again": "repeat",
        "slow_repeat": "slow_repeat",
        "slow_word": "slow_repeat",
        "pause": "pause0",
        "ice": "ice",
        "vote_mix": "repair0",
        "help_mixed": "teacher",
        "give": "teacher",
    },
    ("verify", "claim"): {"yes": "verify1", "no": "verify0"},
    ("resume", "load"): {"resume": "resume0"},
    ("pick", "load"): {
        "box": "choose0",
        "deck": "choose1",
        "tow": "choose2",
        "conflict": "repair0",
        "box_question": "cargo",
    },
    ("flag", "sail"): {
        "left": "choose0",
        "middle": "choose1",
        "right": "choose2",
        "dark": "repair2",
        "both": "choose1",
        "negative": "decline",
        "why": "compare",
    },
    ("continue", "receipt"): {
        "observe": "advance0",
        "clear": "repair4",
        "continue": "advance0",
    },
    ("pick", "review"): {"review": "choose1"},
    ("pick", "transfer"): {"transfer": "choose0"},
    ("pick", "results"): {"play": "choose0", "port": "choose1"},
    ("explain", "receipt"): {
        "because": "evidence0",
        "small": "evidence3",
        "transfer_why": "evidence4",
        "reason_wrong": "evidence6",
    },
    ("choice", "lesson"): {"cover": "choose1", "log": "choose0", "fresh": "choose0"},
    ("next", "lesson"): {"continue_story": "advance0"},
    ("tally", "lesson"): {
        "ten": "choose10",
        "seven": "choose7",
        "zero_days": "choose0",
        "one_day": "choose1",
        "two_days": "choose2",
        "three_days": "choose3",
    },
    ("freight", "load"): {
        "onecrate": "choose1",
        "twocrates": "choose2",
        "hold": "choose0",
    },
    ("lane", "lesson"): {"top": "choose0", "bottom": "choose2"},
    ("leap", "lesson"): {"leap": "choose1"},
    ("collect", "lesson"): {"take": "choose1", "skip": "choose0"},
    ("home", "lesson"): {"finish": "advance0"},
}
RISK = ("choose", "verify", "advance", "pause", "resume")


def board(task, phase, key):
    return dict(
        active=True,
        revision=4,
        ready=True,
        room=True,
        turn=1,
        people=4,
        phase=phase,
        task=task,
        route="ice" if key == "transfer" else "twins",
        matches=10,
        storms=7,
        wind="gusty",
        sky="dark",
        leg=1,
        available=list(HELP + PORTS),
        flags=[["gusty", "bright"], ["gusty", "dark"], ["calm", "dark"]],
        step="boast" if key == "cover" else "lock2",
        options=2 if key == "cover" else 3,
        observed="storm",
        limit=30,
        loads=[0, 1, 2, 3],
        theme={"small": "thin", "transfer_why": "transfer"}.get(key, "twins"),
        stage="ask",
        scope="voyage" if phase == "lesson" or task == "freight" else "independent",
    )


def synth(name, lang):
    with wave.open(str(DEST / f"{lang}-{name}.wav"), "rb") as f:
        return f.readframes(f.getnframes())


def noise():
    rng = random.Random(2001)
    for name, values in [
        ("silent", [0] * 18000),
        ("static", [int(rng.uniform(-1600, 1600)) for _ in range(24000)]),
        (
            "tone",
            [int(2200 * math.sin(i * 432 * math.tau / 16000)) for i in range(24000)],
        ),
        (
            "music",
            [
                int(
                    1700
                    * math.sin(i * math.tau / 16000 * (350 + int(i / 4300) * 43.56))
                )
                for i in range(32000)
            ],
        ),
        (
            "clicks",
            [
                int(7000 * math.exp(-0.02 * (i % 751)) * math.sin(i * 0.89))
                for i in range(26500)
            ],
        ),
    ]:
        yield name, array.array("h", values).tobytes()


def evaluate(language, listener):
    rows = []
    for (task, phase), items in CASES.items():
        for name, expected in items.items():
            raw = synth(name, language)
            begin = time.monotonic()
            heard = hear(
                raw,
                language,
                listener,
                "load" if task == "pick" and phase == "load" else task,
            )
            dt = time.monotonic() - begin
            packet = (
                command(
                    heard["text"],
                    board(task, phase, name),
                    alternative=heard.get("alternative", ""),
                )["packet"]
                if heard["text"]
                else None
            )
            pkt = packet or {}
            action = pkt.get(
                "action", pkt.get("op", "miss") + str(pkt.get("value", ""))
            )
            result = (
                "direct"
                if action == expected
                else "confirm"
                if action == expected.replace("choose", "propose")
                else "wrong"
                if action.startswith(RISK)
                or action in (*PORTS, "slow", "normal", "teacher")
                else "retry"
            )
            if result != "direct":
                print(language, name, expected, "->", action, result, heard, flush=True)
            rows.append(
                dict(
                    lang=language,
                    name=name,
                    expected=expected,
                    action=action,
                    result=result,
                    ms=round(dt * 1000),
                    heard=heard,
                )
            )
    assert set(LINES[language]) == {r["name"] for r in rows}
    for name, raw in noise():
        for task in (
            "pick",
            "flag",
            "tally",
            "collect",
            "load",
            "freight",
            "explain",
            "lane",
        ):
            outcome = hear(raw, language, listener, task)
            if not outcome.get("silence"):
                raise AssertionError((language, name, task, outcome))
    return rows


if __name__ == "__main__":
    rows = []
    for language in ("en",):
        listener = Worker("", "", language=language)
        try:
            start = time.monotonic()
            while time.monotonic() - start < 30 and listener.status == "loading":
                time.sleep(0.05)
            assert listener.status == "ready"
            rows.extend(evaluate(language, listener))
        finally:
            listener.close()
    (DEST / "actions.json").write_text(
        json.dumps(rows, ensure_ascii=False, indent=2) + "\n"
    )
    total = Counter(row["result"] for row in rows)
    print(
        total,
        "median",
        statistics.median(r["ms"] for r in rows),
        "40 non-speech cases filtered",
    )
    assert not total["wrong"] and total["direct"] + total["confirm"] >= 50
    print("PASS:", len(rows), "synthetic classroom expressions")
