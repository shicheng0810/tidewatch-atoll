"""Exercise a freshly unpacked classroom in the isolated Debian test guest.

Only synthetic input. Launch the same executable and fetch the same local page
as the browser. x64 runs through Rosetta or Wine; neither is native Windows.
"""

import argparse
import hashlib
from http.client import HTTPConnection
import json
from pathlib import Path
import select
import subprocess as sp
import sys
import time
import wave

parser = argparse.ArgumentParser()
parser.add_argument("bundle", type=Path)
parser.add_argument("samples", type=Path)
parser.add_argument("--auto-stop", action="store_true")
args = parser.parse_args()
base = args.bundle.resolve()
windows = (base / "runtime/python.exe").is_file()
sys.path.insert(0, str(base / "radio"))
from coach import HELP, PORTS  # noqa: E402 (load the extracted application)

assert (base / "radio/offline.flag").is_file()
binary = (
    ["/usr/lib/wine/wine64", "runtime/python.exe"]
    if windows
    else ["/usr/bin/python3", "-S"]
)
child = sp.Popen(
    binary
    + [
        "-B",
        "-E",
        "-s",
        "-u",
        "-X",
        "utf8",
        "radio/server.py",
        "--no-open",
        "--port",
        "0",
    ],
    cwd=base,
    stdin=sp.DEVNULL,
    stdout=sp.PIPE,
)
start = time.monotonic()
assert select.select([child.stdout], [], [], 65)[0], "No local classroom"
origin, mark, secret = child.stdout.readline().decode().strip().partition("#")
assert mark and origin.startswith("http://127.0.0.1:") and secret
port = int(origin.rstrip("/").split(":")[-1])
origin = origin.rstrip("/")


def request(route, data=None, task=""):
    http = HTTPConnection("127.0.0.1", port, timeout=26)
    headers = {"Authorization": "Bearer " + secret, "Origin": origin}
    if data is not None:
        if task:
            headers["X-Lesson-Task"] = task
            headers["Content-Type"] = "application/octet-stream"
        else:
            headers["Content-Type"] = "application/json"
            data = json.dumps(data).encode()
    http.request("GET" if data is None else "POST", route, body=data, headers=headers)
    response = http.getresponse()
    result = response.read()
    assert response.status == 200, (route, response.status)
    http.close()
    return result if data is None else json.loads(result)


def check_turn(language, key, onset=None):
    with wave.open(str(args.samples / (language + "-" + key + ".wav")), "rb") as stream:
        assert (
            stream.getsampwidth() == 2
            and stream.getnchannels() == 1
            and stream.getframerate() == 16000
        )
        pcm = stream.readframes(stream.getnframes())
    begin = time.monotonic()
    trial = key in ("ten_again", "hundred")
    reasons = {"restated_calm": 13, "restated_gusty": 14, "restated_ice": 15}
    task = "basis" if key in reasons else "reflect" if trial else "pick"
    if onset is not None:
        # Both 32 and 52 ms caused an empty result on the original short clip.
        # Keep the same onset and browser's trailing silence in the guest.
        task = "freight"
        pcm = bytes(onset * 32) + pcm + bytes(480 * 32)
    heard = request("/api/asr/" + language, pcm, task)
    elapsed = time.monotonic() - begin
    board = dict(
        active=True,
        room=True,
        turn=0,
        people=1,
        revision=1,
        phase="claim",
        task="pick",
        ready=True,
        options=3,
        assigned=False,
        scope="independent",
        route="twins",
        leg=0,
        wind="gusty",
        sky="dark",
        matches=10,
        storms=7,
        available=list(HELP + PORTS),
    )
    if trial:
        board.update(
            task="reflect",
            subject=1,
            phase="lesson",
            scope="island",
            available=list(HELP),
        )
    if key in reasons:
        board.update(
            task="basis",
            subject=3,
            phase="lesson",
            route="ice",
            scope="island",
            cards=[52, 51, 50],
            available=list(HELP),
        )
    if task == "freight":
        board.update(
            task=task,
            phase="load",
            scope="voyage",
            loads=[0, 1, 2, 3] if key == "choose_two" else [1, 2, 3],
        )
    assert heard.get("text"), (key, onset, "not recognized")
    packet = request(
        "/api/ask",
        {
            "state": board,
            "question": heard["text"],
            "alternative": heard.get("alternative", ""),
        },
    )["packet"]
    label = key if onset is None else f"{key}-{onset}ms"
    print(language, label, packet, round(elapsed, 3), "seconds", flush=True)
    if task == "freight":
        assert packet["turn"] == 0 and packet["revision"] == 1
        if key == "too_many":
            assert (packet["op"], packet["value"]) == ("repair", 1)
        else:
            assert packet["op"] in ("choose", "propose")
            assert packet["value"] == board["loads"].index(2)
    elif trial:
        assert packet["op"] in ["experiment", "propose"] and packet["value"] == int(
            key == "hundred"
        )
    elif key in reasons:
        assert packet == dict(op="proof", value=reasons[key], revision=1, turn=0)
    elif key == "ice":
        assert packet["action"] == "ice"
    else:
        assert packet["op"] in ["choose", "propose"] and packet["value"] == 1


def check_reasoning():
    # Use the installed interpreter and board protocol, not the checkout.
    checks = (
        (0, "Four nights match", ("proof", 4)),
        (0, "We only checked the sky on four nights", ("hint", None)),
        (0, "I did not count four.", ("repair", 1)),
        (1, "It is not guaranteed.", ("proof", 11)),
        (1, "I don't think it could go either way.", ("repair", 1)),
        (2, "It could be luck", ("proof", 12)),
        (2, "It cannot be luck", ("repair", 1)),
        (3, "There is no record of a strong wind.", ("proof", 14)),
        (3, "We already have records for ice.", ("repair", 1)),
        (0, "I stayed four nights at a hotel", ("refocus", None)),
        (1, "I might not go to school tomorrow", ("refocus", None)),
        (2, "There are too few samples of cake", ("refocus", None)),
        (3, "I missed my calm wind class", ("refocus", None)),
        (3, "I need more time to think", ("pause", 0)),
        (0, "What does gusty mean?", ("word_gusty", None)),
        (1, "What does likely mean?", ("word_likely", None)),
        (2, "What's a sample?", ("word_sample", None)),
        (3, "What is evidence?", ("word_evidence", None)),
        (3, "Can I try another example?", ("example", None)),
        (1, "How do I play?", ("guide_speak", None)),
    )
    for subject, words, expected in checks:
        state = dict(
            active=True,
            room=True,
            turn=2,
            people=5,
            revision=22,
            phase="lesson",
            task="basis",
            ready=True,
            options=3,
            assigned=False,
            scope="island",
            route=("wind", "twins", "thin", "ice")[subject],
            leg=0,
            wind="gusty",
            sky="dark",
            matches=10,
            storms=7,
            available=list(HELP),
            subject=subject,
            cards=([12, 11, 10], [30, 22, 28], [40, 41, 42], [52, 51, 50])[subject],
        )
        packet = request("/api/ask", {"state": state, "question": words})["packet"]
        result = (packet.get("op", packet.get("action")), packet.get("value"))
        assert result == expected, (subject, result, expected)
        assert packet["revision"] == 22 and packet.get("turn", 2) == 2
    # Conflicting explanations must not get counted as an answer.
    for first, other, value in (
        ("Come when dismissing.", "Calm wind is missing.", 1),
        ("It is conwind.", "It is calm wind.", 1),
        ("Ice wind.", "Calm wind.", 0),
    ):
        state.update(subject=3, route="ice", cards=[52, 51, 50])
        pkt = request(
            "/api/ask", {"state": state, "question": first, "alternative": other}
        )["packet"]
        assert pkt == dict(op="repair", value=value, revision=22, turn=2), pkt
    print("PASS: 3 ungraded requests to restate a reason")
    print(
        "PASS:",
        len(checks),
        "English explanation, refocus, word help and pause checks",
        flush=True,
    )


try:
    assert 'id="studio"' in request("/").decode()
    assert (
        hashlib.sha256(request("/index.pck")).digest()
        == hashlib.sha256((base / "build/web/index.pck").read_bytes()).digest()
    )
    while True:
        status = request("/api/status", {})
        if "loading" not in status["asr"].values() or time.monotonic() - start > 90:
            break
        time.sleep(0.3)
    print("Ready", round(time.monotonic() - start, 2), status, flush=True)
    assert status["asr"] == {"en": "ready"}
    assert (
        status["voice"] == status["meaning"] == "off"
        and not status["cloud"]
        and not status["realtime"]
    )
    check_reasoning()
    for language in ("en",):
        for name in (
            "choice2",
            "guess",
            "ice",
            "ten_again",
            "hundred",
            "restated_calm",
            "restated_gusty",
            "restated_ice",
        ):
            check_turn(language, name)
        for onset in (32, 52):
            check_turn(language, "twocrates", onset)
        check_turn(language, "choose_two", 52)
        check_turn(language, "too_many", 32)
    if args.auto_stop:
        assert child.wait(timeout=110) == 0
        print("Clean shutdown after closing classroom.", flush=True)
    print("PASS: offline English recognition and local game control", flush=True)
finally:
    if child.poll() is None:
        child.terminate()
        child.wait(timeout=12)
