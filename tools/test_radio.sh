#!/bin/bash
# Isolated Chromium profiles with a synthetic input stream. No API or microphone.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/qa
if [[ ! -s build/web/index.pck ]]; then
    echo 'Export the matching build first with tools/build.sh web' >&2
    exit 2
fi
run_case() {
    local result="$1"
    shift
    local file="build/qa/radio-$result.log"
    printf '%-25s' "$result"
    if ! "$@" >"$file" 2>&1; then
        echo FAILED
        tail -18 "$file" >&2
        return 1
    fi
    if ! grep -E 'PASS|Text classroom passed|^OK$|^Synthetic inputs' "$file" | tail -1; then
        echo 'No completion marker' >&2
        return 1
    fi
}
bridge() {
    run_case rules python3 -B tests/test_radio.py
    run_case language python3 -B tests/teacher_language.py
    run_case words python3 -B tests/word_help.py
    run_case recordings python3 -B tests/voices.py
    run_case logbook node tests/logbook.mjs
    run_case text node tests/voice_text.mjs
    run_case panel node tests/mic_state.mjs
    run_case viewport node tests/studio_layout.mjs
    run_case islands node tests/islands.mjs
    run_case class-five node tests/island_crew.mjs
    run_case story env QUIET=1 node tests/voyage_web.mjs
}
fixture() {
    run_case fixtures python3 -B tests/speech_fixtures.py
}
voice() {
    run_case actions python3 -B tests/speech_actions.py
    run_case attempts node tests/voyage_attempts.mjs
    run_case voyage-replies python3 -B tests/voyage_replies.py
    run_case observation python3 -B tests/island_speech.py
    run_case meanings python3 -B tests/teacher_speech.py
    run_case meanings-uk python3 -B tests/teacher_speech.py --uk
    run_case words-us python3 -B tests/word_help.py --audio
    run_case words-uk python3 -B tests/word_help.py --audio --uk
    run_case pace node tests/pace.mjs
    run_case recovery node tests/recovery.mjs
    run_case mic-check node tests/mic_check.mjs
    run_case demo node tests/rehearsal.mjs
    run_case class-five-spoken env ACOUSTIC=1 LANGUAGE_OF_CLASS=en node tests/island_crew.mjs
    run_case crew env SPEAKERS=10 node tests/voice_crew.mjs
    run_case sail-en env LANGUAGE_OF_CLASS=en node tests/voice_web.mjs
    run_case islands-en env LANGUAGE_OF_CLASS=en ACOUSTIC=1 node tests/islands.mjs
}
MODE="${1:-fast}"
case "$MODE" in
    fast) bridge ;;
    speech) fixture; voice ;;
    all) bridge; fixture; voice ;;
    story)
        fixture
        run_case campaign-en env LANGUAGE_OF_CLASS=en node tests/voyage_voice.mjs ;;
    hour)
        fixture
        run_case one-hour env SPEAKERS=5 DURATION=3610 node tests/classroom_voice.mjs ;;
    portable)
        if [[ ! -x "${CLASSROOM_APP:-}" ]]; then
            echo 'Set CLASSROOM_APP to the executable inside an extracted classroom package.' >&2
            exit 2
        fi
        fixture
        run_case packaged-text node tests/voice_text.mjs
        run_case packaged-check node tests/mic_check.mjs
        run_case packaged-en env LANGUAGE_OF_CLASS=en ACOUSTIC=1 node tests/islands.mjs ;;
    *) echo 'Usage: tools/test_radio.sh [fast|speech|all|story|hour|portable]' >&2; exit 2 ;;
esac
echo "Passed $MODE radio suite."
