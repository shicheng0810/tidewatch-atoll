"""Short, reviewed English explanations for the spoken classroom.

Every question must name a course term or refer to the current explanation.
No learner text, selected option, answer key or log row is read back as a cue.
"""

import re
from difflib import SequenceMatcher


TERMS = {
    "forecast": "forecast|forecasts|weather forecast|forecasting|prediction|predictions|predict|predicting",
    "guess": "guess|guessing|hunch",
    "likely": "likely|more likely|most likely|likelier|probably|likelihood",
    "equal": "equally likely|same chance|equal chance|equal chances|even chance|fifty fifty|50 50",
    "certain": "certain|certainly|certainty|for sure|guaranteed|guarantee|promise|definitely",
    "probability": "probability|probabilities|chance|chances|odds",
    "percent": "percent|per cent|percentage|percentages",
    "frequency": "frequency|how often|in the long run",
    "sample": "sample|samples|sampling",
    "size": "sample size|size of the sample|small sample|large sample",
    "evidence": "evidence|proof",
    "clue": "clue|clues|weather clues",
    "match": "match|matching|matches|a match|matching days|matching nights|both clues",
    "log": "log|logs|weather log|record|records|logbook|log book|observation|observations",
    "data": "data|data set|dataset|weather data",
    "outcome": "outcome|outcomes|result|results",
    "model": "model|models|ai model|prediction model|weather model|forecast model",
    "feature": "feature|features|input|inputs",
    "training": "training|train|training a model|training data|machine learning",
    "unknown": "missing data|missing records|missing wind|no records|no data|unseen|unknown",
    "experiment": "experiment|experiments|experimenting|trial|trials",
    "compare": "compare|comparing|comparison",
    "gusty": "gusty|gusty wind|gusts|gust|wind gust",
    "calm": "calm|calm wind",
    "icy": "icy|ice wind|icy wind",
    "buoy": "buoy|buoys|floating marker",
    "cargo": "cargo|load|freight",
    "tow": "tow|towing|in tow",
    "deck": "deck|on deck",
    "risk": "risk|risky|risks|take a risk",
    "glow": "glow|glows|glowing|glowed|lit|light up",
    "beacon": "beacon|beacons",
    "reason": "reason|reasons|give a reason|explain my choice",
    "estimate": "estimate|estimating|roughly|about|approximately",
}
NAMES = {alias: key for key, aliases in TERMS.items() for alias in aliases.split("|")}
PREFIX = re.compile(
    r"^(?:hey )?(?:(?:pixel|teacher) )?(?:please )?"
    r"(?:(?:can|could|would) you (?:please )?)?(?:(?:tell|show) (?:me|us) )?"
)
REQUEST = re.compile(
    r"(?:what(?:'s| is| are| exactly is)(?: the (?:meaning|definition) of)?|"
    r"(?:i (?:still )?(?:do not|don't|don't really) (?:get|understand|know) )?"
    r"what(?: exactly)?(?: does| do| did)?(?: you mean by)?|"
    r"what do you mean when you say|explain|define|pronounce|how (?:do|can) (?:i|you|we) pronounce|"
    r"i (?:still )?(?:don't|do not) (?:get|understand|know)(?: the word)?|"
    r"(?:give (?:me|us) |(?:can|may|could) (?:i|we) (?:have|see|get) )?"
    r"(?:a definition|an example|another example) (?:of|for)) "
    r"(?:(?:a|an|the) )?(?:(?:word|term|phrase) )?([a-z0-9 ]{1,38}?)"
    r"(?: (?:mean|means|work|stand for))?(?: (?:here|in this game|in this lesson|in this case|in simple (?:words|english)))?"
)
SIMPLE = re.compile(
    r"(?:explain (?:this|that|it)(?: (?:again|simply|more simply|another way|in (?:simple|simpler|other|easy) (?:words|english)))?|"
    r"(?:say|put) (?:this|that|it) (?:another way|differently|in (?:simpler|other|easy) words)|"
    r"(?:i'm|i am) (?:still )?(?:confused|lost)|i (?:still )?(?:don't|do not|didn't) (?:get|understand|follow)(?: (?:this|that|it))?|"
    r"(?:that|this) (?:was|is) (?:confusing|too hard)|what (?:do you|does that) mean)"
)
EXAMPLE = re.compile(
    r"(?:(?:can|could|may) (?:i|we) (?:have|get|see|try) |(?:give|show) (?:me|us) |let's (?:see|try) |what(?: is|'s) )?"
    r"(?:(?:an?|another|one more|one) )?(?:different |new |easy |easier |simple |real life |simpler )?example(?: of (?:that|it|this))?"
)
SLOW_READ = re.compile(
    r"(?:(?:say|read|repeat|explain|speak|talk|go over)"
    r"(?: (?:it|that|this|again|the question|the task|the instructions|the sentence|the prompt|the last part)){0,3}"
    r"(?: a (?:little|bit|little bit))? (?:more )?(?:slowly|slower|slow)(?: again)?|"
    r"(?:you're|you are) (?:talking|speaking|reading) too fast|"
    r"(?:slow down (?:the |your )?(?:voice|speech|teacher|reading|question)|slow (?:your |the )?(?:voice|speech|reading) down)|"
    r"(?:a little |a bit )?more slowly)"
)
REREAD = re.compile(
    r"(?:what (?:are you asking (?:me|us)(?: to do)?|was the question|did you (?:just )?say)|"
    r"(?:read|say|repeat|go over) (?:it|that|this|the (?:instructions|task|question|sentence|last part|prompt))"
    r"(?: (?:to me|to us))? (?:again|one more time|once more)|"
    r"(?:i|we) (?:missed|didn't catch|did not catch) (?:that|the question|the last part))"
)
PLAY = re.compile(
    r"(?:how (?:do|can) (?:i|we|you) (?:play|play this|play the game|play this game|start|answer|answer this|speak|take a turn)|"
    r"what (?:can i say|can we say|should i say|are the rules|am i supposed to do|do i say)|"
    r"how (?:does this|does the game) work|explain (?:the game|the rules|how to play)|how to play)"
)
ASK = re.compile(
    r"(?:(?:can|could|may) (?:i|we) ask (?:you )?(?:a question|something)|"
    r"(?:i|we) (?:have|have got|want to ask) a question|i've got a question)"
)
FORECAST = re.compile(
    r"(?:(?:can|could|might) (?:a |the )?(?:forecasts?|predictions?|pixel|the model) (?:still |ever |sometimes )?(?:be wrong|fail|make a mistake)|"
    r"(?:what if|why (?:is|was)) (?:our |my |the )?(?:forecast|prediction|model|pixel)(?: is| was)? wrong|"
    r"(?:is|does) (?:a |the )?(?:forecast|prediction) (?:always right|a promise|ever wrong|always come true))"
)
GUESS = re.compile(
    r"(?:(?:what(?:'s| is) the difference between |how (?:do|can) (?:i|you|we) (?:tell|know) the difference between )"
    r"(?:a )?(?:guess and (?:a )?(?:prediction|forecast)|(?:prediction|forecast) and (?:a )?guess)|"
    r"is (?:a )?(?:prediction|forecast) (?:just |the same as )?(?:a )?guess)"
)
RATIO = r"(?:[a-z]+|\d{1,3}) (?:percent|in (?:ten|10)|out of (?:ten|10))"
EXACT = re.compile(
    r"(?:(?:when you said |if )(?:the )?(?:chance|forecast|probability) (?:is|was) "
    rf"{RATIO} )?does (?:that|this|it|{RATIO}) mean "
    r"(?:there (?:will be|are) |we (?:get|will get) )?exactly "
    r"(?:one|two|three|four|five|six|seven|eight|nine|ten|\d{1,2})"
    r"(?: (?:glows?|lights?|storms?|times|nights?|days?|of them|will glow|will light up|in ten|out of ten|in 10|out of 10))*"
)


def classroom_help(q, last="", task=""):
    """Accept normalized, complete requests only. Never interpret a bare term as a question."""
    q = re.sub(
        r"['‘’](?=\s|$)|(?<![a-z])['‘’]|[,.!?\"“”:\-]", " ", q.replace("%", " percent ")
    )
    q = re.sub(r"\s+", " ", q).strip().removesuffix(" please").removesuffix(" pixel")
    q = PREFIX.sub("", q)
    # No routing based on a possible answer, number, or arbitrary cue in the request.
    if not q:
        return None
    if SLOW_READ.fullmatch(q):
        return "slow_repeat"
    if PLAY.fullmatch(q):
        return "guide_speak"
    if ASK.fullmatch(q):
        return "guide_ask"
    previous = ""
    if isinstance(last, str):
        prefix, _, stem = last.partition("_")
        if prefix in ("word", "example") and stem in TERMS:
            previous = stem
    if REREAD.fullmatch(q):
        return (
            last
            if previous and q in ("say that again", "repeat that again", "say it again")
            else "repeat"
        )
    if previous and q in ("repeat that", "repeat it", "say it again", "say that again"):
        return last
    if EXAMPLE.fullmatch(q):
        if previous:
            return "example_" + previous
        return "example"
    if SIMPLE.fullmatch(q):
        if previous:
            return "example_" + previous
        if task in ("basis", "puzzle", "observe", "reflect", "explain") or q.startswith(
            ("explain ", "say ", "put ")
        ):
            return "hint"
        return None
    if FORECAST.fullmatch(q):
        return "word_forecast"
    if GUESS.fullmatch(q):
        return "word_guess"
    # "Three in ten" can sound like "three and ten". This only applies
    # inside an explicit question about a forecast and an exact result.
    if EXACT.fullmatch(q) or (
        re.match(r"^(?:if |when you said )(?:the )?(?:chance|probability|forecast) ", q)
        and EXACT.fullmatch(
            q.replace(" and 10 ", " in 10 ").replace(" and ten ", " in ten ")
        )
    ):
        return "word_frequency"
    match = REQUEST.fullmatch(q)
    if match and (term := NAMES.get(match[1])):
        return (
            "example_" if "example of " in q or "example for " in q else "word_"
        ) + term
    return None


QUESTION_FRAME = re.compile(
    r"^(what does|what is|what's|what do you mean|what are|can you explain|is a prediction|"
    r"i don't understand what|when you said the chance) ([a-z0-9 ']{1,59})[?.!]*$"
)


def other_reading(q, alternative):
    """An alternate can clarify a close reading of a short word question only."""
    a = QUESTION_FRAME.fullmatch(q)
    if not a:
        return None
    b = QUESTION_FRAME.fullmatch(alternative)
    if b and a[1] == b[1] and not re.search(r"\b(?:never|not|or|don't|no)\b", a[2]):
        proposed = classroom_help(alternative) or ""
        # Different lesson words, trivia, refusals and controls must not
        # become an explanation just because the frame sounds familiar.
        if (
            proposed.startswith("word_")
            and SequenceMatcher(None, q, alternative).ratio() >= 0.82
        ):
            return proposed
    if a[1] == "what does" and len(a[2].split()) <= 4:
        return "guide_word"
    return None
