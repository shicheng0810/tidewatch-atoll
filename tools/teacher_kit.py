"""Build a copyable, local teacher's desk. No server, web fonts or telemetry."""

from hashlib import file_digest
from html import escape
import json
from pathlib import Path
import re
import shutil
import subprocess as sp
import tempfile
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile

ROOT = Path(__file__).resolve().parents[1]
VERSION = json.loads((ROOT / "package.json").read_text())["version"]
OUT = ROOT / "build/classroom" / VERSION
BASE = ROOT / "build/lesson-camera/subtitles"
INDEX = "Start here.html"
PACKAGE = f"Tidewatch-Teacher-{VERSION}.zip"


def inline(source):
    content = escape(source)
    content = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", content)
    content = re.sub(r"`([^`]+)`", r"<code>\1</code>", content)
    return (
        content.replace("OFFLINE.txt", '<a href="OFFLINE.txt">OFFLINE.txt</a>')
        .replace(
            "Tidewatch-review.html",
            '<a href="Tidewatch-review.html">Tidewatch-review.html</a>',
        )
        .replace(
            "handout pages 6–10",
            '<a href="Tidewatch-classroom.pdf#page=6">handout pages 6–10</a>',
        )
    )


def manual(plan=False):
    page = "COURSE.md" if plan else "TEACHER.md"
    text = (ROOT / "docs" / page).read_text()
    heading = "Lesson plans" if plan else "Teacher guide"
    related = (
        '<a href="manual.html">Teacher guide</a>'
        if plan
        else '<a href="plan.html">Lesson plans</a>'
    )

    group = ""
    sections = {
        "How a lesson works": "play",
        "Room setup": "start",
        "Live experiments": "lab",
        "What to say": "speech",
        "Reading reports": "evidence",
        "Mic, privacy and help": "privacy",
    }
    if plan:
        sections = {
            "Four island lessons": "islands",
            "Planning the first meeting": "time",
            "Deciding what comes next": "next",
            "Where this fits in the season": "season",
        }
    nav = "".join(
        f'<a href="#{target}">{title}</a>' for title, target in sections.items()
    )
    result = [
        f"""<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'">
<title>Tidewatch · {heading}</title>
<style>
*{{box-sizing:border-box}}
body{{margin:auto;padding:0 clamp(16px,4vw,40px) 60px;max-width:1090px;font:17px/1.8 -apple-system,BlinkMacSystemFont,system-ui,sans-serif;background:#f8fbf7;color:#0c3048;overflow-wrap:anywhere}}
header{{padding:26px 0;border-bottom:1px solid #a3c6bf;display:flex;flex-wrap:wrap;gap:20px;align-items:center}}
a{{color:#006458;text-underline-offset:.24em}}header a{{font-weight:700}}header a:first-child{{margin-right:auto}}
nav{{display:flex;gap:9px;flex-wrap:wrap;margin-bottom:30px}}
nav a{{border:1px solid #aad6c9;padding:7px 15px;text-decoration:none;border-radius:12px}}
nav a:hover{{background:#ddf8ed}}h1{{letter-spacing:.04em;font-size:clamp(1.65rem,5vw,2.38rem)}}
h2{{padding-top:25px;border-top:1px solid #a3c6bf;margin:38px 0 14px}}h3{{color:#066859}}
ul,ol{{padding-inline-start:1.5em}}li{{margin-bottom:12px}}
.table{{overflow:auto}}table{{font-size:1rem;min-width:650px;width:100%;border-collapse:collapse}}
th,td{{padding:12px;vertical-align:top;text-align:left;border-bottom:1px solid #bbd8d0}}
th{{color:white;background:#144963}}td:first-child{{font-weight:650;width:18%}}
tr:nth-child(even){{background:#e9f6ef}}strong{{color:#005b52}}
@media print{{nav,header,footer{{display:none}}body{{font-size:10.5pt;padding:0;background:white}}table{{min-width:0;font-size:10pt}}h1,h2,h3{{break-after:avoid}}li,tr{{break-inside:avoid}}th{{color:#103848}}.table{{overflow:visible}}}}
</style>
<header id="top"><a href="{INDEX}">← Teacher kit</a>{related}<a href="words.html">Classroom words</a><a href="Tidewatch-classroom.pdf">Print handouts ↗</a><a href="Tidewatch-review.html">Review ↗</a></header>
<main>"""
    ]
    for line in text.splitlines() + [""]:
        kind = (
            "table"
            if line.startswith("|")
            else "ul"
            if line.startswith("- ")
            else "ol"
            if re.match(r"\d+\. ", line)
            else ""
        )
        first = group != kind
        if first:
            if group:
                result.append(
                    "</tbody></table></div>" if group == "table" else f"</{group}>"
                )
            group = kind
            if group:
                result.append(
                    '<div class="table" tabindex="0"><table>'
                    if group == "table"
                    else f"<{group}>"
                )
        if not line.strip():
            continue
        if kind == "table":
            if line.startswith("|---"):
                continue
            tag = "th" if first else "td"
            cells = "".join(
                f"<{tag}>{inline(c.strip())}</{tag}>"
                for c in line.strip("|").split("|")
            )
            result.append(
                (
                    f"<thead><tr>{cells}</tr></thead><tbody>"
                    if first
                    else f"<tr>{cells}</tr>"
                )
            )
        elif kind:
            result.append("<li>" + inline(line.split(" ", 1)[1]) + "</li>")
        elif line.startswith("#"):
            level, title = line.split(" ", 1)
            anchor = f' id="{sections[title]}"' if len(level) == 2 else ""
            result.append(f"<h{len(level)}{anchor}>{inline(title)}</h{len(level)}>")
            if len(level) == 1:
                result.append(f'<nav aria-label="Guide sections">{nav}</nav>')
        else:
            result.append(f"<p>{inline(line)}</p>")
    result.append('</main><footer><a href="#top">Back to top ↑</a></footer></html>')
    return "\n".join(result)


def ffmpeg(*args):
    sp.run(["ffmpeg", "-v", "error", "-nostdin", *args], check=True)


def populate(where):
    media = where / "media"
    media.mkdir(parents=True)
    timeline = json.loads((BASE.parent / "chapters.json").read_text())
    data = dict(
        version=VERSION,
        islands=[],
        movies={},
        captions={},
        chapters={k: v["chapters"] for k, v in timeline.items()},
    )
    radio = json.loads((ROOT / "game/content/radio.json").read_text())
    for src in [
        "output/teacher/Tidewatch-review.html",
        "output/pdf/Tidewatch-classroom.pdf",
        "docs/OFFLINE.txt",
        "licenses/Synthetic-voice.txt",
    ]:
        shutil.copyfile(ROOT / src, where / Path(src).name)
    (where / "manual.html").write_text(manual(), encoding="utf-8")
    (where / "plan.html").write_text(manual(plan=True), encoding="utf-8")
    write_page(where / "words.html", "class_words.html", word_cards(radio, media))
    for i, key in enumerate(("wind", "twins", "thin", "ice")):
        words = []
        for j, number in enumerate(("one", "two")):
            line = f"island_{key}_{number}"
            page = f"{key}-{j}"
            words.append(radio[line])
            source = ROOT / f"build/islands-text-en/03-lab-{i}-{j}.png"
            shutil.copyfile(source, media / f"{page}.png")
            assert digest(source) == digest(media / f"{page}.png")
            lesson_audio(line, media / f"{page}.m4a")
        data["islands"].append(dict(key=key, words=words))
    for tag, extra in [("full", ""), ("preview", "-preview")]:
        movie = OUT / f"Tidewatch-lesson{extra}.mp4"
        shutil.copyfile(movie, media / movie.name)
        data["movies"][tag] = "media/" + movie.name
        data["captions"][tag] = json.loads((BASE / f"{tag}.json").read_text())
        path = BASE / f"{tag}-en.vtt"
        shutil.copyfile(path, media / path.name)
        assert len(data["captions"][tag]) == path.read_text().count(" --> ")
    ffmpeg(
        "-i",
        ROOT / "build/showcase/art/library-hero.png",
        "-vf",
        "scale=1920:-2",
        "-frames:v",
        "1",
        "-q:v",
        "2",
        media / "sea.jpg",
    )
    ffmpeg(
        "-ss",
        str(data["chapters"]["full"][3][0] - 3),
        "-i",
        OUT / "Tidewatch-lesson.mp4",
        "-vf",
        "scale=1366:-2",
        "-frames:v",
        "1",
        "-q:v",
        "2",
        media / "poster.jpg",
    )
    write_page(where / INDEX, "teacher_index.html", data)


def lesson_audio(cue, output, *, folder="radio"):
    ffmpeg(
        "-i",
        ROOT / f"game/audio/{folder}/{cue}.ogg",
        "-map_metadata",
        "-1",
        "-c:a",
        "aac",
        "-b:a",
        "96k",
        "-movflags",
        "+faststart",
        output,
    )


def word_cards(radio, media):
    chapters = json.loads((ROOT / "tools/class_words.json").read_text())
    pages = []
    used = set()
    for group, terms in chapters:
        words = []
        for stem, label, question in terms:
            meaning, example = "word_" + stem, "example_" + stem
            words.append(
                dict(
                    id=stem,
                    label=label,
                    question=question,
                    definition=radio[meaning],
                    example=radio[example],
                )
            )
            for cue in (meaning, example):
                assert cue not in used and re.fullmatch(r"[a-z_]+", cue)
                used.add(cue)
                lesson_audio(cue, media / (cue + ".m4a"))
                lesson_audio(cue, media / ("slow_" + cue + ".m4a"), folder="slow")
        pages.append(dict(name=group, words=words))
    assert used == {key for key in radio if key.startswith(("word_", "example_"))}
    return pages


def write_page(target, name, data):
    template = (ROOT / "tools" / name).read_text()
    payload = json.dumps(data, ensure_ascii=False, separators=(",", ":")).replace(
        "<", "\\u003c"
    )
    template, n = re.subn(
        r'\{\s*"placeholder"\s*:\s*true\s*\}', lambda _: payload, template
    )
    assert n == 1
    target.write_text(template, encoding="utf-8")


def digest(path):
    with path.open("rb") as f:
        return file_digest(f, "sha256").hexdigest()


def main():
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        stage = Path(tmp) / "teacher-kit"
        populate(stage)
        files = {
            f.relative_to(stage).as_posix(): digest(f)
            for f in sorted(stage.rglob("*"))
            if f.is_file()
        }
        package = Path(tmp) / PACKAGE
        with ZipFile(package, "w") as z:
            for name in files:
                method = (
                    ZIP_DEFLATED
                    if Path(name).suffix in {".html", ".txt", ".vtt"}
                    else ZIP_STORED
                )
                z.write(stage / name, "Tidewatch Teacher/" + name, compress_type=method)
        with ZipFile(package) as z:
            assert len(z.namelist()) == len(files)
            for name, h in files.items():
                with z.open("Tidewatch Teacher/" + name) as f:
                    assert file_digest(f, "sha256").hexdigest() == h
        old = OUT / "teacher-kit"
        if old.exists():
            prior = {
                f.relative_to(old).as_posix()
                for f in old.rglob("*")
                if f.is_file() and f.name != ".DS_Store"
            }
            if old.is_symlink() or prior - set(files):
                raise ValueError("Please preserve any extra files before rebuilding.")
            old.rename(Path(tmp) / "old")
        h = digest(package)
        stage.rename(old)
        package.replace(OUT / PACKAGE)
        (OUT / (PACKAGE + ".sha256")).write_text(f"{h}  {PACKAGE}\n")
        print(f"PASS: {len(files)} checked files, {h}  {PACKAGE}")


if __name__ == "__main__":
    main()
