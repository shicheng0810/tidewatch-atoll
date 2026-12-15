"""Check shipped English text, command paths, print copy and recorded dialogue.

This is a regression check for retired language options. It does not identify
arbitrary spoken languages or measure an actual class's understanding.
"""

import argparse
import json
from pathlib import Path
import re
import subprocess
from zipfile import ZipFile


ROOT = Path(__file__).resolve().parents[1]
VERSION = json.loads((ROOT / "package.json").read_text())["version"]
ROOM = ROOT / "build/classroom" / VERSION
GUIDES = ("CLASSROOM.md", "QUICKSTART.txt", "OFFLINE.txt", "TEACHER.md", "COURSE.md")
RETIRED = re.compile(
    r"[\u3400-\u9fff]|(?:\bChinese\b|\bMandarin\b|bilingual|zh-CN|zh-TW|"
    r"ggml-small\.bin|spoken language|[\"']zh[\"']|/api/(?:asr|rehearse|check)/zh\b)",
    re.IGNORECASE,
)
EXPECTED_MODELS = {"ggml-base.en.bin", "ggml-silero-v6.2.0.bin"}


def check(label, text):
    found = RETIRED.search(text)
    assert not found, (label, text.count("\n", 0, found.start()) + 1, found[0])


def read(path):
    text = path.read_text(encoding="utf-8-sig")
    check(path, text)
    return text


def source():
    count = 0
    for p in (ROOT / "game").rglob("*"):
        if p.suffix in {".gd", ".tscn", ".json", ".tres", ".godot"} and p.is_file():
            if ".godot" in p.parts:
                continue
            read(p)
            count += 1
    assert count > 20
    for p in (ROOT / "radio").iterdir():
        if p.suffix not in {".py", ".cpp", ".js", ".html", ".css", ".json"}:
            continue
        if p.name == "scope.py":
            # Requests for an adult take priority regardless of language.
            lines = p.read_text().splitlines()
            handoff = [i for i, s in enumerate(lines) if RETIRED.search(s)]
            assert len(handoff) == 1 and lines[handoff[0] - 1].strip() == '"adult",'
        else:
            read(p)
        count += 1
    for name in GUIDES:
        read(ROOT / "docs" / name)
    for name in [
        "Play Classroom",
        "Play Tidewatch",
        "Adult Rehearsal",
        "Local Teacher",
    ]:
        read(ROOT / (name + ".command"))
    for name in [
        "tools/teacher_index.html",
        "tools/class_words.html",
        "tools/start.html",
        "output/teacher/Tidewatch-review.html",
    ]:
        assert '<html lang="en">' in read(ROOT / name)
    for name in [
        "tools/lesson_video.mjs",
        "tools/lesson_student.py",
        "tools/lesson_captions.py",
        "tools/preview_mac.sh",
        "tools/teacher_kit.py",
        "tools/class_words.json",
    ]:
        read(ROOT / name)
    studio = read(ROOT / "radio/studio.html")
    assert not re.search(r"<select[^>]*(?:lang|speech)", studio, re.I)
    assert 'lang="en"' in studio and "English" in studio
    server = read(ROOT / "radio/server.py")
    for path in ("asr", "check", "rehearse"):
        assert re.findall(r'"/api/' + path + r'/([^"]+)"', server) == ["en"]
    assets = json.loads(read(ROOT / "radio/assets.json"))
    assert {
        item["path"] for item in assets if item["path"].startswith("ggml-")
    } == EXPECTED_MODELS
    script = json.loads(read(ROOT / "game/content/radio.json"))
    assert all(s.strip() and re.search(r"[a-zA-Z]", s) for s in script.values())
    pages = subprocess.check_output(
        ["pdftotext", ROOT / "output/pdf/Tidewatch-classroom.pdf", "-"]
    ).decode()
    check("Teacher handouts", pages)
    assert pages.count("\f") == 10 and "Use English throughout." in pages.split("\f")[5]
    print(
        f"PASS: {count} game and speech files, {len(script)} English prompts, {len(GUIDES)} guides, 4 launchers, teacher pages and 10 handout pages."
    )


def movies():
    for extra, player, takes in [("", 25, 88), ("-preview", 11, 42)]:
        movie = ROOM / ("Tidewatch-lesson" + extra + ".mp4")
        streams = json.loads(
            subprocess.check_output(
                [
                    "ffprobe",
                    "-v",
                    "error",
                    "-of",
                    "json",
                    "-show_entries",
                    "stream=codec_name:stream_tags=language",
                    movie,
                ]
            )
        )["streams"]
        assert [s["codec_name"] for s in streams] == ["h264", "aac", "mov_text"]
        assert [s["tags"]["language"] for s in streams[1:]] == ["eng", "eng"]
        subtitles = subprocess.check_output(
            ["ffmpeg", "-v", "error", "-i", movie, "-map", "0:s:0", "-f", "webvtt", "-"]
        ).decode()
        check(movie.name, subtitles)
        assert subtitles.count(" --> ") == takes
        assert subtitles.count("[Player]") == player
        assert subtitles.count("[Pixel]") == takes - player
    print(
        "PASS: Both films contain only English audio and caption tracks, with both speakers labelled."
    )


def delivery():
    assert '<html lang="en">' in read(ROOT / "build/Play Tidewatch.html")
    kit = ROOM / "teacher-kit"
    assert (kit / "Start here.html").is_file()
    assert {f.name for f in kit.rglob("*.vtt")} == {"preview-en.vtt", "full-en.vtt"}
    for p in kit.rglob("*"):
        check("Teacher kit", p.name)
        if p.suffix in {".html", ".vtt", ".txt"}:
            read(p)
    packages = sorted(ROOM.glob("*/Tidewatch-Classroom-*.zip"))
    assert len(packages) == 4, [str(path.relative_to(ROOM)) for path in packages]
    for archive in packages:
        with ZipFile(archive) as z:
            models = {Path(p).name for p in z.namelist() if "/voice/ggml-" in p}
            assert models == EXPECTED_MODELS, (archive, models)
            for path in z.namelist():
                check(archive.name, path)
                if Path(path).name in GUIDES or path.endswith(
                    ("/studio.html", "/studio.js", "/logbook.js", "/mic_check.js")
                ):
                    check(path, z.read(path).decode())
    print(
        "PASS: English index and teacher kit, with one English model and one speech detector in every classroom archive."
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--release", action="store_true")
    options = parser.parse_args()
    source()
    if options.release:
        movies()
        delivery()
