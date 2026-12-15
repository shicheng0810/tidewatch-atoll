"""Minimal pairs for the four individual explanations.

No ASR, model or network needed. Each example is normalized in the same path
as student speech. An explicit misconception can be reviewed. A rejection,
mishearing or unrelated noun must never establish successful transfer.
"""

from collections import Counter
import json
from pathlib import Path

from test_radio import command, island, Observation, report_turn

PAIRS = {
    0: [
        (3, "Three nights matched.", "Three nights did not match."),
        (4, "I counted four nights.", "I didn't count four nights."),
        (5, "There are five.", "Five are wrong."),
        (3, "The answer is three.", "My answer is not three."),
        (4, "Both clues match on four nights.", "Only the sky matches on four nights."),
    ],
    1: [
        (11, "It might stay dark.", "It's not true that it might stay dark."),
        (11, "It could go either way.", "It could not go either way."),
        (11, "It can be dark.", "It can not be dark."),
        (11, "This is only a forecast.", "This is not only a forecast."),
        (11, "Neither outcome is guaranteed.", "It is guaranteed."),
        (11, "It isn't a promise.", "It's a promise."),
        (11, "The forecast can be wrong.", "The forecast is never wrong."),
        (11, "It may not glow.", "I disagree that it may not glow."),
        (11, "Both are possible.", "Both aren't possible."),
        (11, "We might see a different result.", "We won't see a different result."),
    ],
    2: [
        (12, "It's a small sample.", "It isn't a small sample."),
        (12, "It was just luck.", "It was not just luck."),
        (12, "It was a fluke.", "It wasn't a fluke."),
        (12, "The log is too short.", "The log is not too short."),
        (12, "We need more observations.", "We don't need more observations."),
        (12, "One more night could change it.", "One more night won't change it."),
        (12, "There were only two nights.", "I have only two gloves."),
        (12, "Too few examples.", "There is enough evidence."),
        (12, "It could be luck.", "It cannot be luck."),
        (12, "There is not enough evidence.", "It has enough evidence."),
    ],
    3: [
        (13, "Calm wind is missing.", "Calm wind isn't missing."),
        (14, "We have not seen gusty wind.", "We have seen gusty wind."),
        (15, "We don't have any ice records.", "We do have ice observations."),
        (15, "I think ice is missing.", "I don't think ice is missing."),
        (14, "We need gusty wind records.", "We don't need gusty wind records."),
        (15, "We have never seen ice.", "We have already seen ice."),
        (
            14,
            "There is no record of a strong wind.",
            "There is a record of a strong wind.",
        ),
        (13, "Calm wind.", "I like calm wind."),
    ],
}
BLOCKED = {
    0: [
        "4%",
        "4.5",
        "I’m four",
        "do not choose four",
        "3 or 4",
        "two and five",
        "around four",
        "at most four",
        "four weekdays and five nights",
        "I like four apples",
    ],
    1: [
        "It could not happen.",
        "Yes",
        "100 percent",
        "Not both possible",
        "The forecast cannot be wrong",
        "It must happen",
        "Neither is possible",
        "It could go either way. It will definitely glow.",
    ],
    2: [
        "I never said it was a small sample",
        "Only two people",
        "I cannot be lucky",
        "Not by chance.",
        "The sample is large",
        "Eight out of ten",
        "Enough data",
        "Small samples are always perfect.",
    ],
    3: [
        "Calm or gusty",
        "Ice was recorded",
        "I have enough ice",
        "Not ice",
        "I love ice cream",
        "It isn't ice",
        "No wind is missing",
        "Gusty is not absent",
    ],
}
DISTRACTORS = (
    ("Glow", ["My favorite color is dark"]),
    (
        "Eight nights",
        ["I have eight pencils", "I saw eight turtles", "This is chapter two"],
    ),
    ("Log B", ["I just read book B", "I like the book B story"]),
    (
        "Collect more observations",
        [
            "Collect new robots for me",
            "I need more sleep",
            "I need more photos",
            "I collect new shoes",
        ],
    ),
)
COMMON = [
    "I'm not sure",
    "I need a teacher",
    "What's your favourite movie?",
    "Can we try again?",
    "yes",
    "give me a hint",
    "Help me choose",
    "Say it again",
    "One more time please",
    "Can you slow down?",
    "I want a dinosaur story",
    "the first one",
]
CARD_TANGENTS = [
    [
        "I live in a dark house",
        "I love the dark blue ocean",
        "Dark chocolate is yummy",
        "My dad is wearing a tie",
    ],
    ["I want number two pencils", "I have eight nights of homework"],
    ["I love book B"],
    [
        "I need more practice",
        "I want new examples of math problems",
        "I promise you the light is on",
    ],
]
PROOF_TANGENTS = [
    ["I stayed four nights at a hotel", "four days outside"],
    [
        "Both are possible birthdays",
        "My cat might stay dark",
        "I have no guarantee about my dog",
        "I could be wrong about the chocolate",
    ],
    [
        "There are too few samples of cake",
        "It could be luck that I won a game",
        "It is a small group of people",
    ],
    ["I missed my calm wind class", "Calm is good for me", "I love ice cream"],
]

GOOD = ({0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10}, {11}, {12}, {13, 14, 15})


def natural_answers(metrics, errors):
    tests = json.loads(
        (Path(__file__).parent / "fixtures/lesson_phrases.json").read_text()
    )
    for key, task, op in (("choice", "puzzle", "choose"), ("reason", "basis", "proof")):
        for subject, phrases in enumerate(tests[key]):
            for value, words in phrases:
                pkt = command(words, island(subject, task))["packet"]
                if (pkt.get("op"), pkt.get("value")) != (op, value):
                    errors.append((subject, task, words, "expected", op, value, pkt))
                metrics["cases"] += 1
                metrics["natural"] += 1
    for subject, lines in enumerate(tests["ambiguous_or_denied"]):
        answer = PAIRS[subject][0][1]
        for words in lines:
            # Neither direction of a conflict may establish understanding.
            for main, other in ((words, ""), (words, answer), (answer, words)):
                pkt = command(main, island(subject, "basis"), alternative=other)[
                    "packet"
                ]
                if pkt.get("op") == "proof" and pkt["value"] in GOOD[subject]:
                    errors.append((subject, main, other, "unearned credit", pkt))
                metrics["cases"] += 1
                metrics["scope"] += 1


def main():
    metrics = Counter()
    errors = []
    natural_answers(metrics, errors)
    for skill, examples in PAIRS.items():
        b = island(skill, "basis")

        def test(words, expected=None, alternative=""):
            answer = command(words, b, alternative=alternative)["packet"]
            metrics["cases"] += 1
            key = (answer.get("op") or answer.get("action"), answer.get("value"))
            if expected is None:
                if key[0] == "proof" and key[1] in GOOD[skill]:
                    errors.append((skill, words, alternative, "unearned credit", key))
                metrics["non-evidence"] += 1
            else:
                if key != ("proof", expected):
                    errors.append(
                        (skill, words, alternative, "expected " + str(expected), key)
                    )
                metrics["accepted"] += 1
            if not alternative:
                observed = report_turn(Observation(words, "move"), b)["packet"]
                assert observed == answer
            if key[0] == "proof":
                assert answer["turn"] == 2 and answer["revision"] == 15
            return key

        for expected, positive, negative in examples:
            test(positive, expected)
            test(negative)
            # A subject-matter reading must not overrule the original words.
            test(negative, alternative=positive)
            test(positive, alternative=negative)
        for words in BLOCKED[skill] + COMMON:
            test(words)
        for _, positive, _ in examples:
            words = positive.rstrip(".。")
            test(words + "?")
            test("Why " + words + "?")
        alternative, examples = DISTRACTORS[skill]
        for words in examples:
            for second in ("", alternative):
                packet = command(words, island(skill), alternative=second)["packet"]
                if packet.get("action") != "refocus" or "op" in packet:
                    errors.append((skill, words, second, "no redirect", packet))
                metrics["cases"] += 1
                metrics["redirect"] += 1
        for statement in [
            "I won't pick number two",
            "I will not pick number two",
            "I did not say option two",
            "I do not think it is the second one",
            "I don't want option two",
            "Please do not choose two",
        ]:
            packet = command(statement, island(skill))["packet"]
            if packet.get("op") in ("choose", "propose"):
                errors.append((skill, statement, "unwanted choice", packet))
            metrics["cases"] += 1
    for task, tangent_sets in (("puzzle", CARD_TANGENTS), ("basis", PROOF_TANGENTS)):
        for unit, lines in enumerate(tangent_sets):
            relevant = DISTRACTORS[unit][0] if task == "puzzle" else PAIRS[unit][0][1]
            board = island(unit, task)
            for line in lines:
                for first, other in [(line, ""), (line, relevant), (relevant, line)]:
                    packet = command(first, board, alternative=other)["packet"]
                    if not (
                        packet.get("action") == "refocus"
                        or packet.get("op") == "repair"
                    ):
                        errors.append(
                            (unit, task, first, other, "unexpected response", packet)
                        )
                    metrics["cases"] += 1
                    metrics["tangents"] += 1
            for request in (
                "Let me think.",
                "I need more time",
                "I need more time to think",
                "Give me a moment",
            ):
                packet = command(request, board)["packet"]
                if packet.get("op") != "pause" or packet["turn"] != board["turn"]:
                    errors.append((unit, task, request, "should hold", packet))
                metrics["cases"] += 1
                metrics["thinking"] += 1
    if errors:
        for error in errors:
            print(*error)
        raise AssertionError(str(len(errors)) + " unexpected interpretations")
    print(
        "PASS: English explanation checks",
        dict(metrics),
        "including conflicting transcripts and negated choices",
    )


if __name__ == "__main__":
    main()
