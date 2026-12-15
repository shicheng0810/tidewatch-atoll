"""Build a CPU-only local speech worker from the same pinned whisper.cpp tree.

Cross-compile for the offline classroom with the stock macOS ARM build of Zig.
No compilers are shipped to learners. Run prepare_radio.py light once first.
"""

from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import argparse
import hashlib
import subprocess
import tarfile
import tempfile
import urllib.request

import prepare_radio as prep
from recognizer import single_turn_decoder

ROOT = prep.ROOT
WORK = ROOT / ".cache/cross"
SDK = prep.CACHE / prep.SOURCE
ZIG_PATH = "zig-aarch64-macos-0.14.1"
ZIG = WORK / ZIG_PATH / "zig"
PY_ZIP = "python-3.13.14-embed-amd64.zip"
FILES = {
    ZIG_PATH + ".tar.xz": (
        "https://ziglang.org/download/0.14.1/",
        "39f3dc5e79c22088ce878edc821dedb4ca5a1cd9f5ef915e9b3cc3053e8faefa",
    ),
    PY_ZIP: (
        "https://www.python.org/ftp/python/3.13.14/",
        "90b4e5b9898b72d744650524bff92377c367f44bd5fbd09e3148656c080ad907",
    ),
}
TARGETS = {
    "Windows-x64": "x86_64-windows-gnu",
    "Linux-x64": "x86_64-linux-musl",
    "Linux-ARM64": "aarch64-linux-musl",
}
# Mirror the static CPU target. Do not include HTTP, acceleration plugins, the
# file-writing CLI, example programs or microphones.
CORE = """ggml.c ggml.cpp ggml-alloc.c ggml-backend.cpp ggml-backend-meta.cpp
ggml-opt.cpp ggml-threading.cpp ggml-quants.c gguf.cpp ggml-backend-dl.cpp
ggml-backend-reg.cpp""".split()
CPU = """ggml-cpu.c ggml-cpu.cpp repack.cpp hbm.cpp quants.c traits.cpp
amx/amx.cpp amx/mmq.cpp tiled/tiled.cpp tiled/tiled-kernel.cpp binary-ops.cpp
unary-ops.cpp vec.cpp ops.cpp""".split()


def get(name, offline):
    folder, digest = FILES[name]
    dest = WORK / name
    if not dest.exists() and not offline:
        with urllib.request.urlopen(folder + name, timeout=120) as response:
            data = response.read(70000000)
            if hashlib.sha256(data).hexdigest() != digest:
                raise ValueError("Digest mismatch " + name)
            dest.write_bytes(data)
    if hashlib.sha256(dest.read_bytes()).hexdigest() != digest:
        raise ValueError("Unexpected tool " + name)
    return dest


def setup(offline):
    WORK.mkdir(exist_ok=True, parents=True)
    path = get(ZIG_PATH + ".tar.xz", offline)
    if not ZIG.is_file():
        with tempfile.TemporaryDirectory(dir=WORK) as stage:
            with tarfile.open(path, "r:xz") as tar:
                tar.extractall(stage, filter="data")
            (Path(stage) / ZIG_PATH).rename(ZIG.parent)
    if (
        subprocess.check_output([ZIG, "version"], env=prep.SAFE_ENV).strip()
        != b"0.14.1"
    ):
        raise ValueError("Compiler version")


def compile_listener(platform, jobs, fast=False):
    target = TARGETS[platform]
    build = WORK / platform
    build.mkdir(exist_ok=True)
    windows = platform.startswith("Windows")
    exe = build / (
        "pixel-listener" + ("-avx2" if fast else "") + (".exe" if windows else "")
    )
    base = SDK / "ggml/src"
    cpu = base / "ggml-cpu"
    arch = cpu / ("arch/x86" if platform.endswith("x64") else "arch/arm")
    sources = [base / item for item in CORE] + [cpu / item for item in CPU]
    sources.extend(
        [
            arch / "quants.c",
            arch / "repack.cpp",
            single_turn_decoder(SDK, build),
            SDK / "src/aneforge/whisper-aneforge.cpp",
            ROOT / "radio/listener.cpp",
        ]
    )
    env = {
        **prep.SAFE_ENV,
        "ZIG_GLOBAL_CACHE_DIR": str(WORK / "cache"),
        "ZIG_LOCAL_CACHE_DIR": str(build / "cache"),
    }
    common = [
        "-target",
        target,
        "-O3",
        "-DNDEBUG",
        "-DGGML_SCHED_MAX_COPIES=4",
        "-DGGML_USE_CPU",
        "-DGGML_USE_CPU_REPACK",
        "-DTW_PAIRED",
        '-DWHISPER_VERSION="1.9.6"',
    ]
    if platform.endswith("x64"):
        common.extend(["-mavx2", "-mf16c", "-mfma"] if fast else ["-msse3"])
    if windows:
        common.append("-DNOMINMAX")
    else:
        common.extend(["-D_GNU_SOURCE", "-pthread", "-static"])
    for path in (
        SDK / "include",
        SDK / "src",
        SDK / "ggml/include",
        base,
        cpu,
        prep.CACHE / "build/ggml/src",
    ):
        common += ["-I", str(path)]

    def one(source):
        cname = "cc" if source.suffix == ".c" else "c++"
        flags = ["-std=gnu11"] if cname == "cc" else ["-std=c++17"]
        if windows and source.name == "whisper.cpp":
            flags.append("-D_USE_MATH_DEFINES=")
        obj = build / ("_".join(source.relative_to(ROOT).parts[-3:]) + ".o")
        args = [ZIG, cname, *common, *flags, "-c", source, "-o", obj]
        subprocess.run(args, env=env, check=True)
        return obj

    with ThreadPoolExecutor(max_workers=jobs) as pool:
        objects = list(pool.map(one, sources))
    args = [ZIG, "c++", "-target", target, "-O3", "-s", *objects, "-o", exe]
    if not windows:
        args.extend(["-pthread", "-static"])
    subprocess.run(args, env=env, check=True)
    print(
        "PASS:",
        platform,
        exe.stat().st_size,
        hashlib.sha256(exe.read_bytes()).hexdigest(),
        flush=True,
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("targets", choices=tuple(TARGETS), nargs="+")
    parser.add_argument("--jobs", type=int, default=3, choices=range(1, 9))
    parser.add_argument("--offline", action="store_true")
    args = parser.parse_args()
    setup(args.offline)
    for name in args.targets:
        if name.startswith("Windows"):
            get(PY_ZIP, args.offline)
        compile_listener(name, args.jobs)
        if name.endswith("x64"):
            compile_listener(name, args.jobs, True)
