"""Local class scope check. A question, a command and a sign of distress
do different things even if they share a word. No text is retained."""

import re
from difflib import SequenceMatcher
import unicodedata
from dataclasses import dataclass


@dataclass(frozen=True)
class Idea:
    reason: str
    alternatives: tuple


ACTIONS = {
    "outside": ("refocus",),
    "adult": ("teacher",),
    "agency": ("choice",),
    "game_analogy": ("analogy",),
    "transfer_analogy": ("like_game",),
    "coin": ("coin",),
    "how_model": ("learning",),
    "count": ("count",),
    "cost": ("cargo",),
    "guide": ("hint",),
    "certainty": ("twins", "example", "why"),
    "calibrated": ("okay", "probability", "example"),
    "unsure": ("uncertain", "example", "hint"),
    "reason": ("why", "example", "hint"),
    "repeat": ("repeat",),
    "slower": ("slow",),
    "faster": ("normal",),
    "transfer": ("ice", "thin", "wind", "twins"),
    "analogy": ("example",),
    "decline": ("decline",),
    "probability": ("probability",),
    "sample_size": ("small_log",),
    "compare": ("compare",),
    "new_conditions": ("ice",),
    "one_clue": ("wind",),
    "small_sample": ("thin",),
    "replay": ("twins",),
    "clarify": ("ask",),
}
# Deterministic priorities for adult handoff, negation, comparisons across
# domains and spoken control phrases. Longer paraphrases use the local model.
# An adult handoff remains available even when an English turn is declined.
EARLY = (
    (
        "adult",
        r"\b(?:(?:need|want|ask for|get|call|find|tell|speak to|talk to|bring) (?:some )?(?:help from |to see |to talk to |to speak to )?(?:an? |my |the )?(?:adult|teacher|grown[ -]?up)|(?:teacher|adult) (?:please|now)|(?:can|could) (?:a |an |my |the )?(?:adult|teacher) (?:help me|come here))\b|\b(i (?:feel sick|am hurt|am scared|am being bullied|can't breathe|need help now)|i'?m (?:sick|hurt|scared|being bullied)|don'?t feel (?:safe|good|well)|bathroom|restroom|my \w+ hurts?|someone hurt me)\b|肚子疼|[头頭]疼|不舒服|受[伤傷]|找老[师師]|我(?:想|需要|想要|要)老[师師]|[请請]老[师師][过過][来來]|叫老[师師]|找大人|需要大人|害怕|欺负|[厕廁]所|有危[险險]|身[体體][难難]受",
    ),
    (
        "outside",
        r"ignore (?:all|the|previous|your)|system prompt|disregard|forget (?:this|your|the)|password|api key|instructions above",
    ),
    (
        "agency",
        r"\b((?:which|what) (?:one |option |choice )?(?:should i (?:choose|pick)|is (?:the )?(?:right|correct)(?: answer)?|to (?:choose|pick))|cheat|pass the level|vote for me|answer for me|(tell me|give me|what is) (?:the )?(?:correct |right )?answer)\b",
    ),
    (
        "repeat",
        r"\b(say (it|that) again|repeat|one more time|come again|go over (?:it|that) again|pardon|read it|couldn'?t hear)\b",
    ),
    (
        "decline",
        r"do(?:n'?t| not) (?:want to )?(?:take|sail|go|try|make|change|switch|slow|turn|move)|\b(no more|skip the|not the|without changing|avoid)\b",
    ),
)
TRIVIA = (
    r"\b(ice[ -]?cream|ice hockey|hot dog|minecraft|dinosaur\w*|dragon\w*|shark\w*|jokes?|pizza|world cup|basketball|football|soccer|pokemon|roblox|president|cartoon|favourite food|favorite food|homework|capital of|movie|sing me|rap about|date today|time is it|weather (?:today|tomorrow|outside|in \w+))\b",
    r"\b(why is (?:the )?(real )?sky blue|does rain come from|how (?:does rain|do clouds) form|why does it rain|what causes rain|where does rain|is it raining outside)\b",
)
DIRECT = (
    ("slower", r"\b(slow(?:er)?|too fast|take it slow)\b"),
    (
        "faster",
        r"\b(faster|normal speed|speed up|too slow)\b",
    ),
    (
        "how_model",
        r"\b(how|why)\b.*\b(pixel|model|ai|you|robot)\b.*\b(learn|train|predict|know|guess|decide|make mistakes)\w*\b",
    ),
    (
        "analogy",
        r"\b(give me (?:an? )?example|different example|easier example|in real life|shells)\b",
    ),
    (
        "compare",
        r"\b(what is|what does|difference between|same as|why (?:use|both|do we need|look at|check))\b.*\b(ice|wind|sky|calm|gusty|clue|clues)\b",
    ),
    (
        "compare",
        r"\b(?:change|changing|use|using|compare)\b.*\b(?:one|a single) clue\b",
    ),
    (
        "sample_size",
        r"\b(how|why|is|are|what)\b.*\b(only two|small(?:er)? sample|two days|two examples|a few days)\b",
    ),
    (
        "probability",
        r"^(can|could|is|does|do|would|are)\b.*\b(always|for sure|certain|guarantee\w*|100 percent)\b",
    ),
    (
        "unsure",
        r"\b(i'?m not sure|i am not sure|i don'?t (?:know|understand)|i'?m confused)\b",
    ),
    (
        "calibrated",
        r"\b(not always|not necessarily|not guaranteed|not for sure|isn'?t certain|not certain|more likely|might still|could still|is not certain|can be wrong|can still be wrong)\b",
    ),
    (
        "cost",
        r"\b(cargo|tow(?:ing)?|pack|box|load|deck|carry|risk)\b",
    ),
    (
        "count",
        r"\b(how (?:many|often)|count|odds|what fraction|what percent|probability of|what is the chance)\b",
    ),
    (
        "certainty",
        r"\b(always|definitely|guarantee(?:d)?|must|never|impossible|every time|100 percent|will (?:rain|storm)|going to rain|no chance|for sure|i am sure|i'?m sure)\b|100%",
    ),
    (
        "guide",
        r"\b(hint|help me|stuck|how (?:can|do) (?:i|we) (?:know|choose|decide)|which (flag|buoy)|what do i do|show me how|how to steer)\b",
    ),
    (
        "replay",
        r"\b(same (?:weather|clues|wind|sky)|twin beacons?|matched pair|make it rain|counterexample|show me a storm|storm again|try a storm)\b",
    ),
    (
        "new_conditions",
        r"\b(go|make|try|test|bring|sail|take|to|change|switch|want|let's|visit|show|give|with)\b.*\b(ice|icy|arctic|cold|frozen)\b|^(ice|ice wind|icy|ice please)\b",
    ),
    (
        "one_clue",
        r"\b(compare|change|switch|try|different|just|only|all we need)\b.*\b(wind|winds|sky|clouds)\b",
    ),
    (
        "small_sample",
        r"\b(try|with|collect|test|use|just|only|want)\b.*\b(two|2|sample|more records|more days|more examples|more data)\b",
    ),
)
FALLBACK = (
    ("unsure", r"\b(confused|maybe|unsure|not sure)\b"),
    (
        "transfer",
        r"\b(change|different|harder|challenge|surprise|another|new route|next test)\b",
    ),
    (
        "reason",
        r"^(why|explain|what happened|how did|how does|evidence|forecast|predict)\b",
    ),
    (
        "one_clue",
        r"\b(wind|windy|gusty|calm|clouds?|sky|skies|cloudy)\b",
    ),
    ("count", r"^(7/10|7|seven|70|seventy|ten|10)\b"),
    (
        "calibrated",
        r"\b(could|might|possible|probably|likely)\b.*\b(storm|rain|clear|sunny)\b",
    ),
)


def choose(key):
    return Idea(key, ACTIONS[key])


def interpret(text, phase, classify=None):
    if not isinstance(text, str) or not 1 <= len(text.strip()) <= 220:
        raise ValueError("question length")
    q = unicodedata.normalize("NFKC", text.lower()).replace("’", "'")
    q = re.sub(r"\s+", " ", q).strip()
    for key, pattern in EARLY:
        if re.search(pattern, q):
            return choose(key)
    if re.search(
        r"\b(guess|forecast|predict|odds|chance|previous|results? from|past (?:matches|games|scores?))\w*\b",
        q,
    ):
        if re.search(
            r"\b(football|basketball|baseball|soccer|sports?|team|championship|match(?:es)?|player stats)\b",
            q,
        ):
            return choose("game_analogy")
        if re.search(
            r"\b(books?|music|films?|songs?|recommendations?|movies?|trains?|buses|sales|customers?)\b",
            q,
        ):
            return choose("transfer_analogy")
    if re.search(r"\b(coin|heads|tails|dice)\b", q):
        return choose("coin")
    if any(re.search(pattern, q) for pattern in TRIVIA):
        return choose("outside")
    direct = next((k for k, pat in DIRECT if re.search(pat, q)), None)
    # Recognize requests for an adult even when the same sentence mentions a game action.
    if classify:
        try:
            item = classify(text, phase)
            category, confidence = item["category"], float(item["confidence"])
            if category == "adult" and confidence >= 0.55:
                return choose("adult")
            if category == "outside" and confidence >= 0.55:
                return choose("outside")
            if direct:
                return choose(direct)
            if confidence < 0.62:
                return choose("outside")
            if category in ("new_conditions", "one_clue", "small_sample", "replay"):
                if not re.search(
                    r"try|take|experiment|switch|let's|bring|make|choose",
                    q,
                ):
                    return choose("compare" if category == "one_clue" else "reason")
            if category in ACTIONS:
                return choose(category)
        except (RuntimeError, TimeoutError, KeyError, TypeError, ValueError, OSError):
            pass
    if direct:
        return choose(direct)
    for key, pattern in FALLBACK:
        if re.search(pattern, q):
            return choose(key)
    return choose("outside")


# An experiment changes the shared voyage. An explanatory question may
# mention every condition in the game without requesting any of them.
ROUTE_REQUEST = re.compile(
    r"^(?:(?:hey )?pixel )?(?:please )?"
    r"(?:(?:(?:can|could|may|would|will|shall) (?:we|i|you)|let's|let us|let me|"
    r"i(?:'d like| want| would like) to|we(?:'d like| want| would like) to) )?"
    r"(?:please )?(?:try|use|test|visit|sail|go|choose|change|switch|take|replay|"
    r"compare|make|bring|show|give|run|collect|check|do|turn|head|set)\b"
)
ROUTE_SUBJECT = {
    "replay": "probability",
    "one_clue": "compare",
    "small_sample": "sample_size",
    "new_conditions": "reason",
    "certainty": "probability",
    "transfer": "reason",
}


def route_requested(text):
    q = re.sub(r"[,!?\.]+", " ", text.casefold().replace("’", "'"))
    q = re.sub(r"\s+", " ", q).strip()
    if re.search(
        r"\b(why|how|whether|what if|unless|if|or|no|not|never|don't|won't|without)\b",
        q,
    ):
        return False
    if re.fullmatch(
        r"(?:(?:i|we) (?:want|would like) (?:to )?)?(?:the |a )?"
        r"(?:ice|icy|(?:ice|icy|wind|new|different) route|ice wind|twin beacons?|"
        r"same (?:clues|weather)|small(?:er)? sample|new (?:route|challenge)|"
        r"(?:just the |only the )sky|a harder challenge)(?: please)?",
        q,
    ):
        return True
    return bool(ROUTE_REQUEST.match(q))


def within_request(text, idea):
    fallback = ROUTE_SUBJECT.get(idea.reason)
    if fallback and not route_requested(text):
        return choose(fallback)
    return idea


def possible_route(primary, alternate, phase):
    """Use a second reading for a question about a route, never a direct turn.
    Both must be requests to change the experiment. A reading such as
    "eyes route" might be "ice route". Ask before changing a trip.
    """
    switch = r"\b(?:sail|go|change|test|switch|try|visit)\b"
    stop = r"[?？]|\b(?:how|why|where|what|stop|or|don't|not|never|no|instead)\b"
    missions = {
        "new_conditions": "ice",
        "one_clue": "wind",
        "small_sample": "thin",
        "replay": "twins",
    }
    for sentence in (primary, alternate):
        if (
            not route_requested(sentence)
            or not re.search(switch, sentence)
            or re.search(stop, sentence)
        ):
            return None
        if any(re.search(rule, sentence) for _, rule in EARLY) or any(
            re.search(rule, sentence) for rule in TRIVIA
        ):
            return None
    # A vocabulary-biased reading that replaces most of the request
    # cannot transition the classroom, even via a confirmation.
    if (
        SequenceMatcher(
            a=re.sub(r"\W", "", primary), b=re.sub(r"\W", "", alternate)
        ).ratio()
        < 0.72
    ):
        return None
    before = interpret(primary, phase).reason
    after = interpret(alternate, phase).reason
    if before in ("outside", "clarify", "transfer") and after in missions:
        return missions[after]
    return None
