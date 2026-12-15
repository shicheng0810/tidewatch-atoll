"""Prepare optional Apple Silicon voice runtimes. No setup at game startup."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
from urllib.parse import urlsplit
import venv

ROOT = Path(__file__).resolve().parents[1]
RADIO = ROOT / "radio"
CACHE = ROOT / ".cache/voice"
LOCK = RADIO / "requirements"
PROFILES = {
    "pack": ("listen",),
    "realtime": (),
    "light": ("listen",),
    "local": ("listen", "narrator", "tutor"),
}
SOURCE = "whisper.cpp-1.9.6"
SAFE_ENV = {
    k: os.environ[k]
    for k in ("PATH", "HOME", "TMPDIR", "LANG", "LC_CTYPE")
    if k in os.environ
}
SAFE_ENV.update(
    PYTHONNOUSERSITE="1",
    PIP_CONFIG_FILE=os.devnull,
    PIP_DISABLE_PIP_VERSION_CHECK="1",
    PIP_NO_INPUT="1",
)
SAFE_ENV["PATH"] = (
    str(CACHE / "tools/bin") + os.pathsep + SAFE_ENV.get("PATH", "/usr/bin:/bin")
)


def call(cmd, **kw):
    return subprocess.run(
        [str(x) for x in cmd], cwd=ROOT, env=SAFE_ENV, check=True, **kw
    )


def matches(path, item):
    if path.is_symlink() or not path.is_file() or path.stat().st_size != item["bytes"]:
        return False
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest() == item["sha256"]


def file_for(item):
    url = urlsplit(item["url"])
    path = CACHE / item["path"]
    if (
        not path.resolve().is_relative_to(CACHE.resolve())
        or url.scheme != "https"
        or url.netloc not in ("huggingface.co", "codeload.github.com")
        or url.username
        or not re.fullmatch(r"[a-f0-9]{64}", item["sha256"])
    ):
        raise ValueError("Invalid asset manifest")
    return path


def fetch(item, offline):
    path = file_for(item)
    if matches(path, item):
        return
    if offline:
        raise ValueError("Missing or invalid asset: " + path.name)
    path.parent.mkdir(parents=True, exist_ok=True)
    # A partial asset is never a valid model. Preserve an existing corrupt file
    # for inspection until a verified replacement is ready.
    with tempfile.TemporaryDirectory(dir=path.parent) as directory:
        temp = Path(directory) / "asset"
        print("Downloading", item["path"], flush=True)
        call(
            [
                "/usr/bin/curl",
                "-q",
                "-fsSL",
                "--proto",
                "=https",
                "--proto-redir",
                "=https",
                "--retry",
                "3",
                "--max-time",
                "2100",
                "--max-filesize",
                item["bytes"] + 1024 * 1024,
                "--output",
                temp,
                item["url"],
            ]
        )
        if not matches(temp, item):
            raise ValueError("SHA-256 mismatch: " + path.name)
        temp.replace(path)


def environment(name, offline, check):
    py = CACHE / name / "bin/python"
    if not py.is_file():
        if check:
            raise ValueError("Missing runtime " + name)
        venv.create(py.parents[1], with_pip=True, symlinks=True)
    if not check:
        cmd = [
            py,
            "-B",
            "-E",
            "-s",
            "-m",
            "pip",
            "install",
            "--only-binary=:all:",
            "--require-hashes",
            "--disable-pip-version-check",
            "--no-deps",
            "--quiet",
            "-r",
            LOCK / (name + ".txt"),
        ]
        if offline:
            cmd += ["--no-index", "--find-links", CACHE / "wheels"]
        call(cmd)
    # Verify installed versions too. Pip skips package downloads on an existing runtime.
    check_py = """from pathlib import Path
from importlib.metadata import version
import sys
if sys.version_info[:2]!=(3,12): raise SystemExit("Wrong Python version")
for line in Path(sys.argv[1]).read_text().splitlines():
    k,v=line.split()[0].split('==')
    if version(k)!=v: raise SystemExit("Check environment for "+k)
"""
    call([py, "-B", "-E", "-s", "-c", check_py, LOCK / (name + ".txt")])
    call([py, "-B", "-E", "-s", "-m", "pip", "check"])
    print("Verified", name, flush=True)


def compile_listener():
    source = CACHE / SOURCE
    build = CACHE / "build"
    if not source.exists():
        with tempfile.TemporaryDirectory(dir=CACHE) as folder:
            with tarfile.open(CACHE / "archive.tgz", "r:gz") as archive:
                archive.extractall(folder, filter="data")
            (Path(folder) / SOURCE).rename(source)
    if not (source / "CMakeLists.txt").is_file():
        raise ValueError("Invalid whisper.cpp source directory")
    cmake = CACHE / "tools/bin/cmake"
    call(
        [
            cmake,
            "-S",
            source,
            "-B",
            build,
            "-DCMAKE_BUILD_TYPE=Release",
            "-DCMAKE_OSX_ARCHITECTURES=arm64",
            "-DCMAKE_OSX_DEPLOYMENT_TARGET=13.0",
            "-DBUILD_SHARED_LIBS=OFF",
            "-DWHISPER_BUILD_TESTS=OFF",
            "-DWHISPER_BUILD_SERVER=OFF",
            "-DGGML_NATIVE=OFF",
            "-DGGML_METAL=ON",
            "-DGGML_METAL_EMBED_LIBRARY=ON",
            "-DGGML_OPENMP=OFF",
        ]
    )
    call([cmake, "--build", build, "-j4", "--target", "whisper-cli"])
    call(["/bin/bash", "tools/listener.sh"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("profile", choices=PROFILES)
    parser.add_argument(
        "--check", action="store_true", help="Check only. Never install or download."
    )
    parser.add_argument(
        "--offline",
        action="store_true",
        help="Use only this copy's local models and wheel cache.",
    )
    args = parser.parse_args()
    if (
        sys.version_info[:2] != (3, 12)
        or sys.platform != "darwin"
        or platform.machine() != "arm64"
    ):
        parser.error("Use native Python 3.12 on Apple Silicon.")
    groups = PROFILES[args.profile]
    assets = [
        a
        for a in json.loads((RADIO / "assets.json").read_text())
        if a["group"] in groups
    ]
    if not args.check:
        CACHE.mkdir(exist_ok=True, parents=True)
        need = sum(a["bytes"] for a in assets if not file_for(a).is_file())
        print(
            f"Model and source downloads, up to {need / 1e9:.2f} GB + Python packages.",
            flush=True,
        )
        if shutil.disk_usage(CACHE).free < need + (
            2_000_000_000 if groups else 100_000_000
        ):
            parser.error("Not enough free space for the selected runtime.")
    names = ["realtime"] if args.profile == "realtime" else ["tools"]
    if args.profile == "pack":
        names.append("pack")
    if args.profile == "local":
        names.extend(("narrator", "tutor"))
    for name in names:
        environment(name, args.offline, args.check)
    for item in assets:
        fetch(item, args.offline or args.check)
    if groups:
        if not args.check:
            compile_listener()
        for binary in ("pixel-listener", "whisper-cli"):
            path = CACHE / "build/bin" / binary
            if not path.is_file() or not os.access(path, os.X_OK):
                raise ValueError("Missing executable " + binary)
        call(
            [
                "/usr/bin/codesign",
                "--verify",
                "--strict",
                CACHE / "build/bin/pixel-listener",
            ]
        )
    print(
        f"PASS: {args.profile}, {len(assets)} assets, {sum(a['bytes'] for a in assets):,} bytes"
    )


if __name__ == "__main__":
    try:
        main()
    except (
        OSError,
        ValueError,
        subprocess.CalledProcessError,
        tarfile.TarError,
    ) as error:
        raise SystemExit(f"Setup stopped: {error}") from None
