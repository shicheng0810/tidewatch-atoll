"""An offline, one-click Apple Silicon companion, separate from the store builds.

No account, model downloads, dynamically generated speech, credentials or
developer tools required on the destination Mac. The tested static site must
already have been exported with tools/build.sh web. Build after the Mac game
for the matching icon. This is a local ad-hoc signature, never notarization.
"""

import argparse
import hashlib
import json
import platform
import plistlib
import re
import shutil
import subprocess
import sys
import sysconfig
import tempfile
from pathlib import Path

import prepare_radio as prep

ROOT = prep.ROOT
CACHE = prep.CACHE
GAME = ROOT / "game"
BUILD = ROOT / "build"
NAME = "Tidewatch Classroom"
APP = NAME + ".app"
ENTRY = ROOT / "radio/server.py"
ICON = BUILD / "mac/Tidewatch Atoll.app/Contents/Resources/icon.icns"
PACK = CACHE / "pack/bin/python"
ASR = ("ggml-base.en.bin", "ggml-silero-v6.2.0.bin")
STATIC = (
    "studio.js",
    "logbook.js",
    "mic_check.js",
    "studio.css",
    "studio.html",
    "ear.js",
)
GAME_FILES = (
    "index.html",
    "index.wasm",
    "index.js",
    "index.pck",
    "index.png",
    "index.audio.worklet.js",
    "index.audio.position.worklet.js",
    "index.icon.png",
    "index.apple-touch-icon.png",
)
VERSION = re.search(r'config/version="([^"]+)"', (GAME / "project.godot").read_text())[
    1
]
DESK = BUILD / "classroom"
EDITION = DESK / VERSION / "macOS-AppleSilicon"
ENV = prep.SAFE_ENV.copy()
ENV["PYINSTALLER_CONFIG_DIR"] = str(ROOT / ".cache/pyinstaller")


def run(*argv):
    subprocess.run(list(map(str, argv)), env=ENV, cwd=ROOT, check=True)


def notice(dest):
    dest.mkdir(parents=True, exist_ok=True)
    for item in (ROOT / "licenses").glob("*.txt"):
        shutil.copy(item, dest / item.name)
    extra = ROOT / "licenses/classroom"
    for item in extra.glob("*.txt"):
        shutil.copy(item, dest / item.name)
    shutil.copy(CACHE / prep.SOURCE / "LICENSE", dest / "whisper.cpp.txt")
    licenses = CACHE / "pack/lib/python3.12/site-packages"
    shutil.copy(
        next(licenses.glob("pyinstaller-*.dist-info/licenses/COPYING.txt")),
        dest / "PyInstaller.txt",
    )
    shutil.copy(Path(sysconfig.get_path("stdlib")) / "LICENSE.txt", dest / "Python.txt")
    for name, license_path in (
        ("OpenSSL", "openssl@3/LICENSE.txt"),
        ("mpdecimal", "mpdecimal/COPYRIGHT.txt"),
        ("liblzma", "xz/COPYING.0BSD"),
    ):
        shutil.copy(Path("/opt/homebrew/opt") / license_path, dest / (name + ".txt"))


def build_host(tmp):
    run(
        PACK,
        "-m",
        "PyInstaller",
        "--windowed",
        "--onedir",
        "--noconfirm",
        "--clean",
        "--target-arch",
        "arm64",
        "--log-level",
        "WARN",
        "--icon",
        ICON,
        "--name",
        NAME,
        "--osx-bundle-identifier",
        "local.tidewatch.classroom",
        "--distpath",
        tmp / "dist",
        "--specpath",
        tmp / "spec",
        "--workpath",
        tmp / "work",
        "--exclude-module",
        "websockets",
        "--exclude-module",
        "torch",
        "--exclude-module",
        "tkinter",
        "--exclude-module",
        "unittest",
        "--exclude-module",
        "pydoc",
        "--exclude-module",
        "numpy",
        "--exclude-module",
        "setuptools",
        ENTRY,
    )
    src = tmp / "dist" / APP
    shutil.move(src, tmp / APP)
    bundle = tmp / APP / "Contents"
    info = bundle / "Info.plist"
    meta = plistlib.loads(info.read_bytes())
    meta.update(
        CFBundleShortVersionString=VERSION,
        CFBundleVersion=VERSION,
        CFBundleDisplayName=NAME,
        LSUIElement=True,
        LSMinimumSystemVersion="13.0",
        NSHumanReadableCopyright="Tidewatch Atoll · Classroom edition",
    )
    info.write_bytes(plistlib.dumps(meta))
    dest = bundle / "Frameworks/Tools"
    dest.mkdir()
    for tool in ("pixel-listener", "whisper-cli"):
        shutil.copy(CACHE / "build/bin" / tool, dest / tool)
        run("codesign", "--force", "--sign", "-", "--timestamp=none", dest / tool)
    return bundle


def populate(bundle, trial):
    dest = bundle / "Resources"
    for leaf in ("voice", "radio", "build/web"):
        (dest / leaf).mkdir(parents=True, exist_ok=True)
    for filename in ASR:
        shutil.copy(CACHE / filename, dest / "voice" / filename)
    for filename in STATIC:
        shutil.copy(ROOT / "radio" / filename, dest / "radio" / filename)
    for filename in GAME_FILES:
        shutil.copy(BUILD / "web" / filename, dest / "build/web" / filename)
    notice(dest / "licenses")
    if not trial:
        for name in ("OFFLINE.txt", "TEACHER.md"):
            shutil.copy(ROOT / "docs" / name, dest / name)
    run("codesign", "--force", "--sign", "-", "--timestamp=none", bundle.parent)
    check(bundle.parent)


def check(app):
    run("codesign", "--verify", "--deep", "--strict", app)
    run("lipo", "-verify_arch", "arm64", app / "Contents/MacOS" / NAME)
    dest = app / "Contents/Resources"
    manifest = json.loads((ROOT / "radio/assets.json").read_text())
    for name in ASR:
        assert prep.matches(
            dest / "voice" / name, next(i for i in manifest if i["path"] == name)
        )
    for name in GAME_FILES:
        assert (dest / "build/web" / name).read_bytes() == (
            BUILD / "web" / name
        ).read_bytes()
    for name in STATIC:
        assert (dest / "radio" / name).read_bytes() == (
            ROOT / "radio" / name
        ).read_bytes()
    for path in app.rglob("*"):
        if path.is_symlink() and not (
            path.resolve().is_relative_to(app.resolve()) and path.exists()
        ):
            raise ValueError("External or broken bundle symlink")
    print(
        "Verified bundled game, English speech model, VAD, local app and signature.",
        flush=True,
    )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--trial",
        action="store_true",
        help="Stage a local app without creating an archive.",
    )
    args = parser.parse_args()
    if (
        platform.system() != "Darwin"
        or platform.machine() != "arm64"
        or sys.version_info[:2] != (3, 12)
    ):
        parser.error("Use Apple Silicon and Python 3.12")
    run(sys.executable, "-B", "tools/prepare_radio.py", "pack", "--check")
    EDITION.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="tidewatch-classroom-") as stage:
        tmp = Path(stage)
        bundle = build_host(tmp)
        populate(bundle, args.trial)
        result = tmp / "edition"
        result.mkdir()
        shutil.move(tmp / APP, result / APP)
        target = DESK / "trial" if args.trial else EDITION
        if not args.trial:
            book = ROOT / "output/pdf/Tidewatch-classroom.pdf"
            package = tmp / "delivery"
            package.mkdir()
            for file in (ROOT / "docs/OFFLINE.txt", ROOT / "docs/TEACHER.md", book):
                shutil.copy(file, result / file.name)
            archive = package / f"Tidewatch-Classroom-{VERSION}-macOS-AppleSilicon.zip"
            run("ditto", "-c", "-k", "--norsrc", "--noextattr", result, archive)
            run("ditto", "-x", "-k", archive, tmp / "verify")
            check(tmp / "verify" / APP)
            # Never put a loose signed app in a synced Documents folder.
            # A sync provider can attach Finder metadata to the bundle root.
            shutil.move(result / APP, tmp / "checked-app")
            shutil.move(archive, result / archive.name)
            with (result / archive.name).open("rb") as f:
                digest = hashlib.file_digest(f, "sha256").hexdigest()
            (result / "SHA256SUMS").write_text(f"{digest}  {archive.name}\n")
        if target.exists():
            expected = (
                {APP}
                if args.trial
                else {
                    archive.name,
                    "SHA256SUMS",
                    "Tidewatch-classroom.pdf",
                    "OFFLINE.txt",
                    "TEACHER.md",
                }
            )
            if (
                target.is_symlink()
                or not target.is_dir()
                or {p.name for p in target.iterdir() if p.name != ".DS_Store"}
                != expected
            ):
                raise ValueError("Unexpected build folder")
            target.rename(tmp / "previous")
        result.rename(target)
        print("PASS:", target)


if __name__ == "__main__":
    main()
