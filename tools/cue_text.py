"""Compare English cue text with ASR spelling. Preserve words and numeric values."""

import re

NUMERALS = dict(
    enumerate("zero one two three four five six seven eight nine ten".split())
)
NUMERALS.update({20: "twenty", 50: "fifty", 80: "eighty", 100: "one hundred"})


def normalized(text):
    text = text.lower().replace("%", " percent ")
    text = re.sub(r"\b\d+\b", lambda m: NUMERALS.get(int(m[0]), m[0]), text)
    # Keep any out-of-vocabulary number visible to the comparison.
    return re.sub(r"[^a-z0-9]", "", text)
