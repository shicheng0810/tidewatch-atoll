"""Short-lived, local-only workers. No access to credentials or classroom files."""

import array
import base64
import io
from functools import lru_cache
import json
import os
from pathlib import Path
import select
import subprocess as sp
import struct
import sys
import threading
import time
import wave

BUNDLE = bool(getattr(sys, "frozen", False))
PACKED = (Path(__file__).resolve().parent / "offline.flag").is_file()
PORTABLE = BUNDLE or PACKED
WINDOWS = os.name == "nt"
HERE = (
    Path(sys._MEIPASS).parent / "Resources/radio"
    if BUNDLE
    else Path(__file__).resolve().parent
)
BASE = HERE.parent / ("voice" if PORTABLE else ".cache/voice")
BIN = (
    Path(sys._MEIPASS) / "Tools"
    if BUNDLE
    else HERE.parent / "Tools"
    if PACKED
    else BASE / "build/bin"
)
WHISPER = BIN / "whisper-cli"
VOICE_GATE = BASE / "ggml-silero-v6.2.0.bin"
CONTEXT = {
    "puzzle": 10,
    "basis": 11,
    "observe": 12,
    "reflect": 13,
    "pick": 1,
    "choice": 1,
    "tally": 2,
    "freight": 3,
    "collect": 4,
    "flag": 5,
    "load": 6,
    "explain": 7,
    "lane": 8,
    "verify": 9,
}
MODEL = BASE / "ggml-base.en.bin"
RATE = 16000
MAX_SECONDS = 10


def child_env():
    # Do not inherit service credentials, proxies or user-installed Python modules.
    return {
        key: os.environ[key]
        for key in (
            "PATH",
            "HOME",
            "TMPDIR",
            "LANG",
            "LC_CTYPE",
            "SYSTEMROOT",
            "WINDIR",
            "TEMP",
            "TMP",
        )
        if key in os.environ
    } | {"PYTHONNOUSERSITE": "1", "HF_HUB_OFFLINE": "1", "DO_NOT_TRACK": "1"}


@lru_cache(maxsize=1)
def listener_path():
    suffix = ".exe" if WINDOWS else ""
    first = BIN / ("pixel-listener" + suffix)
    fast = BIN / ("pixel-listener-avx2" + suffix)
    if PACKED and fast.is_file() and first.is_file():
        try:
            backend = sp.check_output(
                [str(first), "--math"],
                timeout=4,
                env=child_env(),
                creationflags=sp.CREATE_NO_WINDOW if WINDOWS else 0,
                cwd=BASE,
                stdin=sp.DEVNULL,
                stderr=sp.DEVNULL,
            )
            if backend.strip() == b"avx2":
                return fast
        except (OSError, sp.SubprocessError):
            pass
    return first


def recognize(pcm, language="en", resident=None):
    return hear(pcm, language, resident)["text"]


def accepted(text):
    if (
        not text
        or "\ufffd" in text
        or len(text) > 220
        or text.lstrip().startswith(("[", "("))
    ):
        return ""
    return text


def hear(pcm, language="en", resident=None, task=""):
    if language != "en":
        raise ValueError("language")
    model = MODEL
    if len(pcm) % 2 or len(pcm) > 2 * RATE * MAX_SECONDS or len(pcm) < 2 * RATE * 0.32:
        raise ValueError("length")
    parts = array.array("h")
    parts.frombytes(pcm)
    if sys.byteorder != "little":
        parts.byteswap()
    # Ignore an empty/silent press before ASR. Never put student words in argv or on disk.
    windows = [parts[i : i + 320] for i in range(0, len(parts), 320)]
    active = [
        i
        for i, block in enumerate(windows)
        if sum(x * x for x in block) > len(block) * 135**2
    ]
    if len(active) < 6:
        return {"text": "", "silence": True}
    start = max(active[0] - 9, 0) * 640
    end = min((active[-1] + 14) * 640, len(pcm))
    if resident is not None and resident.status == "ready":
        raw = pcm[start:end]
        mode = CONTEXT.get(task)
        other = None
        if mode and getattr(resident, "paired", False):
            (spans, silence, confidence, text), other = resident.interpret(
                raw, mode, True
            )
        else:
            spans, silence, confidence, text = resident.listen(raw)
        if spans < 3:
            return {"text": "", "silence": True}
        # Silero heard a voice. An uncertain transcription should prompt a
        # retry on this turn rather than making the pupil wait for a nudge.
        if silence > 0.92 or confidence < 0.29:
            return {"text": ""}
        result = {"text": accepted(text)}
        # Run a second neutral vocabulary pass. It may *propose* an unclear
        # move. It cannot silently resolve a contradiction or cast a ballot.
        if result["text"] and mode:
            _, rest, score, alternative = other or resident.listen(raw, mode)
            alternative = accepted(alternative)
            if alternative and alternative != text and score >= 0.34 and rest < 0.92:
                result["alternative"] = alternative
        return result
    if not VOICE_GATE.is_file():
        raise RuntimeError("Missing VAD")
    with io.BytesIO() as dst:
        with wave.open(dst, "wb") as w:
            w.setparams((1, 2, RATE, 0, "NONE", ""))
            w.writeframes(pcm[start:end])
        response = sp.run(
            [
                str(WHISPER),
                "-m",
                str(model),
                "-ng",
                "-np",
                "-nt",
                "-l",
                language,
                "--vad",
                "-vm",
                str(VOICE_GATE),
                "-vspd",
                "96",
                "-t",
                "4",
                "-bs",
                "1",
                "-bo",
                "1",
                "-otxt",
                "-of",
                "-",
                "-f",
                "-",
            ],
            timeout=6,
            input=dst.getvalue(),
            stdout=sp.PIPE,
            stderr=sp.DEVNULL,
            check=True,
            cwd=BASE,
            env=child_env(),
        )
    result = " ".join(response.stdout.decode("utf8", "replace").split()).strip()
    return {"text": accepted(result), "silence": not result}


class Worker:
    """Non-blocking startup. A broken or late process fails closed to local prompts."""

    def __init__(self, environment, name, enabled=True, language=None, *, cpu=False):
        self.python = BASE / environment / "bin/python"
        self.entry = HERE / (name + ".py")
        self.language = language
        self.gate = threading.Lock()
        self.lifecycle = threading.Lock()
        self.closed = False
        self.process = None
        self.buffer = bytearray()
        self.status = "off"
        self.paired = False
        self.argv = [str(self.python), "-B", "-u", str(self.entry)]
        if language is not None and language != "en":
            raise ValueError("language")
        if language == "en":
            model = MODEL
            self.argv = [
                str(listener_path()),
                model.name,
                language,
                VOICE_GATE.name,
            ]
            if cpu:
                self.argv.append("cpu")
        if enabled and Path(self.argv[0]).exists():
            self.status = "loading"
            threading.Thread(target=self._start, daemon=True).start()

    def _start(self):
        try:
            with self.lifecycle:
                if self.closed:
                    return
                self.process = sp.Popen(
                    self.argv,
                    stdin=sp.PIPE,
                    stdout=sp.PIPE,
                    stderr=sp.DEVNULL,
                    bufsize=0,
                    creationflags=sp.CREATE_NO_WINDOW if WINDOWS else 0,
                    cwd=BASE,
                    env=child_env(),
                )
                if not WINDOWS:
                    os.set_blocking(self.process.stdin.fileno(), False)
            message = self._read(90)
            self.paired = bool(self.language and message == b"ready-paired")
            if not (
                (message == b"ready" or self.paired)
                if self.language
                else json.loads(message) == {"ready": True}
            ):
                raise RuntimeError("warmup")
            with self.lifecycle:
                if not self.closed:
                    self.status = "ready"
        except Exception:
            self.close()

    def _window_io(self, callback, wait):
        # select() on Windows accepts sockets, not the child's anonymous pipes.
        # Keep the same deadlines. A timeout closes the worker and wakes I/O.
        result = []

        def run():
            try:
                result.append(callback())
            except (ValueError, OSError, RuntimeError):
                pass

        job = threading.Thread(target=run, daemon=True)
        job.start()
        job.join(max(0.0, wait))
        if job.is_alive():
            raise TimeoutError()
        if not result:
            raise RuntimeError("worker")
        return result[0]

    def _read(self, wait):
        if WINDOWS:
            return self._window_io(lambda: self._readline(wait), wait)
        return self._readline(wait)

    def _readline(self, wait):
        limit = time.monotonic() + wait
        fd = self.process.stdout.fileno()
        while True:
            i = self.buffer.find(b"\n")
            if i >= 0:
                line = bytes(self.buffer[:i])
                del self.buffer[: i + 1]
                return line
            remaining = limit - time.monotonic()
            if remaining <= 0 or (
                not WINDOWS and not select.select([fd], [], [], remaining)[0]
            ):
                raise TimeoutError()
            data = os.read(fd, 65536)
            if not data or len(self.buffer) + len(data) > 256000:
                raise RuntimeError("worker")
            self.buffer.extend(data)

    def _write(self, data):
        if WINDOWS:
            return self._window_io(lambda: self._write_frame(data), 1.6)
        return self._write_frame(data)

    def _write_frame(self, data):
        # A stalled recognizer may stop reading halfway through a PCM frame.
        # Time out writes as well as reads so the control lane stays available.
        limit = time.monotonic() + 1.6
        fd = self.process.stdin.fileno()
        frame = memoryview(data)
        while frame:
            remaining = limit - time.monotonic()
            if remaining <= 0 or (
                not WINDOWS and not select.select([], [fd], [], remaining)[1]
            ):
                raise TimeoutError()
            try:
                sent = os.write(fd, frame)
            except BlockingIOError:
                continue
            if sent <= 0:
                raise OSError("write failed")
            frame = frame[sent:]

    def _send(self, request):
        data = json.dumps(request, ensure_ascii=False).encode("utf8") + b"\n"
        self._write(data)

    def listen(self, pcm, mode=0):
        return self.interpret(pcm, mode, False)[0]

    def interpret(self, pcm, mode, paired):
        if self.status != "ready" or not self.gate.acquire(False):
            raise RuntimeError("busy")
        try:
            # Both readings share one budget, including the PCM write.
            deadline = time.monotonic() + (10 if PACKED else 6)
            header = len(pcm) | ((int(mode) | (0xC0 if paired else 0x80)) << 24)
            self._write(struct.pack("<I", header) + pcm)
            rows = []
            for _ in range(2 if paired else 1):
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    raise TimeoutError()
                # A token stream may end halfway through a UTF-8 character.
                # Consume BOTH rows so none can leak to the following seat.
                # A malformed transcript is a request to repeat, not a broken
                # process. Never attempt to grade its valid prefix.
                parts = self._read(remaining).split(b"\t", 3)
                words = parts[3].decode("utf8", errors="replace").strip()
                rows.append((int(parts[0]), float(parts[1]), float(parts[2]), words))
            if any("\ufffd" in row[3] for row in rows):
                return [(n, s, c, "") for n, s, c, _ in rows]
            return rows
        except Exception:
            self.close()
            raise RuntimeError("listener stopped") from None
        finally:
            self.gate.release()

    def classify(self, text, phase):
        if self.status != "ready" or not self.gate.acquire(False):
            raise RuntimeError("offline")
        try:
            self._send({"text": text, "phase": phase})
            return json.loads(self._read(1.6))
        except Exception:
            self.close()
            raise RuntimeError("unavailable") from None
        finally:
            self.gate.release()

    def audio(self, line):
        if self.status != "ready" or not self.gate.acquire(False):
            return
        finished = False
        try:
            self._send(line)
            limit = time.monotonic() + 19
            while True:
                message = self._read(min(4.0, limit - time.monotonic()))
                if message == b".":
                    finished = True
                    break
                yield base64.b64decode(message, validate=True)
        except Exception:
            self.close()
        finally:
            if not finished and not self.closed:
                # Stop GPU work promptly when a human interrupts or the question changes.
                try:
                    self._send(None)
                    deadline = time.monotonic() + 2.0
                    while self._read(deadline - time.monotonic()) != b".":
                        pass
                except Exception:
                    self.close()
            self.gate.release()

    def close(self):
        with self.lifecycle:
            if self.closed:
                return
            self.closed = True
            self.status = "off"
            p = self.process
            if p:
                if p.poll() is None:
                    p.terminate()
                    try:
                        p.wait(timeout=2)
                    except sp.TimeoutExpired:
                        p.kill()
                        p.wait()
                p.stdin.close()
                p.stdout.close()
            self.buffer.clear()
