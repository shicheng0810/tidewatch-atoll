"""Meaning of spoken choices in the main voyage, never their correctness."""

import re

# Ordered prompts correspond to Route.voyage. Do not include score or answer keys.
LABELS = {
    "boast": (
        r"\b(leave (?:it|them) out|out on deck|on (?:the )?deck|uncovered|leave it outside)\b",
        r"\b(cover|protect|inside|hide|in the hold|shelter)\b",
    ),
    "read": (
        r"\b(storm|stormy|storm[s]?|rain|rainy)\b",
        r"\b(clear|clear skies|sunny|sunshine|dry)\b",
    ),
    "miss": (
        r"\b(broke|broken|useless|failed|doesn'?t work)\b",
        r"\b(can|could|might|sometimes|may) (?:be wrong|miss|make mistakes)|\bnot (?:always|broken)|\bpossible\b",
    ),
    "bet100": (
        r"\b(3|three) (?:out of |in )?(10|ten)\b|\b(thirty|30)\b",
        r"\b(7|seven) (?:out of |in )?(10|ten)\b|\b(seventy|70)\b",
        r"\b(every time|always|all of them|one hundred|100)\b",
    ),
    "sample": (
        r"\b(yes|certain|both agree|enough)\b",
        r"\b(no|too (?:few|small)|need more|not enough|small sample)\b",
    ),
    "refit": (
        r"\bstorm(?:y)? (?:for sure|certain|definitely)\b",
        r"\bclear (?:for sure|certain|definitely)\b",
        r"\b(unsure|uncertain|not sure|equal|tie|no winner|too close)\b",
    ),
    "lock1": (
        r"\b(promise|guarantee)\b",
        r"\b(pattern|records|past examples|experience|data|observation)\b",
        r"\b(made[ -]up|random|invented|guess)\b",
    ),
    "lock2": (
        r"\b(new days|test data|fresh days|more days|unseen|test again)\b",
        r"\b(trust|believe) (?:the )?dial\b",
        r"\b(one day|1 day|single day)\b",
    ),
    "lock3": (
        r"\b(promise sunshine|guarantee sun)\b",
        r"\b(loudly|loud|shout|yell)\b",
        r"\b(admit|uncertainty|uncertain|not sure|don'?t know|unsure|not certain)\b",
    ),
    "transfer": (
        r"\b(rain all day|all day long|whole day)\b",
        r"\b(for sure|definitely|certain(?:ly)?|guaranteed)\b",
        r"\b(8|eight) (?:in |out of )?(10|ten)\b|\b(80|eighty)\b",
    ),
}
LANES = (
    r"\b(top|upper|up|north|highest|high lane)\b",
    r"\b(centre|center|central|middle|straight|stay in the middle)\b",
    r"\b(bottom|lower|down|south|lowest|low lane)\b",
)
COLLECT = (
    r"\b(pass|skip|no|let (?:it|this one) (?:go|pass)|leave it|leave this one|hold|wait here|let go|stay quiet)\b",
    r"\b(catch|take|collect|pick (?:it )?up|yes|signal|send|grab|fire the net)\b",
)
LEAP = (
    r"\b(stay low|low|stay down|stay put|pass|no|keep low)\b",
    r"\b(jump|leap|up|yes|high)\b",
)
ENGLISH = (
    "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty"
).split()
COUNTS = {str(i): i for i in range(31)}
for i in range(31):
    word = (
        ENGLISH[i] if i <= 20 else "twenty " + ENGLISH[i - 20] if i < 30 else "thirty"
    )
    COUNTS[word] = i
COUNTS.update(
    {
        "none": 0,
        "no crates": 0,
        "hold back": 0,
        "hold": 0,
        "nothing": 0,
    }
)
NUMBER = "|".join(sorted(COUNTS, key=len, reverse=True))
ENVELOPE = re.compile(
    r"(?:(?:i (?:count(?:ed)?|(?:can )?see|found|think|say|got|want|make it|chose|choose|pick)|i'll (?:take|send|load)|let's (?:take|send|load)|my (?:total|answer|count) is|there (?:were|are|is|was)|the (?:number|answer|total) is|it(?:'s| is)|load|send|take|carry|just|about) )?"
    r"\s*"
    r"(" + NUMBER + r")\s*"
    r"(?:(?:matching |stormy )?(?:days?|matches|examples?|crates?|cases?|lights?|storms?|boxes|box|drops?|records?)(?: of oil)?)?(?: please|please| in total| in all)?$"
)


def amount(q):
    if re.search(r"[-−]\s*\d|minus|negative|\d\.\d", q):
        return None
    m = ENVELOPE.fullmatch(q.replace("-", " "))
    return COUNTS[m[1]] if m else None


def voyage_move(q, b, ordinals, continues, results):
    task = b["task"]
    if task in ("freight", "tally"):
        # A crate number is a quantity, even when zero is the first UI option.
        # Some recognizers duplicate a short phrase. Only collapse exact repetitions.
        q = re.sub(r"^(.+?)(?:, +\1)+$", r"\1", q)
        n = amount(q)
        if n is None:
            # "Crates" and "grades" sound alike on a shared mic. Only propose
            # a legal quantity, and only inside an actual cargo turn.
            m = re.fullmatch(
                r"(?:load |take |send )?(zero|one|two|three|[0-3]) (?:grates?|grades?|greats?)(?: please)?",
                q,
            )
            if task == "freight" and m:
                loads = b.get("loads")
                if loads not in ([0, 1], [1, 2, 3], [0, 1, 2, 3]):
                    raise ValueError("loads")
                amount_heard = COUNTS[m[1]]
                return (
                    ("propose", loads.index(amount_heard))
                    if amount_heard in loads
                    else ("repair", 1)
                )
            return None
        if task == "tally":
            limit = b.get("limit")
            if type(limit) is not int or not 0 <= limit <= 30:
                raise ValueError("count range")
            return ("choose", n) if n <= limit else ("repair", 1)
        loads = b.get("loads")
        if loads not in ([0, 1], [1, 2, 3], [0, 1, 2, 3]):
            raise ValueError("loads")
        return ("choose", loads.index(n)) if n in loads else ("repair", 1)
    if task == "next":
        if re.search(continues, q) or re.fullmatch(
            r"open the log|set sail|let's begin|let's start|go|show (?:all|results)|find the log",
            q,
        ):
            return "advance", 0
        return None
    if task == "home":
        return (
            ("advance", 0)
            if re.search(results[1], q) or re.fullmatch(r"done|goodbye", q)
            else None
        )
    if task == "choice":
        labels = LABELS.get(b.get("step"))
        if not labels or len(labels) != b.get("options"):
            raise ValueError("choice")
        q = q.replace("not enough", "too few").replace("not broken", "can miss")
    elif task == "lane":
        labels = LANES
    elif task == "collect":
        labels = COLLECT
        q = q.replace("no signal", "pass")
    elif task == "leap":
        labels = LEAP
    else:
        return None
    selected = {j for j, pattern in enumerate(labels) if re.search(pattern, q)}
    if task in ("choice", "lane"):
        selected |= ordinals(q)
    if not selected:
        return None
    if len(selected) > 1:
        return "repair", 0
    i = selected.pop()
    return ("choose", i) if i < len(labels) else ("repair", 1)
