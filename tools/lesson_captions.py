"""Locate both speakers' actual recordings in the mixed audio, then add optional captions.

Run with the local narrator environment after tools/lesson_video.mjs. No pupils'
voices, system recordings, cloud services or generated transcripts are used.
"""

from collections import Counter
import json
import shutil
from pathlib import Path
import re
import subprocess as sp
import tempfile
import textwrap

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parents[1]
VERSION = json.loads((ROOT / "package.json").read_text())["version"]
OUT = ROOT / "build/classroom" / VERSION
WORK = ROOT / "build/lesson-camera/subtitles"
LINES = json.loads((ROOT / "game/content/radio.json").read_text())
RATE = 3000
TAKES = json.loads((WORK.parent / "learner/takes.json").read_text())
LINES.update({"player_" + k: v["words"] for k, v in TAKES.items()})


def output(*args):
    return sp.check_output(args, stdin=sp.DEVNULL)


def mono(path):
    return np.frombuffer(
        output(
            "ffmpeg",
            "-v",
            "error",
            "-i",
            path,
            "-vn",
            "-ac",
            "1",
            "-ar",
            str(RATE),
            "-f",
            "f32le",
            "-",
        ),
        dtype="<f4",
    )


def locate(movie):
    # Match each standalone recording to the final mix. Short fragments
    # of a queued or interrupted line must never generate a complete caption.
    x = mono(movie)
    length = 1 << (len(x) + RATE * 30).bit_length()
    xf = np.fft.rfft(x, length)
    energy = np.r_[0, np.cumsum(x * x, dtype=np.float64)]
    matches = []
    for key in LINES:
        if key.startswith("player_"):
            y = mono(WORK.parent / "learner" / ("en-" + key[7:] + ".wav"))
        else:
            source, rate = sf.read(
                ROOT / "game/audio/radio" / (key + ".ogg"), dtype="float32"
            )
            assert rate == RATE * 8 and source.ndim == 1
            y = source[: len(source) // 8 * 8].reshape((-1, 8)).mean(axis=1)
        m = len(y)
        correlation = np.fft.irfft(xf * np.conj(np.fft.rfft(y, length)), length)[
            : len(x) - m + 1
        ]
        norm = np.sqrt(np.maximum(0.0001, energy[m:] - energy[:-m]) * np.dot(y, y))
        similarity = correlation / norm
        while True:
            onset = int(np.argmax(similarity))
            value = float(similarity[onset])
            if value < 0.75:
                break
            matches.append((onset, key, y, value))
            similarity[max(0, onset - RATE) : onset + RATE] = 0
    return sorted(matches, key=lambda x: x[0])


def caption_lines(key, samples):
    en = re.split(r"(?<=[.!?]) ", LINES[key])
    duration = len(samples) / RATE
    if len(en) == 1 or (duration <= 4.3 and len(LINES[key]) <= 68):
        yield 0.0, duration, LINES[key]
        return
    # Split at a natural silence between complete sentences. Keep short
    # phrases on screen together for beginning English readers.
    best = min(
        range(1, len(en)),
        key=lambda j: abs(len(" ".join(en[:j])) - len(" ".join(en[j:]))),
    )
    lead, tail = " ".join(en[:best]), " ".join(en[best:])
    estimate = duration * len(lead) / len(LINES[key])
    squares = np.r_[0, np.cumsum(samples * samples, dtype=np.float64)]
    over = int(0.08 * RATE)
    window = np.maximum(0, squares[2 * over :] - squares[: -2 * over]) / (2 * over)
    at = (np.arange(len(window)) + over) / RATE
    cost = np.log(1e-6 + window) + 4 * (at - estimate) ** 2
    cost[(at < 1.1) | (at > duration - 1.1)] = np.inf
    cut = float(at[np.argmin(cost)])
    assert 1 <= cut <= duration - 1
    yield 0.0, cut, lead
    yield cut, duration, tail


def tracks(matches):
    data = []
    for i, (t, key, wave, confidence) in enumerate(matches):
        speaker = "Player" if key.startswith("player_") else "Pixel"
        for a, b, en in caption_lines(key, wave):
            start = round(t / RATE + a, 3)
            until = round(t / RATE + b, 3)
            if i + 1 < len(matches):
                until = min(until, round(matches[i + 1][0] / RATE, 3) - 0.001)
            assert not data or start >= data[-1][1]
            assert 0.35 < until - start < 8 and en, (key, en, start, until)
            data.append([start, round(until, 3), f"[{speaker}] {en}"])
    return data


def stamp(value):
    minutes, t = divmod(int(round(value * 1000)), 60000)
    return f"00:{minutes:02d}:{t // 1000:02d}.{t % 1000:03d}"


def checksum(path):
    return output(
        "ffmpeg",
        "-v",
        "error",
        "-i",
        path,
        "-map",
        "0:v:0",
        "-map",
        "0:a:0",
        "-c",
        "copy",
        "-f",
        "streamhash",
        "-hash",
        "sha256",
        "-",
    )


def mux(movie, path, count):
    with tempfile.TemporaryDirectory(dir=WORK) as folder:
        dest = Path(folder) / movie.name
        sp.run(
            [
                "ffmpeg",
                "-v",
                "error",
                "-nostdin",
                "-i",
                movie,
                "-i",
                path,
                "-map",
                "0:v:0",
                "-map",
                "0:a:0",
                "-map",
                "1:0",
                "-c",
                "copy",
                "-c:s",
                "mov_text",
                "-metadata:s:s:0",
                "language=eng",
                "-metadata:s:a:0",
                "language=eng",
                "-metadata:s:s:0",
                "handler_name=English",
                "-disposition:s:0",
                "0",
                "-movflags",
                "+faststart",
                dest,
            ],
            check=True,
        )
        assert checksum(dest) == checksum(movie), "Game audio or video changed"
        track = output(
            "ffmpeg", "-v", "error", "-i", dest, "-map", "0:s:0", "-f", "webvtt", "-"
        ).decode()
        assert track.count(" --> ") == count
        # Replacing a file by renaming out of short-lived staging directories
        # can race the sync client in Documents. Retain the approved master
        # in a local build cache and publish a checked, independent copy.
        masters = ROOT / "build/lesson-camera/masters.nosync"
        masters.mkdir(exist_ok=True)
        source = masters / movie.name
        shutil.copyfile(dest, source)
        shutil.copyfile(source, movie)
        assert checksum(source) == checksum(movie)


def check(tag, segments):
    cuts = json.loads((WORK.parent / "timing.json").read_text())["cuts"]
    spans = json.loads((WORK.parent / "chapters.json").read_text())[tag]["spans"]
    expected = []
    elapsed = 0
    for first, last in spans:
        for item in cuts:
            at = (item["at"] - cuts[0]["at"]) / 1000
            if item["id"].startswith("say-") and first - 0.025 <= at < last - 0.025:
                expected.append((elapsed + at - first, "player_" + item["input"]))
        elapsed += last - first
    heard = [(t / RATE, k) for t, k, *_ in segments if k.startswith("player_")]
    print(
        tag,
        "matched",
        len(segments),
        "phrases including",
        len(heard),
        "player takes",
        Counter(k for t, k, *_ in segments if not k.startswith("player_")),
        flush=True,
    )
    assert len(heard) == len(expected), (heard, expected)
    for (t, k), (goal, phrase) in zip(heard, expected):
        assert k == phrase and abs(t - goal) < 0.13, (k, t, phrase, goal)
    assert len(segments) - len(heard) == {"full": 35, "preview": 17}[tag], (
        "Check the Pixel recordings for silence or truncation"
    )
    return len(heard)


def main():
    WORK.mkdir(exist_ok=True, parents=True)
    for tag, extra in [("full", ""), ("preview", "-preview")]:
        movie = OUT / ("Tidewatch-lesson" + extra + ".mp4")
        segments = locate(movie)
        count = check(tag, segments)
        rows = tracks(segments)
        path = WORK / f"{tag}-en.vtt"
        lines = ["WEBVTT\n"]
        for start, end, en in rows:
            words = textwrap.fill(en, 42)
            lines.append(f"{stamp(start)} --> {stamp(end)}\n{words}\n")
        path.write_text("\n".join(lines), encoding="utf-8")
        (WORK / (tag + ".json")).write_text(
            json.dumps(rows, ensure_ascii=False), encoding="utf-8"
        )
        mux(movie, path, len(rows))
        print(
            f"PASS {tag}: Pixel {len(segments) - count}, player {count}, {len(rows)} English captions. Min correlation {min(d[3] for d in segments):.3f}. Unchanged video and audio.",
            flush=True,
        )


if __name__ == "__main__":
    main()
