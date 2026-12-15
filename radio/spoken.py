"""Student actions have a separate, local parser. No language model casts a vote.

Ambiguous speech asks for clarification on the same turn. A question or a
request to change the experiment goes to the instructor without committing.
"""

import re
import unicodedata
from scope import EARLY, TRIVIA
from glossary import classroom_help
from voyage_words import voyage_move
from reflection import evidence
from islands import island_move


def latin_input(words):
    # English includes accented Latin letters. Keep the check independent
    # of numbers and punctuation so it also covers mixed-script answers.
    return all(
        not c.isalpha() or "LATIN" in unicodedata.name(c, "")
        for c in unicodedata.normalize("NFKC", words)
    )


def normalize(text):
    text = unicodedata.normalize("NFKC", text.casefold()).replace("’", "'")
    return re.sub(r"\s+", " ", text).strip()


def matches(q, pattern):
    return bool(re.search(pattern, q))


# Match semantic answers before ordinal numbers. Zero-based game indices never
# depend on which answer happens to be correct.
CLAIMS = (
    r"\b(certain(?:ly)?|guaranteed?|sure|definitely|every time|always|must|100 ?(?:percent|%)|will (?:be a )?(?:rain|storm))\b|certainly",
    r"\b(likelier|more likely|probably|chances are|most likely|may|might|could|possible|likely|better chance|usually|not always|not certain|not guaranteed|not for sure)\b",
    r"\b(equal|even|fifty[ -]fifty|same (?:chance|odds|probability)|half and half|equally likely|tie|50[ /-]50)\b",
)
CARGO = (
    r"\b(box|safe(?:ty|ly)?|protect|save|secure|shelter|inside|below deck|one light|one lantern)\b",
    r"\b(deck|three (?:lanterns|lights)|on top|outside)\b",
    r"\b(tow(?:ing)?|trailer|risk (?:it|everything)|five (?:lanterns|lights)|all in)\b",
)
CONCLUSIONS = {
    "twins": (
        CLAIMS[0],
        r"\bstorm(?:'s|s)? (?:lead|win|happen more|more|are ahead|are more|are likelier)|\b(?:more|likely) (?:rain|storms?)\b",
        r"\bclear (?:days? )?(?:lead|win|more|are ahead|are more|are likelier)|\bmore (?:clear|sunny)\b",
    ),
    "wind": (
        r"\b(either wind|any wind|ignore the wind|only the sky)\b",
        r"\b(ignore (?:the )?sky|only (?:the )?wind|skip (?:the )?sky)\b",
        r"\b(both|two clues|wind and (?:the )?sky|sky and (?:the )?wind|match the pair)\b",
    ),
    "ice": (
        r"\b(check|collect|look at|study|observe|count|more|find|use|match).*?\b(icy|ice|frozen)\b|\bice days\b",
        r"\b(only old|old clouds|use (?:the )?clouds|old records)\b",
        r"\b(no storms?|never (?:rain|storm)|always clear)\b",
    ),
    "thin": (
        r"\b(always|certain|guaranteed?|for sure)\b",
        r"\b(ignore every log|ignore (?:all )?(?:the )?records|throw them (?:all )?away|no logs)\b",
        r"\b(more (?:days|examples|log|data|records|samples)|collect more|try again|look again|larger sample)\b",
    ),
}
RESULTS = (
    r"\b(play again|again|one more (?:trip|game)|another (?:trip|round|game)|restart|replay|new (?:game|round)|sail again)\b",
    r"\b(port|home|finish|leave|end (?:the )?(?:game|class)|stop playing)\b|back to voyage|return to (?:the )?(?:main )?voyage",
)
DIRECTIONS = (
    r"\b(left|alpha|alfa|port side)\b",
    r"\b(center|centre|central|middle|bravo|straight ahead)\b",
    r"\b(right|charlie|starboard)\b",
)
FEATURES = {
    "gusty": r"\b(gust(?:y|s)?|windy|strong wind|high wind|big wind)\b",
    "calm": r"\b(calm|still|quiet|no wind|gentle|light wind)\b",
    "ice": r"\b(ice|icy|frozen|cold|freezing)\b",
    "dark": r"\b(dark|cloudy|grey|gray|overcast)\b",
    "bright": r"\b(bright|sunny|clear|light sky)\b",
}
OUTCOMES = {
    "storm": r"\b(storm(?:y|s|ed)?|rain(?:s|ed|ing|y)?|thunder|lightning)\b",
    "clear": r"\b(clear(?:ed)?|bright|sun(?:ny|shine)?|no storm|no rain|dry)\b",
}
CONTINUE = r"\b(ready|keep (?:going|sailing|playing)|go (?:on|ahead)|next|continue|carry on|set sail|let's (?:go|sail|continue)|move on|understood|got it|yes|lock (?:it|in)|confirm|ok(?:ay)?|try again|all set)\b"
PAUSE = r"^(?:pixel[,.]? )?(?:please )?(?:pause|wait|hold on|time out|pause the game|pass the game|stop the boat|(?:i need|give me|can i have) (?:a little |some )?(?:more )?time(?: to think)?|(?:give me|just) (?:a )?(?:moment|second)|let me think)(?: please)?[?？]?$"
RESUME = r"^(?:pixel[,.]? )?(?:please )?(?:resume(?: the game)?|keep going|let's continue|go on|continue|keep sailing|i'm ready|back to the game)(?: please)?$"
QUESTION = r"^(?:(?:hey )?(?:pixel|teacher)[, ]+)?(?:why|how|what|which|where|who|when|is|do|does|did|should|will|are|would|could you|can you|can i|am i|tell me|explain|give me (?:a |an )?(?:hint|example))\b|\b(?:please help|hint|example|i need help|i don't know|i am not sure|i'm not sure)\b|[?？]"
BLOCK = r"\b(?:do not|don't|never choose|not (?:this|that|the|left|right|middle|option|one|two|three)|please don't|won't|rather than|instead of|not going|not choosing|except|without|is wrong|is incorrect|change to|switch to)\b"
AMBIGUOUS = (
    r"\b(?:or|versus|instead|wait|actually|sorry|i mean|either one|and then|no no)\b"
)
REQUEST = r"\b(?:change|another route|try (?:a |the )?(?:new|different|ice|wind|two)|experiment|switch|challenge|speed up|slow down|go slower|go faster|make it)\b"


def hits(q, alternatives):
    return {i for i, pattern in enumerate(alternatives) if matches(q, pattern)}


def ordinals(q):
    out = set()
    for i, (digit, english) in enumerate(
        zip("123", ("one|first", "two|second", "three|third"))
    ):
        letter = "abc"[i]
        if matches(
            q,
            rf"\b(?:option|number|choice|answer|button|buoy|boy|flag|beacon|route|letter|lane|choose|pick|vote for|go to|take|select|go with) (?:the )?(?:number )?(?:{digit}|{english}|{letter})\b|\b(?:{english.split('|')[1]})(?: option| choice| one| answer| flag| buoy| lane)?\b",
        ):
            out.add(i)
        if re.fullmatch(
            rf"(?:(?:i (?:choose|pick|say|vote|think|want)|let's go with|it's|the answer is|my choice is|my answer is|i'll take|the) )?(?:{english}|{digit}|{letter})(?: please| it is)?",
            q,
        ):
            out.add(i)
    return out


def direction(q, flags, positional_only=False):
    selected = hits(q, DIRECTIONS) | ordinals(q)
    if (
        matches(
            q,
            r"\b(all right|right now|that's right|that's correct|not right|you're right|is right|right answer|right choice)\b",
        )
        or len(selected) > 1
    ):
        return "repair", 0
    if positional_only:
        return ("choose", selected.pop()) if selected else None
    # A mission request such as "try ice" changes the next experiment. A pair
    # of features refers to a physical flag here, whether correct or not.
    features = {name for name, pattern in FEATURES.items() if matches(q, pattern)}
    if not selected and not features:
        return None
    if (
        not selected
        and features == {"ice"}
        and matches(q, r"\b(to |want |try )(ice|icy|frozen)\b")
    ):
        return None
    if len(features.intersection(("ice", "gusty", "calm"))) > 1 or {
        "bright",
        "dark",
    }.issubset(features):
        return "repair", 0
    if (
        not isinstance(flags, list)
        or len(flags) != 3
        or any(
            type(pair) is not list
            or len(pair) != 2
            or pair[0] not in ("gusty", "calm", "ice")
            or pair[1] not in ("bright", "dark")
            for pair in flags
        )
    ):
        raise ValueError("bad flags")
    indices = {i for i, pair in enumerate(flags) if features.issubset(pair)}
    if selected:
        return (
            ("choose", selected.pop()) if selected.issubset(indices) else ("repair", 0)
        )
    if len(indices) == 1:
        return "choose", indices.pop()
    return "repair", 2 if indices else 3


def option(q, board):
    phase = board["phase"]
    if phase == "claim":
        alternatives = CLAIMS
    elif phase == "load":
        alternatives = CARGO
    elif phase in ("review", "transfer"):
        alternatives = CONCLUSIONS[board["route"]]
    elif phase == "results":
        alternatives = RESULTS
    else:
        return None
    if phase != "load" and matches(
        q,
        r"\b(?:not (?:always|guaranteed|for sure|certain)|equally likely)\b",
    ):
        q = re.sub(r"\bequally likely\b", "equal", q)
        q = re.sub(
            r"\bnot (?:always|guaranteed|for sure|certain)\b",
            " possible ",
            q,
        )
    if phase == "load":
        q = re.sub(r"\bbelow deck\b", "inside", q)
        # A noun at the end of an unclear fragment isn't an instruction.
        # Keep the natural one-word labels and affirmative cargo requests.
        if matches(q, r"\b(box|deck|tow)\b") and not (
            re.fullmatch(
                r"(?:(?:on|in) )?(?:the |a )?(?:box|deck|tow)(?: (?:one|three|five|1|3|5))?(?: please)?",
                q,
            )
            or re.fullmatch(
                r"(?:i (?:think|expect|predict) )?(?:a storm (?:is coming|might come|could come)|"
                r"it (?:will|might|could) (?:rain|storm|stay clear)|it looks (?:stormy|clear))"
                r"[,.;! ]+(?:so )?(?:box (?:one|1)|deck (?:three|3)|tow (?:five|5))(?: please)?",
                q,
            )
            or matches(
                q,
                r"\b(choose|take|pick|vote|want|use|protect|save|try|let's|i'll|i will|load|pack|go with|risk|place|keep)\b|^(?:put|carry|send|transport|tow|box)\b",
            )
            or ordinals(q)
        ):
            return None
    entries = hits(q, alternatives)
    if phase == "load" and not entries:
        if re.fullmatch(r"(?:five|5)(?: please)?", q):
            return "choose", 2
    # Explicit ordinals such as "option two" must agree with the spoken label.
    choices = entries | ordinals(q)
    if not choices:
        return None
    if len(choices) > 1:
        return "repair", 0
    value = choices.pop()
    return ("choose", value) if value < len(alternatives) else ("repair", 1)


def feedback(q, observed):
    if observed:
        if observed not in OUTCOMES:
            raise ValueError("weather")
        phrase = re.sub(r"\bno (?:rain|storm)\b", " clear ", q)
        answers = [k for k, v in OUTCOMES.items() if matches(phrase, v)]
        if len(answers) > 1:
            return "repair", 0
        if answers:
            return ("advance", 0) if observed == answers[0] else ("repair", 4)
    return ("advance", 0) if matches(q, CONTINUE) else None


def move(text, board):
    """Return an explicit player control or None for a teaching question."""
    if board.get("room") is not True or not latin_input(text):
        return None
    q = normalize(text)
    if not q or len(q) > 220:
        raise ValueError("utterance")
    phrase = q.strip(" ,。！.!、，'\"“”")
    task = board.get("task")
    # The UK speech probe can yield "Cause the game." Accept this exact
    # standalone mishearing only as a reversible pause, never inside a question.
    if (matches(phrase, PAUSE) or phrase == "cause the game") and task != "resume":
        return "pause", 0
    if task == "resume":
        return ("resume", 0) if matches(phrase, RESUME) else None
    if task == "verify":
        phrase = re.sub(r",\s*", " ", phrase)
        if re.fullmatch(
            r"yes|yes please|yes it is|yeah|yep|correct|right|that's right|confirm",
            phrase,
        ):
            return "verify", 1
        if re.fullmatch(
            r"no|no thank you|nope|not that one|that's wrong|wrong|try again",
            phrase,
        ):
            return "verify", 0
        return None
    if task in ("off", "moving"):
        return None
    if classroom_help(q, board.get("caption"), task):
        return None
    # Stored labels can themselves contain "ignore". Only whole labels qualify.
    if (
        task == "pick"
        and board.get("phase") in ("review", "transfer")
        and (
            board.get("route") == "wind"
            and phrase == "ignore the sky"
            or board.get("route") == "thin"
            and phrase == "ignore every log"
        )
    ):
        return "choose", 1
    if any(matches(q, pattern) for _, pattern in EARLY) or any(
        matches(q, pattern) for pattern in TRIVIA
    ):
        return None
    if task in ("puzzle", "basis", "reflect", "dock", "observe"):
        return island_move(phrase, board, ordinals, CONTINUE, RESULTS, FEATURES)
    if task == "explain":
        if re.fullmatch(r"ready|continue|keep going|next", phrase):
            return "evidence", 7
        return evidence(phrase, board)
    if (
        task == "choice"
        and board.get("step") in ("refit", "lock3")
        and re.fullmatch(r"i don'?t know|not sure", phrase)
    ):
        return "choose", 2
    if matches(q, QUESTION) or matches(q, BLOCK):
        return None
    if matches(q, AMBIGUOUS):
        return "repair", 0
    if matches(q, REQUEST) and board.get("phase") != "results":
        return None
    if task == "revisit":
        return ("advance", 0) if matches(phrase, CONTINUE) else None
    if board.get("scope") == "voyage" and task != "lock":
        return voyage_move(phrase, board, ordinals, CONTINUE, RESULTS)
    if task == "flag":
        return direction(phrase, board.get("flags"))
    if task == "pick":
        return option(phrase, board)
    if task == "continue":
        return feedback(phrase, board.get("observed"))
    if task == "lock":
        return ("advance", 0) if matches(phrase, CONTINUE) else None
    return None


def reconcile(primary, alternative, board):
    """A second ASR pass cannot upgrade a question or command into a vote."""
    primary = normalize(primary)
    alternative = normalize(alternative) if alternative else ""
    first = move(primary, board)
    if not alternative or primary == alternative:
        return first
    second = move(alternative, board)
    if first == second or first == ("sidetrack", 0):
        return first
    if classroom_help(primary, board.get("caption"), board.get("task")):
        return None
    if (
        first
        and first[0] not in ("pause", "resume")
        and classroom_help(alternative, board.get("caption"), board.get("task"))
    ):
        return "repair", 0
    if board.get("scope") == "island" and first == ("repair", 1):
        # The first reading was unintelligible. Do not invent a second choice.
        return first
    if board.get("task") == "verify":
        if second == ("verify", 0) and first is None:
            return second
        return first if not second else ("repair", 0)
    if board.get("scope") == "island" and board.get("task") in ("basis", "observe"):
        if first is None and (
            matches(primary, QUESTION)
            or any(matches(primary, p) for p in TRIVIA)
            or any(matches(primary, p) for _, p in EARLY)
        ):
            return None
        if first and first[0] == "pause":
            return first
        if (
            board.get("task") == "observe"
            and not first
            and second
            and second[0] == "notice"
            and not any(
                matches(primary, p) for p in (QUESTION, BLOCK, AMBIGUOUS, *TRIVIA)
            )
            and not any(matches(primary, p) for _, p in EARLY)
        ):
            # A concrete, ungraded observation may be echoed for confirmation.
            return "propose", second[1]
        # An unclear transcript plus one possible reason is not a pair of
        # choices. Ask the same seat to restate it without suggesting a vote.
        if board.get("task") == "basis" and (first is None or second is None):
            heard = first or second
            if heard and heard[0] == "proof":
                return "repair", 1
        # A second reading must never invent an explanation on behalf of the pupil.
        return ("repair", 0) if first or second else None
    if first and second:
        if {first[0], second[0]} == {"choose", "propose"} and first[1] == second[1]:
            return "propose", first[1]
        if first[0] in ("pause", "resume"):
            return first
        if first[0] == "evidence" or second[0] == "evidence":
            return "evidence", 9
        return "repair", 0
    if first:
        if first[0] in ("choose", "advance", "experiment") and (
            matches(alternative, QUESTION)
            or matches(alternative, BLOCK)
            or matches(alternative, AMBIGUOUS)
            or any(matches(alternative, p) for _, p in EARLY)
            or any(matches(alternative, p) for p in TRIVIA)
        ):
            return "repair", 0
        return first
    if not second or second[0] not in ("choose", "experiment"):
        return None
    if (
        matches(primary, QUESTION)
        or matches(primary, BLOCK)
        or matches(primary, AMBIGUOUS)
    ):
        return None
    if any(matches(primary, p) for _, p in EARLY) or any(
        matches(primary, p) for p in TRIVIA
    ):
        return None
    return "propose", second[1]
