"""Package the offline desktop classroom for Windows and Linux.

Share the exported game and the approved CPU model manifest with the Mac app.
No browser profile, training audio, model service, telemetry or room URL ships.
"""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import tempfile
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile

from listener_cross import get, PY_ZIP, WORK, TARGETS, ZIG, SDK
import prepare_radio as prep
from portable import ASR, BUILD, CACHE, DESK, GAME_FILES, ROOT, STATIC, VERSION

MODULES = (
    "server.py",
    "islands.py",
    "card_words.py",
    "coach.py",
    "local.py",
    "glossary.py",
    "scope.py",
    "spoken.py",
    "voyage_words.py",
    "realtime.py",
    "reflection.py",
)
FOLDER = "Tidewatch Classroom"
WINDOWS = r"""@echo off
setlocal
pushd "%~dp0"
echo Tidewatch Classroom  /  Offline
echo Play in your browser. Keep this window open during class.
echo Press Ctrl+C to end the session.
"runtime\python.exe" -B -E -s -u -X utf8 "radio\server.py"
if errorlevel 1 pause
popd
"""
LINUX = """#!/bin/sh
set -eu
cd "$(dirname "$0")"
echo 'Tidewatch Classroom  /  Offline'
echo 'Play in your browser. Keep this window open during class.'
echo 'Press Ctrl+C to end the session.'
exec python3 -B -E -s -S -u -X utf8 radio/server.py
"""


def digest(path):
    with path.open("rb") as inp:
        return hashlib.file_digest(inp, "sha256").hexdigest()


def populate(platform, root, trial):
    windows = platform.startswith("Windows")
    listener = "pixel-listener" + (".exe" if windows else "")
    approved = {
        row["path"]: row for row in json.loads((ROOT / "radio/assets.json").read_text())
    }
    for label in ("Tools", "radio", "licenses", "build/web"):
        (root / label).mkdir(parents=True, exist_ok=True)
    if not trial:
        (root / "voice").mkdir()
        for filename in ASR:
            model = CACHE / filename
            if not prep.matches(model, approved[filename]):
                raise ValueError("Wrong model " + filename)
            shutil.copy(model, root / "voice" / filename)
        for guide in (
            ROOT / "docs/OFFLINE.txt",
            ROOT / "docs/TEACHER.md",
            ROOT / "output/pdf/Tidewatch-classroom.pdf",
        ):
            shutil.copy(guide, root / guide.name)
    for filename in STATIC + MODULES:
        shutil.copy(ROOT / "radio" / filename, root / "radio" / filename)
    (root / "radio/offline.flag").write_text(VERSION + "\n")
    for filename in GAME_FILES:
        shutil.copy(BUILD / "web" / filename, root / "build/web" / filename)
    dest = root / "licenses"
    for item in sorted((ROOT / "licenses").rglob("*.txt")):
        shutil.copy(item, dest / item.name)
    shutil.copy(SDK / "LICENSE", dest / "whisper.cpp.txt")
    shutil.copy(ZIG.parent / "LICENSE", dest / "Zig.txt")
    for runtime in ("libcxx", "libcxxabi", "libunwind"):
        shutil.copy(
            ZIG.parent / "lib" / runtime / "LICENSE.TXT", dest / (runtime + ".txt")
        )
    shutil.copy(WORK / platform / listener, root / "Tools" / listener)
    if platform.endswith("x64"):
        fast = listener.replace("pixel-listener", "pixel-listener-avx2")
        shutil.copy(WORK / platform / fast, root / "Tools" / fast)
    if windows:
        shutil.copy(ZIG.parent / "lib/libc/mingw/COPYING", dest / "mingw-w64.txt")
        runtime = root / "runtime"
        runtime.mkdir()
        with ZipFile(get(PY_ZIP, True)) as zf:
            for entry in zf.namelist():
                if entry != Path(entry).name:
                    raise ValueError("Unexpected runtime entry")
                if entry != "python.cat":
                    zf.extract(entry, runtime)
        # Embeddable Python resolves only these three application paths.
        (runtime / "python313._pth").write_bytes(b"python313.zip\r\n.\r\n..\\radio\r\n")
        (root / (FOLDER + ".cmd")).write_bytes(
            WINDOWS.replace("\n", "\r\n").encode("ascii")
        )
    else:
        shutil.copy(ZIG.parent / "lib/libc/musl/COPYRIGHT", dest / "musl.txt")
        script = root / (FOLDER + ".sh")
        script.write_text(LINUX)
        script.chmod(0o755)


def pack(platform, trial):
    DESK.mkdir(exist_ok=True, parents=True)
    if trial:
        # Only for the isolated test guest, which already holds the fixed models.
        with tempfile.TemporaryDirectory(dir=WORK) as directory:
            root = Path(directory)
            populate(platform, root, True)
            with ZipFile(WORK / (platform + "-qa.zip"), "w", ZIP_STORED) as zf:
                for item in sorted(root.rglob("*")):
                    if item.is_file():
                        zf.write(item, item.relative_to(root).as_posix())
        print("Test bundle (external models)", platform)
        return
    out = DESK / VERSION / platform
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=WORK) as directory:
        tmp = Path(directory)
        root = tmp / FOLDER
        populate(platform, root, False)
        path = tmp / f"Tidewatch-Classroom-{VERSION}-{platform}.zip"
        files = {}
        with ZipFile(path, "w", ZIP_DEFLATED, compresslevel=3) as zf:
            for item in sorted(root.rglob("*")):
                if not item.is_file():
                    continue
                relative = item.relative_to(tmp).as_posix()
                files[relative] = digest(item)
                zf.write(
                    item,
                    relative,
                    compress_type=ZIP_STORED if item.suffix == ".bin" else ZIP_DEFLATED,
                )
        with ZipFile(path) as zf:
            assert len(files) == len(zf.namelist()) and set(zf.namelist()) == set(files)
            for rel, expected in files.items():
                with zf.open(rel, "r") as inp:
                    assert hashlib.file_digest(inp, "sha256").hexdigest() == expected, (
                        rel
                    )
            if platform.startswith("Linux"):
                for rel in ("Tools/pixel-listener", FOLDER + ".sh"):
                    assert zf.getinfo(FOLDER + "/" + rel).external_attr >> 16 & 0o111
            assert zf.read(FOLDER + "/radio/offline.flag").strip().decode() == VERSION
            assert (
                zf.read(FOLDER + "/build/web/index.pck")
                == (BUILD / "web/index.pck").read_bytes()
            )
        checksum = digest(path)
        os.replace(path, out / path.name)
        (out / "SHA256SUMS").write_text(f"{checksum}  {path.name}\n")
        print("PASS:", platform, len(files), "files verified", checksum, flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--trial", action="store_true")
    parser.add_argument("platforms", nargs="+", choices=tuple(TARGETS))
    args = parser.parse_args()
    for platform in args.platforms:
        pack(platform, args.trial)
