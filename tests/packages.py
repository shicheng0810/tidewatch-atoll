"""Validate the exported archives, without launching any executable."""
import hashlib
import json
import plistlib
from pathlib import Path, PurePosixPath
import re
import struct
import zipfile

ROOT = Path(__file__).resolve().parents[1]
APP = "Tidewatch Atoll.app/Contents/"
MAC = APP + "Resources/"
VERSION = re.search(r'^config/version="([0-9.]+)"', (ROOT / "game/project.godot").read_text(), re.M)[1]
STEM = "Tidewatch-Atoll-" + VERSION + "-"
DIRECTORY = ROOT / "build/release" / VERSION
ENTRY = {
    "macOS": APP + "MacOS/Tidewatch Atoll",
    "Windows-x64": "TidewatchAtoll.exe",
    "Linux-x64": "TidewatchAtoll.x86_64",
    "Linux-ARM64": "TidewatchAtoll.arm64",
    "Web": "index.wasm",
}


def check(value, message):
    if not value:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def pck(data):
    """Godot 4.7 pack v4 file table, relative file offsets and engine checksums."""
    magic, fmt, major, minor, patch, flags, base, index = struct.unpack_from("<4s5IQQ", data)
    check((magic, fmt, major, minor, patch, flags) == (b"GDPC", 4, 4, 7, 2, 2), "unexpected pack")
    check(0 < base <= index < len(data), "offsets")
    count = struct.unpack_from("<I", data, index)[0]
    offset = index + 4
    entries = set()
    for _ in range(count):
        length = struct.unpack_from("<I", data, offset)[0]
        offset += 4
        name = data[offset:offset + length].rstrip(b"\0").decode("utf-8")
        offset += length
        start, size, expected, entry_flags = struct.unpack_from("<QQ16sI", data, offset)
        offset += 36
        check(name not in entries and is_relative(name), f"invalid path {name}")
        check(entry_flags == 0 and base + start + size <= index, f"invalid record {name}")
        block = data[base + start:base + start + size]
        # MD5 is part of this export format. SHA-256 identifies the whole PCK and ZIP.
        check(hashlib.md5(block).digest() == expected, f"resource checksum failed {name}")
        entries.add(name)
    check(offset == len(data), "unexpected pack tail")
    for required in ("project.binary", "scenes/main.tscn.remap", "app/main.gdc",
                     "core/voyage.gdc", "world/sea.gdc", "ui/hud.gdc", "audio/mixer.gdc",
                     "app/radio_watch.gdc", "app/mentor.gdc", "core/inquiry.gdc",
                     "world/skyrays.gdc", "core/island_lab.gdc", "content/radio.json", "content/voice_motion.json"):
        check(required in entries, f"missing {required}")
    cues = json.loads((ROOT / "game/content/radio.json").read_text())
    folders = ("audio/radio/", "audio/slow/")
    expected = {folder + k + ".ogg.import" for folder in folders for k in cues}
    check(expected == {n for n in entries if n.startswith(folders)}, "normal and slow voice cue coverage")
    check(sum(n.endswith(".oggvorbisstr") for n in entries) == len(expected) + 19, "audio import count")
    return count


def is_relative(path):
    p = PurePosixPath(path)
    return (bool(p.parts) and not p.is_absolute() and ".." not in p.parts and "\\" not in path
            and ":" not in path and not set(p.parts) & {"tests", ".git", ".cache", "voyages", ".DS_Store"})


def architecture(key, archive):
    exe = ENTRY[key]
    meta = archive.getinfo(exe)
    if key.startswith("Linux-") or key == "macOS":
        check((meta.external_attr >> 16) & 0o111 == 0o111, f"{exe} missing executable bit")
    with archive.open(exe) as stream:
        info = stream.read(4096)
    if key == "macOS":
        check(info[:8] == bytes.fromhex("cafebabe00000002"), "expected universal Mach-O")
        cpus = {struct.unpack_from(">I", info, pos)[0] for pos in (8, 28)}
        check(cpus == {0x01000007, 0x0100000C}, "x64 and arm64 required")
        plist = plistlib.loads(archive.read(APP + "Info.plist"))
        check(plist["CFBundleShortVersionString"] == plist["CFBundleVersion"] == VERSION, "Mac version")
        check(plist["CFBundleExecutable"] == "Tidewatch Atoll", "Mac executable")
        plistlib.loads(archive.read(MAC + "PrivacyInfo.xcprivacy"))
        check(archive.getinfo(APP + "_CodeSignature/CodeResources").file_size > 0, "Mac resources")
    elif key == "Windows-x64":
        pos = struct.unpack_from("<I", info, 60)[0]
        check(info[:2] == b"MZ" and info[pos:pos+6] == b"PE\0\0\x64\x86", "expected PE AMD64")
    elif key.startswith("Linux-"):
        machine = 62 if key == "Linux-x64" else 183
        check(info[:6] == b"\x7fELF\x02\x01" and struct.unpack_from("<H", info, 18)[0] == machine, "ELF")
    else:
        check(info[:8] == b"\x00asm\x01\x00\x00\x00", "WebAssembly")
        for entry in ("index.html", "index.js", "index.audio.worklet.js"):
            check(archive.getinfo(entry).file_size > 0, entry)


def verify():
    check(json.loads((ROOT / "package.json").read_text())["version"] == VERSION, "package.json")
    manifest = {}
    for row in (DIRECTORY / "SHA256SUMS").read_text().splitlines():
        code, name = row.split("  ", 1)
        check(name not in manifest, "duplicate archive in manifest")
        manifest[name] = code
    check(set(manifest) == {STEM + platform + ".zip" for platform in ENTRY}, "release set")
    hashes = set()
    report = {"version": VERSION, "products": {}}
    for key in ENTRY:
        name = STEM + key + ".zip"
        filename = DIRECTORY / name
        checksum = digest(filename.read_bytes())
        check(checksum == manifest[name], name)
        with zipfile.ZipFile(filename) as archive:
            names = archive.namelist()
            check(len(set(names)) == len(names) and all(is_relative(n) for n in names), "archive paths")
            check(archive.testzip() is None, "damaged archive")
            architecture(key, archive)
            destination = MAC if key == "macOS" else ""
            for guide in ("CLASSROOM.md", "QUICKSTART.txt"):
                original = (ROOT / "docs" / guide).read_bytes()
                check(archive.read(guide) == original == archive.read(destination + guide), guide)
            for license_file in (ROOT / "licenses").glob("*.txt"):
                check(archive.read(destination + "licenses/" + license_file.name) == license_file.read_bytes(),
                      license_file.name)
            packs = [n for n in names if n.endswith(".pck")]
            check(len(packs) == 1, "one pack per build")
            data = archive.read(packs[0])
            count = pck(data)
            hashes.add(digest(data))
            if key == "Web":
                for n in names:
                    if not n.endswith("/"):
                        check(archive.read(n) == (ROOT / "build/web" / n).read_bytes(), f"Web mismatch {n}")
            print(f"{key:<13} {count:3d} resources  {digest(data)[:12]}  {name}")
            report["products"][key] = {"zip": name, "sha256": checksum, "size": filename.stat().st_size,
                                       "resources": count, "program_sha256": digest(archive.read(ENTRY[key]))}
    check(len(hashes) == 1, "simulation and resources differ across platforms")
    report["pck_sha256"] = hashes.pop()
    path = ROOT / "build/qa"
    path.mkdir(exist_ok=True, parents=True)
    (path / "packages.json").write_text(json.dumps(report, indent=2) + "\n")
    print("PASS: 5 verified archives, all contain the same pack")


if __name__ == "__main__":
    verify()
