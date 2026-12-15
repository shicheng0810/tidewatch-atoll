"""Interpret observations without receiving the solution or the learner's marks.

Keep literal counts distinct from option numbers. An explanation can be relevant
and still be incorrect. Unparsed speech and requests for help never count as
wrong answers. Godot checks the turn, lesson and evidence against the same card
that was drawn for the learner.
"""

import re

from card_words import addresses_card
from voyage_words import COUNTS

UNSURE = re.compile(
    r"(?:(?:sorry[, ]+)?(?:i(?:'m| am)? )?(?:(?:don'?t|do not) know(?: yet)?|not sure(?: yet)?|have no idea|unsure|can'?t tell)|skip(?: this(?: one)?)?|pass(?: for now)?)$"
)
NUMBER = r"\b(?:ten|nine|eight|seven|six|five|four|three|two|one|zero)\b|[0-9]+"
GUESSES = (
    (
        (
            10,
            r"\b(?:glow(?:s|ing|ed)?|light(?:s|ing)? up|more lights?|lit|brighter)\b",
        ),
        (
            11,
            r"\b(?:dark(?:ness|er)?|unlit|no light|dim)\b",
        ),
        (
            12,
            r"\b(?:tie(?:d)?|equal(?:ly)?|even|draw|same(?: number)?|fifty[ -]fifty)\b",
        ),
    ),
    (),
    tuple(
        (
            40 + i,
            rf"\b(?:book|log|journal|record|notebook) {letter}\b",
        )
        for i, letter in enumerate("abc")
    ),
    (
        (
            50,
            r"\b(?:collect|gather|record|wait for|find|observe|watch|look for|get|need|look at|learn from) (?:some |a few |the )?(?:more|matching|similar|new|fresh|some|another|same|more matching)\b|\bnew (?:logs?|observations?|matches|examples?|records?|evidence|data)\b|\b(?:observe|collect|record|watch) (?:the |some )?nights? with (?:this|the same|the new) wind\b",
        ),
        (
            51,
            r"\b(?:old|previous|existing) (?:ones?|winds?|records?|logs?|data|entries|evidence|examples?)\b|\buse (?:the )?log (?:alone|only)",
        ),
        (
            52,
            r"\b(?:promise|guarantee|always|definitely|certain(?:ly)?|for sure)\b",
        ),
    ),
)
# The proposition is scored only on an explicit claim. E.g. saying "yes" or
# repeating the word "sample" is deliberately insufficient.
FLEXIBLE = (
    r"\b(?:neither (?:outcome|result|one) is (?:guaranteed|certain)|"
    r"(?:may|might|could|can) (?:still )?(?:see|get|have) (?:a |another )?different (?:result|outcome)|"
    r"either (?:way|outcome|one)|both (?:are |still )?possible|both (?:outcomes? )?(?:can|could|might) happen|anything (?:can|could) happen|"
    r"(?:might|may|could|can) (?:still |also |possibly )?(?:be |stay |go |remain )?(?:dark|different|not (?:glow|light up|shine|be lit|turn out|happen)|wrong|surprise|fail|miss|change)|"
    r"not (?:a |always |necessarily )?(?:certainty|certain|sure thing|promise|guarantee\w*|every time|always|definite|100 ?percent)|"
    r"no (?:promise|guarantee)|(?:doesn'?t|does not) mean (?:it )?(?:will|always|certain|guaranteed)|(?:can'?t|cannot|doesn'?t|does not|isn'?t|is not) (?:always |a )?(?:promise|guarantee\w*|certain|predict for sure|know for sure|sure)|"
    r"only (?:a )?(?:probability|chance|prediction|forecast|estimate|pattern)|(?:a |some )?chance (?:of|that) (?:a |it |being |staying )?(?:dark(?:ness)?|not|won't|might not))\b"
)
SAMPLE = (
    r"\b(?:too (?:small|few|short|little)|not enough|very few|(?:log|sample|group) (?:is|was) tiny|only (?:tried (?:it )?)?twice|(?:tiny|small|smaller|short) (?:sample|log|group|set|record|number)|"
    r"(?:only|just) (?:a few|a couple|two|2|three|3|a handful)|(?:few|fewer|more) (?:nights?|days?|examples?|samples?|cases?|records?|observations?|data|entries|evidence|information|times)|"
    r"one (?:more |extra |new )?(?:night|example|day|record|result|observation).*(?:changes?|shift|difference)|by (?:chance|luck)|just luck|(?:could|might|may) (?:be |get )(?:just )?luck|lucky|a fluke)\b"
)
ABSOLUTE = r"\b(?:always|must|certain(?:ly)?|guarantee\w*|definitely|never|promise|every time|for sure|100 ?percent|perfect (?:is|means|proves)|enough (?:data|examples|nights|evidence))\b"
CAUTION = r"^[-−]|(?:^|\s)-\d|(?:\bminus\b|\bnegative\b)|\d\.\d|(\b(?:no[, ]+not|not (?:option|number|the|log|choice)|don'?t choose|instead|but|except|versus|or|wait|actually|i mean|sorry|change to)\b)"
QUESTION = r"[?？]|^(?:why|where|what|which|how|is|are|do|does|should|will|can|could|would|please help|explain|tell|give|am i)\b|\b(?:example please|hint|help me|can you|i need help|not sure|don'?t know)\b"
RETRY = ("repair", 0)  # Conflicting alternatives.
RESTATE = ("repair", 1)  # No distinct claim. Ask for a neutral restatement.


def clean_count(q):
    if q == "every night":
        return "10"
    if q == "twice":
        return "2"

    if re.fullmatch(r"(?:they |it )?(?:will )?(?:glow|light up) every night", q):
        return "10"
    # The ten in “eight in ten” identifies the denominator, not a second guess.
    q = re.sub(
        r"(?:\bin |\bout of |[/])(?:ten\b|10\b)",
        " ",
        q,
    )
    q = re.sub(r"\ball (?:of )?them\b", " 10 ", q)
    return q


def literal(q):
    tokens = re.findall(NUMBER, q)
    if not tokens:
        return None
    amounts = {COUNTS.get(t) for t in tokens}
    if len(amounts) != 1 or None in amounts:
        return -1
    return amounts.pop()


# On a scored card, a number or an adjective can also occur in an
# entirely unrelated remark. Only accept a bare answer, an explicit
# choice, or a statement about this question. No scores or keys here.
REDIRECT = ("sidetrack", 0)


def prediction(q):
    bare = re.fullmatch(
        rf"(?:(?:i (?:expect|think|guess|predict|say)|about|roughly|probably|maybe|"
        rf"the answer is|it is|it'?s|around)\s*)*"
        rf"{NUMBER}",
        q,
    )
    if bare:
        return True
    if q == "twice":
        return True
    return bool(
        re.search(
            rf"\b(?:glow\w*|light up|lit|nights?|times?|out of (?:10|ten)|in (?:ten|10)|all of them)\b"
            rf"|(?:{NUMBER})\s*/\s*(?:ten|10)\b",
            q,
        )
    )


def comparison(q):
    """Two opposing labels form a single choice only with a clear comparison."""
    lit = r"glow(?:s|ed|ing)?|lit|light"
    dark = r"dark(?:ness)?|unlit"
    head = r"(?:i think |i found |i counted )?"
    side = rf"(?:{lit}|{dark})"
    en = (
        rf"(?P<x>{side})(?: nights?)? (?:is |was |are |were )?"
        rf"(?P<how>more|less) (?:common|frequent|often|likely) than (?P<y>{side})(?: nights?)?"
    )
    half = rf"half (?:of them )?(?P<x>{side}) and half (?:stay |stayed )?(?P<y>{side})"
    for pattern in (en, half):
        m = re.fullmatch(head + pattern, q)
        if not m:
            continue
        left = bool(re.fullmatch(lit, m["x"]))
        if left == bool(re.fullmatch(lit, m["y"])):
            return None
        if pattern == half:
            return 12
        return 10 if left != (m["how"] == "less") else 11
    return None


def choice(q, skill, cards, ordinals):
    if (
        not isinstance(cards, list)
        or len(cards) != 3
        or any(type(k) is not int for k in cards)
        or len(set(cards)) != 3
    ):
        raise ValueError("island cards")
    if skill == 1:
        if not (all(21 <= c <= 30 for c in cards) and 30 in cards and sum(cards) == 80):
            raise ValueError("odds")
    elif set(cards) != {k for k, _ in GUESSES[skill]}:
        raise ValueError("island menu")
    if re.search(RETRACT, q) or re.search(
        r"\b(?:not|no|never|won't|don't|didn't|did not|do not|cannot|can't|avoid) "
        r"(?:choose|pick|select|want|mean|think|agree|collect|observe|use|expect|see|believe|go with|vote|say)\b",
        q,
    ):
        return RETRY
    if skill == 3 and re.search(
        r"\b(?:promise you|need more (?:time|answers?)|give me (?:some )?more)\b",
        q,
    ):
        return REDIRECT
    if skill == 3:
        q = re.sub(r"(?<=\w) first$", "", q)
    ids = ordinals(q)
    if skill == 1:
        if re.search(COUNT_NEGATION, q):
            return RETRY
        explicit = re.search(
            r"\b(?:option|number|choice|answer|first|second|third)\b", q
        )
        quantity = re.search(
            r"\b(?:out of|in ten|in 10|nights?|times?|glow\w*|about|all|expect)\b",
            q,
        )
        if quantity and not explicit:
            ids.clear()
        if not ids or (quantity and not explicit):
            if re.search(r"%|percent", q):
                return "repair", 1
            n = literal(clean_count(q))
            if n is not None:
                if not prediction(q) or not addresses_card(q, skill):
                    return REDIRECT
                return (
                    ("choose", cards.index(20 + n))
                    if 20 + n in cards
                    else ("repair", 1)
                )
    else:
        if skill == 0:
            compared = comparison(q)
            if compared is not None:
                return "choose", cards.index(compared)
            q = re.sub(
                r"\b(?:no (?:light|glow)|not (?:lit|glowing)|didn'?t (?:glow|light up)|stay dark)\b",
                " dark ",
                q,
            )
        if re.search(
            r"\bnot\b",
            q,
        ):
            return None
        for label, pattern in GUESSES[skill]:
            if re.search(pattern, q):
                ids.add(cards.index(label))
    if len(ids) > 1:
        return RETRY
    if ids:
        if not addresses_card(q, skill):
            return REDIRECT
        return "choose", ids.pop()
    return None


# Avoid extracting an answer from a denial, an unrelated mention or a
# quantity with the wrong unit. If there is no clear claim, ask the original
# seat again. These tests never depend on which choice would be right.
RETRACT = (
    r"\b(?:(?:do not|don'?t|did not|didn'?t|can'?t|cannot|wouldn'?t) "
    r"(?:think|agree|mean|say|believe|claim|accept|choose)|disagree|deny|denied|"
    r"(?:not|isn'?t|wasn'?t) (?:at all )?(?:true|right|correct|what i|the answer)|"
    r"false|instead|no way|i doubt|(?:i|we) (?:reject|refuse))\b"
)
COUNT_NEGATION = (
    r"\b(?:not|no|never|none|cannot|can'?t|don'?t|didn'?t|wasn'?t|won'?t|"
    r"aren'?t|isn'?t|couldn'?t|without|except|less than|more than|over|"
    r"at least|at most|unmatched|mismatch\w*|excluded?|"
    r"left over|wrong|percent|years?|minutes?|hours?)\b"
    r"|%"
)
# A prediction can itself be "about 3 in 10". Only a request
# for an exact count rules out estimation or an option number.
ESTIMATE = r"\b(?:around|about|roughly|estimate|option|choice|answer number)\b"
WIND_GIVEN = (
    r"\b(?:(?:not|isn'?t|wasn'?t|aren'?t|weren'?t|hardly|never) "
    r"(?:actually |really |still )?(?:missing|absent|needed|lacking|unknown|new)|"
    r"(?:don'?t|doesn'?t|do not|does not|no longer|never|not|no) (?:really )?(?:lack|miss|need|require)|"
    r"(?:no wind|no|nothing) (?:is )?missing|nothing (?:is )?absent|"
    r"(?:we |i |they |you |the log |the book |it )(?:do |did )?(?:already )?(?:have|has|saw|found|recorded|had|got|included|see) (?!no\b|not\b|never\b)|"
    r"(?:there (?:is|are)|there'?s) (?!no\b|not\b|never\b)|already|enough|present|included|is there|"
    r"like|love|prefer|favourite|favorite|hate|not (?:the )?(?:calm|gusty|ice|cold|strong)|only have)\b"
)


def count_report(q):
    # "Four nights match two clues" names only one number of nights.
    quantity = re.sub(
        r"\b(?:two|2) (?:features|conditions|clues)\b",
        "",
        q,
    )
    n = literal(quantity)
    if n is None:
        return None
    if not 0 <= n <= 10 or any(
        re.search(p, q) for p in (COUNT_NEGATION, ESTIMATE, RETRACT)
    ):
        return -1
    # A short bare number is fine. With a longer reply the counted object
    # must still be relevant to the spoken question.
    if (
        re.fullmatch(NUMBER, q)
        or re.search(
            r"\b(?:days?|nights?|match(?:ing|es|ed)?|counted|count|rows?|records?|"
            r"entries|clues?|fit|fitted|both|conditions?|examples?)\b",
            q,
        )
        or re.fullmatch(
            rf"(?:(?:i think |there (?:are|were) |it(?:'s| is) |i (?:see|found|got) |the answer is "
            rf")\s*)*(?:{NUMBER})",
            q,
        )
    ):
        return n
    return -1


def missing_wind(q, patterns):
    named = [
        (13 + i, patterns[k])
        for i, k in enumerate(("calm", "gusty", "ice"))
        if re.search(patterns[k], q)
    ]
    if not named:
        return None
    if len(named) != 1:
        return RETRY
    if (
        re.search(WIND_GIVEN, q)
        or re.search(RETRACT, q)
        or re.search(r"\bno (?:\w+ ){1,5}(?:missing|absent|needed)\b", q)
    ):
        return RESTATE
    code, pattern = named[0]
    # A short name answers "Which wind?". A whole sentence must actually
    # identify a gap. "No records for ice" and "we have ice" are opposites.
    if re.fullmatch(
        rf"(?:(?:i think |it(?:'s| is) |the |a |my answer is |the answer is "
        rf")\s*)*(?:{pattern})(?: winds?| conditions?)?",
        q,
    ):
        return "proof", code
    if re.search(
        r"\b(?:missing|miss|absent|lack(?:ing|s)?|need|unseen|unknown|not (?:yet )?in|"
        r"no (?:record|entries|example|observations?|data|match|calm|strong|icy|ice|gusty|cold)|"
        r"(?:haven'?t|hasn'?t|have not|has not|don'?t|doesn'?t|didn'?t|never|not) "
        r"(?:yet )?(?:seen|observed|recorded|found|see|have|find|any|experienced))",
        q,
    ):
        return "proof", code
    return RESTATE


def claim(q, skill):
    # Check negative scope before matching a positive claim about chance.
    if re.search(
        r"\b(?:no (?:real |other )?(?:chance|possibility) of|(?:is|was|were|are) "
        r"(?:enough|sufficient)|either way is wrong|(?:agree|disagree) with)\b",
        q,
    ):
        return RESTATE
    # Suppress meta-statements and double negation before extracting a
    # positive reason. Preserve useful negatives like "not guaranteed".
    if re.search(
        r"\b(?:can|could|would) not\b|"
        r"\b(?:can'?t|cannot|couldn'?t|could not) (?:possibly |really )?be (?:just |a )?(?:luck|lucky|fluke|coincidence)\b|"
        r"\b(?:won'?t|will not|doesn'?t|does not|didn'?t|cannot|can'?t|never) "
        r"(?:really |ever )?(?:change|shift|make a difference|affect|have any effect)\b",
        q,
    ):
        return RESTATE
    protected = re.sub(FLEXIBLE, " ", q)
    if re.search(RETRACT, q) or re.search(
        r"\b(?:not (?:because|just luck|by (?:luck|chance)|only|both|either)|"
        r"(?:can|could|would) not\b|no (?:possibility|way)|"
        r"(?:do not|don'?t|didn'?t|isn'?t|aren'?t|wasn'?t|not) (?:really )?"
        r"(?:a |too |just |so |very )?(?:small|tiny|few|short|luck|lucky|change|need|matter))\b",
        protected,
    ):
        if re.fullmatch(
            r"(?:the )?(?:sample|log|group|set) (?:is not|isn'?t) (?:too )?(?:small|tiny|short)",
            q,
        ):
            return "proof", 17
        return RESTATE
    if re.search(
        r"\b(?:not (?:too |a )?(?:small|few|short|tiny|possible)|cannot (?:go|happen)|can'?t (?:go|happen)|no (?:need|chance)|don'?t need|impossible)\b",
        protected,
    ):
        return "proof", 17
    flexible = bool(re.search(FLEXIBLE, q))
    remaining = protected
    small = bool(re.search(SAMPLE, remaining))
    residual = re.sub(SAMPLE, " ", remaining)
    definite = bool(re.search(ABSOLUTE, residual))
    if (small or flexible) and re.search(
        r"\b(?:not|isn'?t|never|cannot|can'?t|won'?t|didn'?t|wasn'?t|not true|untrue|false)\b",
        residual,
    ):
        return RESTATE
    if (
        small
        and not re.search(
            r"\b(?:examples?|logs?|groups?|samples?|nights?|days?|matches|data|evidence|records?|"
            r"observations?|cases?|trials?|luck|lucky|chance|fluke|changes?|results?|entries|tests?|times|twice)\b",
            q,
        )
        and not re.fullmatch(
            r"(?:there (?:are|were) )?(?:just|only) (?:two|three|[23])|(?:it'?s |it is |there are )?(?:too small|too few|not enough)",
            q,
        )
    ):
        return RESTATE
    if definite and (flexible or small):
        return RETRY
    if definite:
        return "proof", 17
    if flexible and (skill == 1 or not small):
        return "proof", 11
    if small:
        return "proof", 12
    return None


def reason(q, skill, wind_patterns):
    if skill == 0:
        n = count_report(q)
        if n is None:
            return None
        if n < 0:
            return RESTATE
        # A number that matches the answer by accident is not evidence.
        # Children often name the one feature they counted. Ask about the
        # other feature, even if speech recognition changed a verb tense.
        wind = bool(re.search(r"\b(?:wind|winds|breeze|gusty|icy|calm)\b", q))
        sky = bool(re.search(r"\b(?:sky|skies|clouds|bright)\b", q))
        if wind != sky and not re.search(r"\bboth (?:clues|conditions|features)\b", q):
            return "scaffold", 0
        if re.search(
            r"\b(?:only (?:the )?(?:sky|wind|one clue)|(?:sky|wind) (?:alone|only)|"
            r"just (?:the )?(?:sky|wind)|without (?:any |the )?(?:wind|sky)|"
            r"(?:sky|wind) (?:was|is|stayed) different)\b",
            q,
        ):
            # The number alone cannot show mastery if the speaker explicitly
            # used a single feature. Provide help and let Godot log assistance.
            return "scaffold", 0
        return "proof", n
    if skill == 3:
        return missing_wind(q, wind_patterns)
    return claim(q, skill)


def observation(q, skill):
    if re.search(
        r"\b(?:i don't|never|do not|no idea|not certain|not sure)\b",
        q,
    ):
        return None
    if skill >= 2:
        n = count_report(q)
        if n is None:
            return None
        return ("notice", n) if 0 <= n <= 10 else RETRY
    if skill == 0:
        q = re.sub(
            r"(?:the )?(?:sky|wind) (?:stayed|was|is) (?:the )?same",
            "",
            q,
        )
        if re.search(r"\bnot\b", q):
            return RETRY
        pairs = (
            r"\b(?:wind|winds|gusty|calm|breeze)\b",
            r"\b(?:sky|clouds|skies)\b",
        )
    else:
        q = re.sub(r"\bnot (?:the )?same\b", " different ", q)
        q = re.sub(r"\bsame (?:two )?(?:clues|signals|wind|sky)\b", " ", q)
        pairs = (
            r"\b(?:same|identical|alike)\b",
            r"\b(?:different|change[ds]?|one of each)\b",
        )
    indices = [i for i, p in enumerate(pairs) if re.search(p, q)]
    if not indices:
        return None
    return ("notice", indices[0]) if len(indices) == 1 else RETRY


# Shared experiments have their own vocabulary. Only the ungraded demonstration
# accepts these controls. Never interpret an experiment as an answer on a card.
TRIALS = (
    (
        r"(?:just (?:the )?sky|sky only|only (?:the )?sky)",
        r"(?:both (?:clues|features)|(?:the )?wind and (?:the )?sky)",
    ),
    (
        r"(?:(?:another |simulate |try |run |show me |roll )?(?:ten|10) (?:more )?nights?|try again)",
        r"(?:(?:another |simulate |try |run |show me |roll )?(?:a hundred|one hundred|100) (?:more )?nights?)",
    ),
    (
        r"(?:(?:add )?(?:a |one |another )?(?:dark night|miss))",
        r"(?:(?:add )?(?:a |one |another )?(?:glow|bright night|glowing night|light))",
    ),
    (
        r"(?:(?:(?:try|observe|test|add) )?(?:the |an )?(?:same|old|familiar) wind)",
        r"(?:(?:(?:try|observe|test|add) )?(?:the |a )?(?:new|missing|unseen) wind)",
    ),
)


def polite_trial(q, skill):
    """Accept a direct request for the displayed experiment, never a vote."""
    if type(skill) is not int or skill not in range(4):
        return None
    ask = re.fullmatch(
        r"(?:(?:hey )?pixel[, ]+)?(?:(?:can|could|may|shall|would) (?:we|you|i) |"
        r"let's |i(?:'d like| want) to |please )"
        r"(?:please )?(.+?)(?:,? please)?[?!.]?",
        q,
    )
    if not ask:
        return None
    words = ask[1]
    if words in ("start over", "reset", "reset the experiment"):
        return "experiment", 2
    if skill == 0:
        words = re.sub(r"^(?:use|look at|count|try|show me|compare) ", "", words)
    if skill == 1:
        words = re.sub(
            r"^(?:see what happens (?:over|in)|try another|simulate another) ",
            "",
            words,
        )
    for value, option in enumerate(TRIALS[skill]):
        if re.fullmatch(option, words):
            return "experiment", value
    return None


def trial(q, skill, ordinals):
    if type(skill) is not int or skill not in range(4):
        raise ValueError("experiment")
    command = re.sub(r"^(?:please |let's |i want to )", "", q)
    command = re.sub(r" please$", "", command)
    if re.fullmatch(
        r"start over|reset|original (?:view|picture)",
        command,
    ):
        return "choose", 2
    for i, pattern in enumerate(TRIALS[skill]):
        if re.fullmatch(pattern, command):
            return "choose", i
    if re.search(
        r"\b(?:not|never|don't|no|or)\b",
        command,
    ):
        return RETRY
    numbers = ordinals(command)
    if len(numbers) == 1:
        if not addresses_card(command, skill):
            return REDIRECT
        return "choose", next(iter(numbers))
    return RETRY if numbers else None


# Near homophones can look like a change of topic. They are grounds only to
# listen again. Never use a substituted word to submit a choice or a reason.
MISHEARD = (
    (re.compile(r"\bk(nights?)\b"), r"\1"),
    (
        re.compile(
            r"\b(?:counted|saw|found|got) for (?=(?:matching )?(?:nights?|days?|rows?)\b)"
        ),
        "counted ",
    ),
    (re.compile(r"\bcounted (?:\d+|\w+) notes\b"), "counted nights"),
    (re.compile(r"\b(?:will|may|could|might|can) glue\b"), "glow"),
    (re.compile(r"\b(?:old|previous|missing|strong|new) wins?\b"), "wind"),
    (re.compile(r"\b(?:come wind|tom wind|comwind)\b"), "wind"),
    (re.compile(r"\b(?:just |be )?lock(?:ed)?\b"), "luck"),
)


def ask_to_repeat(q, skill):
    if skill == 1 and re.fullmatch(rf"(?:{NUMBER}) and (?:10|ten)", q):
        return True
    if skill == 3 and q == "come when dismissing":
        return True
    # Topic checks still reject unrelated extra nouns such as "at a hotel".
    for pattern, replacement in MISHEARD:
        fixed, n = pattern.subn(replacement, q)
        if n and addresses_card(fixed, skill):
            return True
    return False


def island_move(q, b, ordinals, cont, results, winds):
    task = b["task"]
    if task == "basis" and re.fullmatch(
        r"(?:let me )?(?:choose again|try my choice again|change my (?:answer|choice)|i meant another one|wrong option)",
        q,
    ):
        return "rethink", 0
    if task in ("basis", "puzzle", "observe") and UNSURE.fullmatch(q):
        return "unsure", 0
    if task == "reflect" and (request := polite_trial(q, b.get("subject"))):
        return request
    if re.search(QUESTION, q):
        return None
    if re.search(CAUTION, q):
        return RETRY
    if task == "reflect" and "subject" in b:
        experiment = trial(q, b["subject"], ordinals)
        if experiment:
            return (
                ("experiment", experiment[1])
                if experiment[0] == "choose"
                else experiment
            )
        if re.search(
            r"try again|\b(?:night|nights|ten|hundred|experiment)\b",
            q,
        ):
            # Do not let the generic 'try again' advance past the lab.
            # A recognizer's alternate reading may still ask for confirmation.
            return None
    if task in ("reflect", "dock"):
        return (
            ("advance", 0)
            if re.search(results[1] if task == "dock" else cont, q)
            and not re.search(
                r"\b(?:not|never|don'?t|stop|no)\b",
                q,
            )
            else None
        )
    skill = b.get("subject")
    if type(skill) is not int or skill not in range(4):
        raise ValueError("island")
    if task == "observe":
        return observation(q, skill)
    if ask_to_repeat(q, skill):
        return RESTATE
    if task == "puzzle":
        return choice(q, skill, b.get("cards"), ordinals)
    outcome = reason(q, skill, winds)
    if outcome and outcome[0] == "proof" and not addresses_card(q, skill):
        # A homophone or partial transcription is not a reliable explanation.
        return REDIRECT
    return outcome
