"""Publish a local, offline release index only after matching the real archives.

Run tests/packages.py after exporting. This tool binds that result to the game,
classroom, teacher, and media files the teacher will actually copy. It never
opens a microphone, starts a model, or sends data outside the machine.
"""

import argparse
from functools import lru_cache
from hashlib import file_digest
from html import escape
import json
import os
from pathlib import Path, PurePosixPath
import tempfile
from zipfile import ZipFile

from classroom_ports import FOLDER, MODULES
from portable import APP, ASR, BUILD, GAME_FILES, ROOT, STATIC, VERSION

REL = BUILD / "release" / VERSION
EDITION = BUILD / "classroom" / VERSION
SHOW = BUILD / "showcase"
KIT = EDITION / "teacher-kit"
INDEX = BUILD / "Play Tidewatch.html"
PREVIOUS_SHORTCUT = BUILD / "开始试玩.html"
MANIFEST = BUILD / f"Tidewatch-{VERSION}-SHA256SUMS.txt"
PLATFORMS = {
    "macOS-AppleSilicon": "macOS",
    "Windows-x64": "Windows-x64",
    "Linux-x64": "Linux-x64",
    "Linux-ARM64": "Linux-ARM64",
}
GUIDES = [
    ROOT / "docs/OFFLINE.txt",
    ROOT / "docs/TEACHER.md",
    ROOT / "output/pdf/Tidewatch-classroom.pdf",
]


def require(condition, label):
    if not condition:
        raise ValueError(str(label))


def stream_sha(stream):
    return file_digest(stream, "sha256").hexdigest()


@lru_cache(maxsize=None)
def sha(path):
    with path.open("rb") as f:
        return stream_sha(f)


def verify_member(archive, name, source):
    wanted = sha(source) if isinstance(source, Path) else source
    with archive.open(name) as f:
        require(stream_sha(f) == wanted, f"{archive.filename} / {name}")


def members(archive):
    names = archive.namelist()
    require(len(names) == len(set(names)), f"duplicate in {archive.filename}")
    for name in names:
        parts = PurePosixPath(name)
        require(
            not parts.is_absolute()
            and ".." not in parts.parts
            and "\\" not in name
            and ":" not in name
            and not name.endswith((".log", ".env", ".DS_Store")),
            name,
        )
    return {name for name in names if not name.endswith("/")}


def checksums(path):
    result = {}
    for line in path.read_text().splitlines():
        hexdigest, rel = line.split("  ", 1)
        item = path.parent / rel
        require(item.is_file() and not item.is_symlink(), item)
        require(item.resolve().is_relative_to(path.parent.resolve()), rel)
        require(rel not in result and sha(item) == hexdigest, item)
        result[rel] = hexdigest
    return result


def check_copies(items):
    """Report numbered copies left by file sync, without touching either file."""
    copies = []
    for item in items:
        prefix = item.stem + " "
        for other in item.parent.glob(prefix + "[0-9]*" + item.suffix):
            if other.stem.removeprefix(prefix).isdecimal():
                copies.append(str(other))
    require(not copies, f"Extra release copies need review: {sorted(copies)}")


def check_standard():
    verified = json.loads((BUILD / "qa/packages.json").read_text())
    require(verified["version"] == VERSION, "game version")
    require(verified["pck_sha256"] == sha(BUILD / "web/index.pck"), "exported PCK")
    products = verified["products"]
    require(set(products) == {*PLATFORMS.values(), "Web"}, "game platforms")
    written = checksums(REL / "SHA256SUMS")
    require(set(written) == {i["zip"] for i in products.values()}, "release list")
    game = {}
    counts = set()
    for platform, result in products.items():
        name = f"Tidewatch-Atoll-{VERSION}-{platform}.zip"
        path = REL / name
        require(result["zip"] == name, name)
        require(result["size"] == path.stat().st_size, name)
        require(result["sha256"] == written[name], name)
        counts.add(result["resources"])
        game[platform] = path
    require(len(counts) == 1 and min(counts) > 0, "resource counts")
    print("Matched all five game archives and the shared game data.", flush=True)
    return game


def check_classroom(platform):
    location = EDITION / platform
    name = f"Tidewatch-Classroom-{VERSION}-{platform}.zip"
    archive = location / name
    require(list(checksums(location / "SHA256SUMS")) == [name], name)
    mac = platform == "macOS-AppleSilicon"
    folder = "" if mac else FOLDER + "/"
    base = APP + "/Contents/Resources/" if mac else folder
    assets = {
        row["path"]: row for row in json.loads((ROOT / "radio/assets.json").read_text())
    }
    with ZipFile(archive) as z:
        files = members(z)
        for item in GUIDES:
            verify_member(z, folder + item.name, item)
            if mac:
                require(sha(location / item.name) == sha(item), item.name)
                if item.suffix != ".pdf":
                    verify_member(z, base + item.name, item)
        for item in GAME_FILES:
            verify_member(z, base + "build/web/" + item, BUILD / "web" / item)
        for item in STATIC + (() if mac else MODULES):
            verify_member(z, base + "radio/" + item, ROOT / "radio" / item)
        if not mac:
            require(
                z.read(base + "radio/offline.flag").decode().strip() == VERSION, name
            )
        voice = base + "voice/"
        require(
            {key for key in files if key.startswith(voice)} == {voice + i for i in ASR},
            name,
        )
        for item in ASR:
            require(z.getinfo(voice + item).file_size == assets[item]["bytes"], item)
            verify_member(z, voice + item, assets[item]["sha256"])
        for item in (ROOT / "licenses").rglob("*.txt"):
            verify_member(z, base + "licenses/" + item.name, item)
    print(
        f"Matched {platform} game, teaching material, local models and notices.",
        flush=True,
    )
    return archive


def check_teacher():
    name = f"Tidewatch-Teacher-{VERSION}.zip"
    archive = EDITION / name
    require(list(checksums(EDITION / (name + ".sha256"))) == [name], name)
    with ZipFile(archive) as z:
        files = {
            "Tidewatch Teacher/" + path.relative_to(KIT).as_posix(): path
            for path in KIT.rglob("*")
            if path.is_file() and path.name != ".DS_Store"
        }
        require(set(files) == members(z), "teacher files")
        for member, source in files.items():
            verify_member(z, member, source)
    for original in [
        GUIDES[0],
        GUIDES[-1],
        ROOT / "output/teacher/Tidewatch-review.html",
        ROOT / "licenses/Synthetic-voice.txt",
    ]:
        require(sha(KIT / original.name) == sha(original), original)
    for film in ["Tidewatch-lesson.mp4", "Tidewatch-lesson-preview.mp4"]:
        require(sha(KIT / "media" / film) == sha(EDITION / film), film)
    print(
        f"Matched {len(files)} teacher materials, including the two classroom recordings.",
        flush=True,
    )
    return archive


def check_showcase():
    archive = SHOW / f"Tidewatch-Atoll-{VERSION}-press-kit.zip"
    assets = checksums(SHOW / "SHA256SUMS")
    require(len(assets) == 19, "showcase image and recording count")
    assets["SHA256SUMS"] = sha(SHOW / "SHA256SUMS")
    with ZipFile(archive) as z:
        require(set(assets) == members(z), "press kit contents")
        for member, wanted in assets.items():
            verify_member(z, member, wanted)
    print("Matched 8 artworks, 9 screenshots and the two trailer sizes.", flush=True)
    return archive


def info(path):
    return {
        "href": path.relative_to(BUILD).as_posix(),
        "size": f"{path.stat().st_size / 2**20:.1f} MiB",
        "sha": sha(path),
    }


def install_file(path, content, check):
    if path.is_file() and not path.is_symlink() and path.read_text() == content:
        return
    require(not check, f"Out of date: {path.name}")
    require(not path.is_symlink(), path)
    with tempfile.NamedTemporaryFile(
        "w", encoding="utf-8", dir=BUILD, delete=False
    ) as tmp:
        tmp.write(content)
    os.chmod(tmp.name, 0o644)
    os.replace(tmp.name, path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check",
        action="store_true",
        help="Compare the current index without writing.",
    )
    args = parser.parse_args()
    require(
        json.loads((ROOT / "package.json").read_text())["version"] == VERSION, VERSION
    )
    games = check_standard()
    classrooms = {platform: check_classroom(platform) for platform in PLATFORMS}
    teacher, press = check_teacher(), check_showcase()
    items = [
        *classrooms.values(),
        *games.values(),
        teacher,
        press,
        EDITION / "Tidewatch-lesson-preview.mp4",
        EDITION / "Tidewatch-lesson.mp4",
        SHOW / "Tidewatch-Atoll.mp4",
        SHOW / "Tidewatch-preview.mp4",
        KIT / "Tidewatch-classroom.pdf",
        KIT / "Tidewatch-review.html",
        KIT / "Start here.html",
    ]
    mac = EDITION / "macOS-AppleSilicon"
    check_copies(
        [
            *items,
            *(mac / source.name for source in GUIDES),
            *(EDITION / platform / "SHA256SUMS" for platform in PLATFORMS),
            REL / "SHA256SUMS",
            KIT,
            INDEX,
            PREVIOUS_SHORTCUT,
            MANIFEST,
        ]
    )
    lines = "".join(
        f"{sha(path)}  {path.relative_to(BUILD).as_posix()}\n" for path in sorted(items)
    )
    data = {
        "editions": {
            platform: [info(classrooms[platform]), info(games[desktop])]
            for platform, desktop in PLATFORMS.items()
        },
        "extras": {
            "materials": info(teacher),
            "web": info(games["Web"]),
            "press": info(press),
        },
    }
    embedded = json.dumps(data, indent=2, ensure_ascii=False).replace("<", r"\u003c")
    template = (ROOT / "tools/start.html").read_text()
    marker = "$RELEASE_FILES"
    require(template.count(marker) == 1, marker)
    page = (
        template.replace(marker, embedded.replace("\n", "\n      "))
        .replace("$VERSION", escape(VERSION))
        .replace("$SUMS", escape(MANIFEST.name))
    )
    install_file(MANIFEST, lines, args.check)
    install_file(INDEX, page, args.check)
    install_file(PREVIOUS_SHORTCUT, page, args.check)
    print(
        f"PASS: {VERSION}, {len(items)} cross-checked files, {INDEX.name} and {MANIFEST.name}."
    )


if __name__ == "__main__":
    main()
