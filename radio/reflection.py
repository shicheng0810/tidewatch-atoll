"""Look for concrete evidence in a spoken English answer.
This only selects feedback. A theme is never used to change a grade.
"""

import re
from scope import EARLY, TRIVIA

THEMES = ("twins", "wind", "ice", "thin", "transfer")
CONCEPTS = (
    "counter",
    "pair",
    "new",
    "small",
    "chance",
    "uncertain",
    "promise",
    "need_help",
    "show",
    "other",
)

COUNTER = r"\b(?:three|3) (?:days? (?:were |are |stayed )?)?(?:clear|sunny|dry)|\b(?:clear|sunny|dry) (?:on )?(?:three|3|some|one|1)|\b(?:one|a|another|some|still|also) (?:clear|sunny|dry) (?:day|one|sky|result)|\b(?:can|could|might|may|was|stayed|turned|were|sometimes|ended up) (?:still )?(?:be |stay |turn |get |turn out )?(?:clear|dry|sunny)|\b(?:another|different|both) (?:outcomes?|weather|results?)\b|\b(?:same|identical) (?:clues|wind|sky).{0,40}(?:but|different)"
PAIR = r"\b(?:both (?:clues|flags|conditions|signals)|two clues|wind and (?:the )?sky|sky and (?:the )?wind|(?:the )?(?:wind|winds|counts|groups) (?:is |were |was |are )?(?:changed|different|not the same)|different (?:wind|groups|counts)|calm and gusty|gusty and calm|one was calm|one was gusty)\b"
NEW = r"\b(?:no|zero|0|none|without|missing|not (?:any|enough)|need|collect|gather|never saw|never seen|find|new|more).{0,34}\b(?:ice|icy|matches|examples|records|data|similar days|cold|matching days)\b|\b(?:ice|icy|cold) (?:was new|days|wind).{0,30}\b(?:missing|new|never|not in|none|collect|log|records)\b"
SMALL = r"\b(?:too (?:few|small|little)|tiny (?:log|sample)|not enough|only (?:two|2|a few)|just (?:two|2)|small sample|(?:need|try|gather|want|check|collect|compare|see|look at) more (?:days|samples|records|data|examples)|larger sample|could change|might change|one more day)\b"
CHANCE = r"\b(?:eight|8) (?:rainy |wet |stormy )?(?:days )?(?:out of|in|of) (?:10|ten)|\b(?:ten|10) (?:similar |such )?days?.{0,25}\b(?:eight|8)|\b(?:about|around|roughly|maybe) (?:eight|8)\b|\b(?:two|2) (?:might|could|may|can|would) (?:still )?(?:stay |be )?(?:dry|clear|sunny)"
CALIBRATION = r"\b(?:seven|7) (?:out of|in|of) (?:10|ten).{0,42}(?:can be wrong|not (?:a |100)|no promise|still|isn't|could|likely|sometimes)|\b(?:more likely|higher chance|better chance).{0,24}(?:not |might|could|may|still)"
CERTAIN = r"\b(?:always|definitely|certain(?:ly)?|guaranteed?|for sure|every time|has to|must|all ten|will (?:always )?(?:rain|storm)|hundred percent)\b"
WEAK = r"\b(?:maybe|possible|likely|could|might|uncertain|it can miss|not always|sometimes|not sure|not guaranteed|not certain|not enough|not a promise|isn't certain)\b"
HELP = r"\b(?:example|show me|tell me how|help me|work together|i don't know|i need help|not sure|i'm confused|stuck)\b"
OFF = r"\b(?:why|where|whose|what|how many|who|can i|can you|could you|please tell|how do|when|do you|is that|is it|give me)\b|[?？]"


def evaluate(q, theme, stage):
    if theme not in THEMES or stage not in ("ask", "hint", "example"):
        raise ValueError("theme")
    if re.search(HELP, q):
        return "show"
    if re.search(OFF, q):
        return None
    no_absolute = re.sub(
        r"(?:not|isn't|is not|no|can't|never) (?:a )?(?:always|promise|certain|guarantee[d]?|for sure)",
        " possible ",
        q,
    )
    if re.search(CERTAIN, no_absolute) and not re.search(
        r"\b(?:not|isn't) (?:always|guaranteed)\b", q
    ):
        return "promise"
    if theme == "transfer" and re.search(CHANCE, q):
        return "chance"
    if theme == "twins" and re.search(CALIBRATION, q):
        return "chance"
    if theme == "wind" and re.search(PAIR, q):
        return "pair"
    if theme == "ice" and re.search(NEW, q):
        return "new"
    if theme in ("ice", "thin") and re.search(SMALL, q):
        return "small"
    if theme in ("twins", "thin", "transfer") and re.search(COUNTER, q):
        # Do not praise "there are NO clear days".
        if re.search(
            r"\b(?:no|never|can't|cannot|won't|not a single) (?:be |any )?(?:clear|dry|sunny)",
            q,
        ):
            return "promise"
        return "counter"
    if stage in ("hint", "example"):
        if theme == "twins" and re.fullmatch(r"(?:clear|sunny|the sun)", q):
            return "counter"
        if theme == "wind" and re.fullmatch(r"(?:the )?(?:wind|wind flag)", q):
            return "pair"
        if theme == "ice" and re.fullmatch(r"(?:zero|0|none|no days)", q):
            return "new"
        if theme == "thin" and re.fullmatch(
            r"(?:no|nope|two out of three|no longer)", q
        ):
            return "counter"
        if theme == "transfer" and re.fullmatch(r"(?:eight|8|eight days|8 days)", q):
            return "chance"
    if re.search(WEAK, q):
        return "uncertain"
    if re.search(
        r"\b(?:guess|one|two|three|option|choice|answer|don't remember|no idea|forgot)\b|^[0123]$",
        q,
    ):
        return "other"
    return None


def evidence(q, board):
    if any(re.search(p, q) for _, p in EARLY) or any(re.search(p, q) for p in TRIVIA):
        return None
    concept = evaluate(q, board.get("theme"), board.get("stage"))
    return ("evidence", CONCEPTS.index(concept)) if concept else None
