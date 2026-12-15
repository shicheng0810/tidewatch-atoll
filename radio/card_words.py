"""Bound the subject of a scored utterance to the current island exercise.

A recognized label or count is necessary, but it is not sufficient. For example
"dark chocolate" is not a forecast, and "four nights at a hotel" is not a count
of matches. The recognizer is intentionally conservative: unknown content is a
chance to rephrase, with the same card and seat and no grade. No word here
depends on the current answer, random seed or student history.
"""

import re


COMMON = """
a about after again agree all also always an and answer any are aren't at b be because been
being believe both by c can can't cannot choice choose chose correct could couldn't did
didn't do does doesn't don't each eight else even every expect feel first five for four from
go got guess had has hasn't have haven't here how i i'd i'll i'm i've in is isn't it it's
its just know last let's look made make may me might more most my never next nine no not now
number of ok okay on one only option other our out pick pixel please prefer really response
right roughly same say second see select selecting seven should six so some something still
suppose sure take ten that that's the them then there there's these they they're think third
this those three to together true two vote want was wasn't we we'll we're we've well were
weren't will with won't would wrong yes you your zero
"""

OBSERVATIONS = """
alike another based big book books breeze bright calm case cases change changed check clear
cloud clouds clue clues cold condition conditions count counted current data day days enough
entries entry event events evidence exactly example examples facts feature features fit
fitted found gentle group groups gusts gusty happen happened happening ice icy included
journal like log logs lost many match matched matches matching much must night nights
notebook observation observations ones over quiet rain rainy record recorded recording
records result results row rows sample samples set shows sign signs similar skies sky start
storm strong test tests thinking time times total totally trials tried under weather wind
winds without yet
"""

LIGHT = """
as balanced between brighter common commoner dark darker darkness dim draw either equal equally
fifty fifty-fifty frequently get glow glowed glowing glows half less light lights likely lit
numbers off often outcomes remain remains shine shines shining split stay stayed stays than
tie tied turned turns unlit up usually way
"""

ODDS = """
absolute accurate actually alternative anything anyway certain certainty chance confident
definite definitely different differently differs either end estimate expecting fact fail
forecast forecasted forecasts get guarantee guaranteed guarantees happens incorrect less
likely maybe mean means miss misses necessarily need neither outcome pattern percent
possibilities possibility possible possibly predict predicted prediction predictions
probability probably promise promises prove room says single sometimes surely surprise
surprises tells than truly way
"""

SIZE = """
affected affects behind best better biggest chance changes coincidence collect collected
compare conclusions couple difference effect extra few fewer fluke fool gather give gives
handful high increase insufficient large larger largest limited little long longer longest
lot luck lucky matter necessarily need new once percentage perfect proves random rate rates
real reliable represent representative sampled shift short show single size sizes small
smaller smallest statistics tell tiny too trust twice typical unlucky usually very
"""

WIND = """
absent alone available before certain certainly collect collecting definitely different
earlier existing extra few find freezing fresh frozen gather get going guarantee gust high
include information kind kinds known lack lacking lacks learn little logbook missing need
needs new none observe observed old present previous promise put recent saw seen today
tonight try type unseen use using wait watch windy
"""

# Keep unsupported words and punctuation visible to the topic check.
TOKENS = re.compile(r"[a-z]+(?:'[a-z]+)*|[0-9]+|[^\s.,'!，。、！…“”‘’/：:-]")


def vocabulary(*topics):
    return frozenset(" ".join((COMMON, OBSERVATIONS, *topics)).split())


SUBJECTS = (
    vocabulary(LIGHT),
    vocabulary(LIGHT, ODDS),
    vocabulary(SIZE, LIGHT),
    vocabulary(WIND, LIGHT),
)


def addresses_card(phrase, subject):
    words = SUBJECTS[subject]
    return all(
        token.isdecimal() or token in words or (subject == 1 and token == "twice")
        for token in TOKENS.findall(phrase)
    )
