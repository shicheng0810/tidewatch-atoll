"""Turn-local pedagogy. Student words stay in this process. A model may pick
an experiment or a way to explain it, never text, grades, ballots or log data.
"""

from dataclasses import dataclass
import http.client
import json
import threading
import time
from scope import interpret, within_request

PORTS = ("twins", "wind", "ice", "thin")
HELP = (
    "hint",
    "why",
    "repeat",
    "cargo",
    "example",
    "okay",
    "uncertain",
    "choice",
    "ask",
    "slow",
    "normal",
    "refocus",
    "teacher",
    "analogy",
    "learning",
    "probability",
    "small_log",
    "count",
    "locked_test",
    "decline",
    "compare",
    "coin",
    "like_game",
)
PHASES = (
    "claim",
    "load",
    "sail",
    "miss",
    "receipt",
    "review",
    "coach",
    "transfer",
    "results",
    "lesson",
)
CLUES = {"gusty": "gusty", "calm": "calm", "ice": "icy"}
SKIES = ("dark", "bright")
NUMBERS = "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty".split()


def number(n):
    return NUMBERS[n] if 0 <= n < len(NUMBERS) else str(n)


def integer(value, limit):
    if type(value) is not int or not 0 <= value <= limit:
        raise ValueError("bad number")
    return value


def member(value, choices):
    if type(value) is not str or value not in choices:
        raise ValueError("bad value")
    # Return the constant rather than any untrusted representation.
    return next(option for option in choices if option == value)


@dataclass(frozen=True)
class State:
    revision: int
    phase: str
    route: str
    wind: str
    sky: str
    matches: int
    storms: int
    leg: int
    needs_help: bool
    allowed: tuple
    assigned: bool
    voyage: bool = False

    @classmethod
    def read(cls, data):
        if type(data) is not dict or data.get("active") is not True:
            raise ValueError("inactive")
        matches = integer(data.get("matches"), 30)
        choices = data.get("available")
        if type(choices) is not list or not 1 <= len(choices) <= len(PORTS + HELP):
            raise ValueError("choices")
        allowed = tuple(member(x, PORTS + HELP) for x in choices)
        if len(allowed) != len(set(allowed)) or not set(HELP).issubset(allowed):
            raise ValueError("unsupported menu")
        return cls(
            integer(data.get("revision"), 10000000),
            member(data.get("phase"), PHASES),
            member(data.get("route"), PORTS),
            member(data.get("wind"), CLUES),
            member(data.get("sky"), SKIES),
            matches,
            integer(data.get("storms"), matches),
            integer(data.get("leg"), 3),
            data.get("needs_help") is True,
            allowed,
            data.get("assigned") is True,
            data.get("scope") == "voyage",
        )

    def immediate(self):
        return self.phase == "claim" or (
            not self.assigned
            and (self.phase == "transfer" or self.phase == "load" and self.leg == 0)
        )


def candidates(state, idea):
    options = [x for x in idea.alternatives if x in state.allowed]
    if idea.reason == "transfer":
        options = [x for x in options if x != state.route]
    if not options:
        if idea.reason in (
            "new_conditions",
            "small_sample",
            "one_clue",
            "replay",
            "transfer",
        ):
            return ("locked_test",)
        return ("ask",)
    if idea.reason == "reason" and state.phase == "sail" and state.needs_help:
        options = ["hint"] + [x for x in options if x != "hint"]
    return tuple(options)


def safe_facts(state, idea, options):
    # No class size, identifiers, transcript, local time or individual behavior.
    return {
        "activity": state.phase,
        "mission": state.route,
        "round": state.leg,
        "reason": idea.reason,
        "more_support": state.needs_help,
        "evidence": "none"
        if not state.matches
        else "small"
        if state.matches < 5
        else "established",
        "allowed": list(options),
    }


RULE = """You guide one cooperative classroom expedition. Select one action from allowed.
When a pupil treats a frequency as a promise, let them try twins. When uncertain,
give an example or a clue. When ready for transfer, try ice (unseen conditions)
or thin (few observations). Wind compares two wind groups. Keep participation
with every pupil. Return exactly one json object such as {"action":"twins"}.
No explanations, other keys or free text."""


def transport(key, payload, timeout):
    client = http.client.HTTPSConnection("api.deepseek.com", timeout=timeout)
    try:
        client.request(
            "POST",
            "/chat/completions",
            json.dumps(payload).encode("utf-8"),
            {
                "Content-Type": "application/json",
                "Authorization": "Bearer " + key,
            },
        )
        response = client.getresponse()
        if response.status != 200:
            raise ValueError("unavailable")
        body = response.read(16385)
        if len(body) > 16384:
            raise ValueError("oversize")
        return json.loads(body)
    finally:
        client.close()


class DeepSeek:
    """Board-side opt-in only. The network worker cannot block the game loop."""

    def __init__(self, key, send=transport, timeout=1.8, limit=60):
        if not key or not key.strip():
            raise ValueError("The opt-in broker requires a key.")
        self._key, self._send, self._timeout = key, send, timeout
        self._gate = threading.Lock()
        self._left = limit
        self._next_at = 0.0

    def pick(self, facts, options):
        if len(options) < 2 or not self._gate.acquire(False):
            return None
        if self._left <= 0 or time.monotonic() < self._next_at:
            self._gate.release()
            return None
        self._left -= 1
        self._next_at = time.monotonic() + 1.0
        job = {
            "model": "deepseek-flash",
            "thinking": {"type": "disabled"},
            "response_format": {"type": "json_object"},
            "max_tokens": 64,
            "temperature": 0.1,
            "messages": [
                {"role": "system", "content": RULE},
                {"role": "user", "content": json.dumps(facts, separators=(",", ":"))},
            ],
        }
        result = []

        def work():
            try:
                data = self._send(self._key, job, self._timeout)
                item = data["choices"][0]
                if item.get("finish_reason") != "stop":
                    return
                answer = json.loads(item["message"]["content"])
                if isinstance(answer, dict) and list(answer) == ["action"]:
                    result.append(member(answer["action"], options))
            except Exception:
                # Never include exceptions, credentials or provider responses in logs.
                pass
            finally:
                self._gate.release()

        worker = threading.Thread(target=work, daemon=True)
        worker.start()
        worker.join(self._timeout)
        return result[0] if result and not worker.is_alive() else None


def live_words(s, reason, action):
    """Only reviewed templates and bounded public weather counts reach the speaker."""
    if s.voyage:
        if action == "count":
            return "Look for the days that match both clues. Can you count just those days in your part of the log?"
        if action == "why" and s.phase == "receipt":
            return "Would you make the same choice tomorrow? Tell me which clue you would use to check it."
        if action == "why" and s.phase == "load":
            return "We can carry more oil, but a storm could cost us more. How much would you risk on this trip?"
        if action == "why":
            return "I compare today's clues with the days in our log. Could two days with matching clues still end differently?"
        if action in PORTS:
            return ""
        if action == "compare":
            return "A dark sky can come with a calm wind or a gust. How could we compare those two groups fairly?"
        return ""
    if action in PORTS:
        if not s.immediate():
            return ""
        if action == "twins":
            return "Let's replay two trips with the same clues. Could their weather be different?"
        if action == "wind":
            return (
                "Let's keep the dark sky, but change the wind. What should we compare?"
            )
        if action == "ice":
            return "Course set for ice. What can we predict without a single ice day?"
        return "Let's start with just two records. How much can two days tell us?"
    if (
        reason in ("new_conditions", "small_sample", "one_clue", "replay", "transfer")
        and action == "why"
    ):
        return (
            "This delivery is already set. Let's finish it, then try a different route."
        )
    if action in ("why", "okay", "count"):
        if not s.matches:
            return "No days match both clues. We can use the sky for a rough guess. What should we collect?"
        head = (
            f"We have {number(s.matches)} matching days and {number(s.storms)} storms."
        )
        if s.storms == 1:
            head = head.replace("one storms.", "one storm.")
        if s.matches == 1:
            head = head.replace("one matching days", "one matching day")
        if s.matches < 5:
            return head + " Could a few more examples change our minds?"
        if s.matches == s.storms * 2:
            return head + " Is either outcome ahead?"
        return head + " Can you work out how many were clear?"
    if action == "hint" and s.phase in ("sail", "miss"):
        return f"Find the {CLUES[s.wind]} wind first. Which of those buoys also shows a {s.sky} sky?"
    return ""


def plan(text, state, adviser=None, classify=None):
    idea = within_request(text, interpret(text, state.phase, classify))
    options = candidates(state, idea)
    picked = (
        adviser.pick(safe_facts(state, idea, options), options)
        if adviser and len(options) > 1
        else None
    )
    action = picked or options[0]
    return {
        "action": action,
        "revision": state.revision,
        "engine": "deepseek" if picked else "local",
        "say": live_words(state, idea.reason, action),
    }
