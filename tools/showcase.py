"""Package only the verified, public-facing assets. Never contacts a store."""
import hashlib
import json
from pathlib import Path
import struct
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]
VERSION = json.loads((ROOT / "package.json").read_text())["version"]
STAGE = ROOT / "build/showcase"
ART = {
    "header": (920, 430),
    "main": (1232, 706),
    "small": (462, 174),
    "vertical": (748, 896),
    "library-capsule": (600, 900),
    "library-header": (920, 430),
    "library-hero": (3840, 1240),
    "library-logo": (1280, 660),
}
SHOTS = ["pilot", "chart", "crew", "logbook", "ice-wind", "gloss", "test", "boat", "front"]


def check(ok, name):
    if not ok:
        raise ValueError(name)


def sha(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()


def png(name, size):
    path = STAGE / (name + ".png")
    with path.open("rb") as f:
        header = f.read(26)
    check(header[:8] == bytes.fromhex("89504e470d0a1a0a"), name)
    check(struct.unpack(">II", header[16:24]) == size, name)
    if name.endswith("-logo"):
        check(header[25] == 6, "expected RGBA logo")
        alpha = subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(path), "-vf",
                                        "alphaextract", "-f", "rawvideo", "-pix_fmt", "gray", "-"])
        check(alpha.count(0) > 100000 and alpha.count(255) > 100000, "bad alpha")
    return path


def movie(name, size, frames, rate):
    path = STAGE / (name + ".mp4")
    info = json.loads(subprocess.check_output([
        "ffprobe", "-v", "error", "-show_streams", "-print_format", "json", str(path)]))
    video, audio = info["streams"]
    check((video["width"], video["height"]) == size, "resolution")
    check(video["codec_name"] == "h264" and video["pix_fmt"] == "yuv420p", "format")
    check(int(video["nb_frames"]) == frames and video["r_frame_rate"] == f"{rate}/1", "frames")
    check(audio["codec_name"] == "aac" and audio["channels"] == 2, "stereo")
    check(audio["sample_rate"] == "48000", "audio rate")
    check(abs(float(audio["duration"])-50) < .05, "audio duration")
    check(abs(float(video["duration"])-50) < .01, "video duration")
    if rate == 60:
        check(int(video["bit_rate"]) >= 5000000, "source bitrate")
    print(name, frames, "frames", video["bit_rate"], "bps")
    return path


def main():
    textures = [png("art/" + k, s) for k, s in ART.items()]
    screenshots = [png(f"screens/{i:02d}-{name}", (1920, 1080)) for i, name in enumerate(SHOTS, 1)]
    check(len(set(sha(x) for x in screenshots)) == len(SHOTS), "duplicate frame")
    videos = [
        movie("Tidewatch-Atoll", (1920, 1080), 3000, 60),
        movie("Tidewatch-preview", (1280, 720), 1500, 30),
    ]
    files = sorted(textures + screenshots + videos)
    manifest = STAGE / "SHA256SUMS"
    manifest.write_text("".join(f"{sha(p)}  {p.relative_to(STAGE)}\n" for p in files))
    filename = STAGE / f"Tidewatch-Atoll-{VERSION}-press-kit.zip"
    with zipfile.ZipFile(filename, "w", compression=zipfile.ZIP_STORED) as archive:
        for path in [manifest] + files:
            archive.write(path, str(path.relative_to(STAGE)))
    with zipfile.ZipFile(filename) as archive:
        check(archive.testzip() is None, "archive CRC")
        check(len(archive.namelist()) == len(files) + 1, "archive contents")
    print(f"PASS {len(textures)} store assets, {len(screenshots)} unaltered game frames, {len(videos)} films")
    print(sha(filename), filename.name)


if __name__ == "__main__":
    main()
