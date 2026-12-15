"""Offline QA only. Synthesizes imaginary student lines. Never opens an input device."""

from pathlib import Path
import subprocess as sp
import sys

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / "build/qa/speech"
LINES = {
    "en": {
        "yes": "Yes, please.",
        "no": "No.",
        "vote_mix": "I choose number one or number two.",
        "negative": "I do not want to go to the left.",
        "reason_wrong": "It will definitely rain every time.",
        "box_question": "Why put it in the box?",
        "help_mixed": "I need a teacher. I choose number two.",
        "choice1": "I choose number one.",
        "choice2": "I choose number two.",
        "choice3": "I choose number three.",
        "guess": "I think a storm is more likely.",
        "sure": "A storm is certain.",
        "even": "Both are equal.",
        "pause": "Pause the game.",
        "resume": "Keep going.",
        "play": "Let's play again.",
        "port": "Return to port.",
        "box": "I will protect one lantern in the box.",
        "deck": "Deck three.",
        "tow": "Tow five.",
        "conflict": "A box or the deck.",
        "why": "Why do we need both clues?",
        "count": "How many storms were there?",
        "trivia": "Can we talk about dinosaurs?",
        "hint": "Can you give me a hint?",
        "ice": "Let's try the ice route.",
        "left": "Go to the left.",
        "middle": "Go to the middle.",
        "right": "Go to the right.",
        "dark": "Take the dark one.",
        "both": "Gusty wind and dark sky.",
        "observe": "I saw a storm.",
        "clear": "The sky was clear.",
        "continue": "Keep sailing.",
        "review": "Storms lead.",
        "transfer": "Check ice days.",
        "again": "Please say that again.",
        "slow_repeat": "Could you repeat the question more slowly?",
        "slow_word": "Please speak more slowly.",
        "because": "There were three clear days in our log.",
        "small": "The sample is too small.",
        "transfer_why": "About eight out of ten days could be wet.",
        "cover": "I will cover the cargo.",
        "continue_story": "I am ready.",
        "zero_days": "I counted zero days.",
        "one_day": "I counted one day.",
        "two_days": "I counted two days.",
        "three_days": "I counted three days.",
        "seven": "I counted seven days.",
        "ten": "I counted ten days.",
        "onecrate": "One crate.",
        "twocrates": "Two crates.",
        "hold": "Hold back.",
        "top": "Top lane.",
        "bottom": "Bottom lane.",
        "take": "Take it.",
        "skip": "Pass.",
        "leap": "Jump.",
        "give": "I need a teacher.",
        "log": "Check the records from new days.",
        "fresh": "See if it works on new days.",
        "finish": "Please return to port.",
    },
}
ISLAND_LINES = {
    "en": {
        "wind_changed": "The wind changed.",
        "changed": "The weather was different.",
        "pair": "I checked both the wind and the sky.",
        "absence": "We have no ice wind records.",
        "unsure": "I am not sure.",
        "glow": "They glow more often.",
        "no_light": "They stay dark more often.",
        "equal_nights": "It is a tie.",
        "meaning": "What does evidence mean?",
        "another": "Can you give me an example?",
        "how_play": "How do I play?",
        "eight_nights": "I counted eight nights.",
        "four_nights": "Four nights matched.",
        "ten_glows": "I expect eight in ten.",
        "chance": "It could go either way. It is not a guarantee.",
        "few": "The sample is too small.",
        "more": "Collect new matches.",
        "logb": "I choose log B.",
        "no_calm": "Calm wind is missing.",
        "always": "It is guaranteed.",
        "onlysky": "Sky only.",
        "both_lab": "Both clues.",
        "ten_again": "Try ten nights.",
        "hundred": "Try a hundred nights.",
        "dark_lab": "Add a dark night.",
        "glow_lab": "Add a glow.",
        "old_lab": "Old wind.",
        "new_lab": "Missing wind.",
        "reset_lab": "Start over.",
        "unrelated": "What is the capital of France?",
        "ready": "I am ready.",
    },
}
# Keep follow-up utterances out of the original first-pass benchmark.
RESTATEMENTS = {
    "restated_calm": "We have no record of a calm wind.",
    "restated_gusty": "We have no record of a gusty wind.",
    "restated_ice": "We have no record of an ice wind.",
}

VOYAGE_LIMIT = {"too_many": "I choose nine crates."}
VOYAGE_REPLIES = {
    "load_two": "Load two crates.",
    "choose_two": "I choose two crates.",
    "choose_none": "I choose zero crates.",
    "hold_none": "No crates.",
    "let_go": "Let this one go.",
}

if __name__ == "__main__":
    DEST.mkdir(exist_ok=True, parents=True)
    for lang, sentences in LINES.items():
        for key, words in (
            sentences
            | ISLAND_LINES[lang]
            | RESTATEMENTS
            | VOYAGE_REPLIES
            | VOYAGE_LIMIT
        ).items():
            name = DEST / f"{lang}-{key}"
            if name.with_suffix(".wav").exists() and "--force" not in sys.argv:
                continue
            voice = "Samantha"
            sp.run(
                [
                    "/usr/bin/say",
                    "-v",
                    voice,
                    "-r",
                    "155",
                    "-o",
                    str(name.with_suffix(".aiff")),
                    words,
                ],
                check=True,
            )
            sp.run(
                [
                    "ffmpeg",
                    "-y",
                    "-loglevel",
                    "error",
                    "-i",
                    str(name.with_suffix(".aiff")),
                    "-ac",
                    "1",
                    "-ar",
                    "16000",
                    "-c:a",
                    "pcm_s16le",
                    str(name.with_suffix(".wav")),
                ],
                check=True,
            )
            name.with_suffix(".aiff").unlink()
    print(
        "Synthetic inputs",
        sum(map(len, LINES.values())) + sum(map(len, ISLAND_LINES.values())),
        "plus",
        len(RESTATEMENTS),
        "rephrased reasons and",
        len(VOYAGE_REPLIES),
        "rephrased voyage moves and one unavailable quantity",
    )
