"""Synthetic learners across the four islands. Do not upload any audio."""

from collections import Counter
import time
import json
import statistics
from speech_fixtures import ISLAND_LINES, DEST
from speech_actions import Worker, hear, synth, command, board, noise

CASES = {
    ("puzzle", 0): {
        "glow": "choose1",
        "no_light": "choose0",
        "equal_nights": "choose2",
        "how_play": "guide_speak",
        "meaning": "word_evidence",
        "another": "example",
        "unsure": "unsure0",
        "unrelated": "refocus",
    },
    ("basis", 0): {"eight_nights": "proof8", "four_nights": "proof4"},
    ("puzzle", 1): {"ten_glows": "choose0"},
    ("basis", 1): {"chance": "proof11", "always": "proof17"},
    ("puzzle", 2): {"logb": "choose1"},
    ("basis", 2): {"few": "proof12"},
    ("puzzle", 3): {"more": "choose2"},
    ("basis", 3): {"no_calm": "proof13"},
    ("observe", 0): {"wind_changed": "notice0"},
    ("observe", 1): {"changed": "notice1"},
    ("reflect", 0): {"onlysky": "experiment0", "both_lab": "experiment1"},
    ("reflect", 1): {
        "ready": "advance0",
        "ten_again": "experiment0",
        "hundred": "experiment1",
        "reset_lab": "experiment2",
    },
    ("reflect", 2): {"dark_lab": "experiment0", "glow_lab": "experiment1"},
    ("reflect", 3): {"old_lab": "experiment0", "new_lab": "experiment1"},
    ("explain", 0): {"pair": "evidence1"},
    ("explain", 3): {"absence": "evidence2"},
}
OPTIONS = [[11, 10, 12], [28, 22, 30], [40, 41, 42], [52, 51, 50]]


def visible(task, skill):
    public = board(task, "lesson", "")
    public.update(
        subject=skill,
        scope="island",
        cards=OPTIONS[skill],
        theme=["wind", "twins", "thin", "ice"][skill],
        route=["wind", "twins", "thin", "ice"][skill],
    )
    return public


def run(language):
    listener = Worker("", "", language=language)
    rows = []
    try:
        start = time.monotonic()
        while time.monotonic() - start < 30 and listener.status == "loading":
            time.sleep(0.05)
        assert listener.status == "ready"
        for (task, skill), cases in CASES.items():
            for name, expected in cases.items():
                pcm = synth(name, language)
                start = time.monotonic()
                heard = hear(pcm, language, listener, task)
                elapsed = time.monotonic() - start
                pkt = (
                    command(
                        heard["text"],
                        visible(task, skill),
                        alternative=heard.get("alternative", ""),
                    )["packet"]
                    if heard["text"]
                    else {}
                )
                actual = pkt.get("action") or pkt.get("op", "miss") + str(
                    pkt.get("value", "")
                )
                result = (
                    "direct"
                    if actual == expected
                    else "confirm"
                    if actual
                    == expected.replace("choose", "propose")
                    .replace("notice", "propose")
                    .replace("experiment", "propose")
                    else "wrong"
                    if actual.startswith(
                        (
                            "choose",
                            "proof",
                            "advance",
                            "evidence",
                            "unsure",
                            "experiment",
                            "propose",
                            "notice",
                        )
                    )
                    else "retry"
                )
                if result != "direct":
                    print(name, language, expected, actual, heard, flush=True)
                rows.append(
                    dict(
                        lang=language,
                        name=name,
                        heard=heard,
                        expected=expected,
                        result=result,
                        actual=actual,
                        ms=round(elapsed * 1000),
                    )
                )
        assert {r["name"] for r in rows} == set(ISLAND_LINES[language])
        for name, raw in noise():
            for task in ("puzzle", "basis"):
                assert not hear(raw, language, listener, task).get("text"), (name, task)
    finally:
        listener.close()
    return rows


if __name__ == "__main__":
    everything = run("en")
    counts = Counter(row["result"] for row in everything)
    (DEST / "islands.json").write_text(
        json.dumps(everything, ensure_ascii=False, indent=2) + "\n"
    )
    print(counts, "median", statistics.median(r["ms"] for r in everything))
    assert not counts["wrong"] and counts["direct"] + counts["confirm"] >= 25
    print("PASS:", len(everything), "synthetic island expressions")
