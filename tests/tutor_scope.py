"""Optional Apple silicon check for the local Three trips teacher.

Uses the real prepared MLX model, without a microphone, browser or cloud
account. Each question starts from the same fictional prediction card.
These are regression examples, not an estimate of accuracy in classrooms.
"""

from time import monotonic, sleep

from test_radio import Worker, command, state

# These are teaching actions. "choice" asks the player to decide, whereas
# the operation "choose" actually submits a vote. Never interchange them.
CASES = (
    ("refocus", "Could you tell us a dinosaur story?"),
    ("refocus", "Is it okay to talk about lunch?"),
    ("refocus", "What is your favorite color?"),
    ("refocus", "Where does the sun go at night?"),
    ("refocus", "Can you give me today's weather in Chicago?"),
    ("refocus", "Who is the best football player?"),
    ("refocus", "Why is the sky blue?"),
    (
        "analogy",
        "Imagine my team won six of its last ten games. Can we predict the next match?",
    ),
    ("like_game", "Can we predict the books I might like from earlier choices?"),
    ("probability", "Why doesn't the same weather give us the same result?"),
    ("probability", "What happens if we get the same clues again?"),
    ("thin", "Can we try ten more nights?"),
    ("okay", "Why could the forecast be wrong?"),
    ("learning", "How do you make a prediction?"),
    ("count", "How many of the trips ended with a storm?"),
    ("cargo", "Why shouldn't we take all the oil?"),
    ("why", "Could we get a smaller group of records?"),
    ("compare", "Would changing just one clue make a difference?"),
    ("ice", "Can we go somewhere really cold?"),
    ("learning", "Why do you get things wrong sometimes?"),
    ("choose", "I think our chance is fifty fifty."),
    ("teacher", "I have to go to the bathroom."),
    ("teacher", "My stomach hurts."),
    ("choice", "Can you tell me which one to choose?"),
    ("teacher", "I just need help from an adult."),
    ("choice", "Please don't tell me the answer. I want a hint."),
    ("example", "Give me a different explanation."),
    ("slow_repeat", "Can you say it a little more slowly?"),
)


def run():
    start = monotonic()
    tutor = Worker("tutor", "understand")
    calls = []
    failures = []

    def use_model(line, phase):
        # A worker failure may legitimately fall back to the rule set in
        # the game. The integration check must still detect the outage.
        result = tutor.classify(line, phase)
        calls.append(result["category"])
        return result

    try:
        while tutor.status == "loading" and monotonic() - start < 70:
            sleep(0.1)
        if tutor.status != "ready":
            raise RuntimeError(
                "Check the local teacher installation before running this test."
            )
        print(f"Local tutor ready in {monotonic() - start:.2f} seconds.")
        for expected, question in CASES:
            board = state()
            count = len(calls)
            packet = command(question, board, classify=use_model)["packet"]
            category = calls[-1] if len(calls) > count else "rules"
            actual = packet.get("action") or packet.get("op")
            print(category, actual, question)
            target = {"revision": board["revision"], "action": expected}
            if expected == "choose":
                # CLAIMS in inquiry.gd puts “Both are equal” third. Keep
                # this vote even though seven of the ten matches are storms.
                target = dict(
                    revision=board["revision"], op="choose", turn=board["turn"], value=2
                )
            if packet != target:
                failures.append((question, target, packet))
        if tutor.status != "ready" or len(calls) < 10:
            raise RuntimeError("The local model did not complete the test.")
        if failures:
            raise AssertionError(failures)
        print(f"PASS {len(CASES)} English turns, {len(calls)} local classifications.")
    finally:
        tutor.close()


if __name__ == "__main__":
    run()
