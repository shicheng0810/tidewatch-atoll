"""Single-computer classroom edition. No accounts, transcript store or public routes."""

import argparse
import re
import struct
import hmac
import json
import os
import secrets
import signal
import subprocess
import sys
import threading
import time
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from coach import PORTS, DeepSeek, State, integer, plan
from local import (
    HERE,
    PORTABLE,
    MODEL,
    RATE,
    MAX_SECONDS,
    WHISPER,
    Worker,
    child_env,
    hear,
    VOICE_GATE,
)
from spoken import reconcile, normalize, latin_input
from scope import EARLY, TRIVIA, possible_route
from glossary import classroom_help, other_reading
from realtime import HZ, MODELS, Realtime

SITE = HERE.parent / "build/web"
BIND = "127.0.0.1"
STATIC = {
    p: "application/javascript;charset=utf-8"
    for p in (
        "index.js",
        "index.audio.position.worklet.js",
        "index.audio.worklet.js",
        "studio.js",
        "logbook.js",
        "mic_check.js",
        "ear.js",
    )
}
STATIC.update(
    {
        "index.pck": "application/octet-stream",
        "index.wasm": "application/wasm",
        "index.icon.png": "image/png",
        "index.apple-touch-icon.png": "image/png",
        "index.png": "image/png",
        "studio.css": "text/css;charset=utf-8",
    }
)


def studio_page():
    page = (SITE / "index.html").read_text()
    marker = '<script src="index.js">'
    if not all(
        x in page for x in (marker, '"canvasResizePolicy":2', '<canvas id="canvas">')
    ):
        raise ValueError("Unexpected game shell. Rebuild the matching Web version.")
    return (
        page.replace("</head>", '<link rel="stylesheet" href="/studio.css"></head>')
        .replace(
            '<canvas id="canvas">',
            '<canvas id="canvas" width="1600" height="900" lang="en">',
        )
        .replace('"canvasResizePolicy":2', '"canvasResizePolicy":0')
        .replace(
            marker,
            (HERE / "studio.html").read_text()
            + '\n<script src="/logbook.js"></script><script src="/mic_check.js"></script><script src="/studio.js"></script>\n'
            + marker,
        )
        .encode("utf-8")
    )


def command(text, board, adviser=None, classify=None, alternative=""):
    state = State.read(board)
    if not isinstance(text, str) or not 1 <= len(text.strip()) <= 220:
        raise ValueError("words")
    q = normalize(text)
    if not isinstance(alternative, str) or len(alternative) > 220:
        raise ValueError("alternative")
    other = normalize(alternative)
    if re.search(EARLY[0][1], q) or re.search(EARLY[0][1], other):
        return {
            "packet": {"action": "teacher", "revision": state.revision},
            "engine": "local",
            "say": "",
        }
    if not latin_input(text) or not latin_input(alternative):
        return {
            "packet": None
            if board.get("task") == "resume"
            else {"action": "guide_english", "revision": state.revision},
            "engine": "english",
            "say": "",
        }
    if board.get("room") is True:
        if board.get("task") in ("moving", "off") or board.get("ready") is not True:
            raise ValueError("wait")
    if board.get("task") != "resume":
        cue = classroom_help(q, board.get("caption"), board.get("task"))
        if (
            not cue
            and other
            and not any(
                re.search(rule, q) for rule in (*TRIVIA, *(rule for _, rule in EARLY))
            )
        ):
            cue = other_reading(q, other)
        if cue:
            return {
                "packet": {"action": cue, "revision": state.revision},
                "engine": "local",
                "say": "",
            }
    if board.get("room") is True:
        move_to = reconcile(q, other, board)
        if not move_to and other and board.get("task") in ("pick", "flag", "continue"):
            destination = possible_route(q, other, state.phase)
            if destination in PORTS and destination in state.allowed:
                move_to = ("suggest", PORTS.index(destination))
        if move_to:
            op, value = move_to
            if op in ("scaffold", "sidetrack"):
                return {
                    "packet": {
                        "action": "hint" if op == "scaffold" else "refocus",
                        "revision": state.revision,
                    },
                    "engine": "local",
                    "say": "",
                }
            return {
                "packet": {
                    "revision": state.revision,
                    "op": op,
                    "value": value,
                    "turn": integer(board.get("turn"), 9),
                },
                "engine": "player",
                "say": "",
            }
    answer = plan(q, state, adviser, classify)
    if board.get("task") == "resume" and answer["action"] != "teacher":
        # Do not allow an experiment to start while the class is paused.
        return {"packet": None, "engine": "hold", "say": ""}
    return {
        "packet": {"action": answer["action"], "revision": state.revision},
        "engine": answer["engine"],
        "say": answer["say"],
    }


def check_microphone(heard):
    """Return only a test-lamp signal. No live board, adviser, transcript or storage."""
    if heard.get("recovery"):
        return {"lamp": "offline"}
    if not heard.get("text") or not all(
        isinstance(s, str) and latin_input(s)
        for s in (heard["text"], heard.get("alternative", ""))
    ):
        return {"lamp": "unclear"}
    # The task, labels and subject are fixed. Never use the current puzzle
    # or the active class's seats for calibration.
    response = reconcile(
        heard["text"],
        heard.get("alternative", ""),
        {
            "room": True,
            "task": "puzzle",
            "scope": "island",
            "subject": 0,
            "cards": [10, 11, 12],
        },
    )
    return {
        "lamp": {
            ("choose", 1): "second",
            ("pause", 0): "pause",
            ("choose", 0): "different",
            ("choose", 2): "different",
        }.get(response, "unclear")
    }


def report_turn(observation, board):
    """Use the same deterministic controls as the offline room. Never trust a remote op."""
    state = State.read(board)
    purpose = observation.purpose
    q = normalize(observation.words)

    def send(packet):
        return {"packet": packet, "engine": "realtime", "say": ""}

    def help_action(action):
        return send({"action": action, "revision": state.revision})

    if purpose == "adult" or re.search(EARLY[0][1], q):
        return help_action("teacher")
    if not latin_input(observation.words):
        return send(None) if board["task"] == "resume" else help_action("guide_english")
    if purpose == "noise":
        return {"silence": True}
    if purpose == "unclear" or not q:
        if board["task"] == "resume":
            return send(None)
        return send(
            {
                "op": "repair",
                "turn": integer(board["turn"], 9),
                "revision": state.revision,
                "value": 1,
            }
        )
    if purpose == "outside":
        return send(None) if board["task"] == "resume" else help_action("refocus")
    if purpose == "move":
        answer = command(q, board)
    elif board["task"] == "resume":
        return send(None)
    else:
        # A question can only request help, never vote. Even a correct answer
        # in a question isn't evidence submitted by the participant.
        cue = classroom_help(q, board.get("caption"), board.get("task"))
        if cue:
            return help_action(cue)
        teaching = plan(
            q, state, classify=lambda *_: {"category": purpose, "confidence": 0.9}
        )
        answer = {
            "packet": {"action": teaching["action"], "revision": state.revision},
            "say": teaching["say"],
        }
    answer["engine"] = "realtime"
    return answer


class Classroom:
    def __init__(self, adviser=None, models=True, listen=True, realtime=None):
        if realtime is not None:
            if adviser is not None:
                raise ValueError("choose one provider")
            models = listen = False
        self.realtime = realtime
        self.permit = ""
        self.page = studio_page()
        self.secret = secrets.token_urlsafe(32)
        self.poll_at = time.monotonic()
        self.adviser = adviser
        self.busy = threading.Lock()
        self.lines = {}
        self.lock = threading.Lock()
        self.speaker = Worker("narrator", "speaker", models)
        self.tutor = Worker("tutor", "understand", models)
        self.listener_lock = threading.Lock()
        self.closed = False
        self.restarts = {"en": []}
        self.listeners = {
            "en": Worker(
                "",
                "",
                enabled=listen and VOICE_GATE.exists() and MODEL.is_file(),
                language="en",
            )
        }
        self.listen = listen and VOICE_GATE.exists()

    def _recognition_state(self, lang):
        with self.listener_lock:
            listener = self.listeners[lang]
            if self.closed:
                return "off"
            if listener.status != "off":
                return listener.status
            # Do not start a command-line transcriber per utterance when a
            # resident process has faulted. It lacks the second reading, and
            # under load model startup is the expensive part.
            if listener.closed:
                return "off"
            if self.listen and WHISPER.is_file() and MODEL.is_file():
                return "cli"
            return "off"

    def _restore(self, lang, lost):
        """Discard the failed request and start an independent CPU reader.

        The endpoint serializes audio turns. The stop handler can race with
        this call, so never publish a replacement once shutdown has begun.
        Repeated startup failures must not create a process on every poll.
        """
        with self.listener_lock:
            if self.closed or self.listeners[lang] is not lost:
                return
            now = time.monotonic()
            recent = [t for t in self.restarts[lang] if now - t < 90]
            if len(recent) >= 2:
                return
            self.restarts[lang] = recent + [now]
            self.listeners[lang] = Worker("", "", language=lang, cpu=True)

    def transcribe(self, pcm, lang, task):
        if not self.listen or lang not in self.listeners:
            raise ValueError("language")
        if len(pcm) % 2 or not 2 * RATE * 0.32 <= len(pcm) <= 2 * RATE * MAX_SECONDS:
            raise ValueError("length")
        with self.listener_lock:
            if self.closed:
                raise RuntimeError("closed")
            listener = self.listeners[lang]
        if listener.status == "loading":
            return {"text": "", "recovery": "loading"}
        try:
            if listener.closed:
                raise RuntimeError("listener stopped")
            return hear(pcm, lang, listener, task)
        except (OSError, RuntimeError, subprocess.SubprocessError, TimeoutError):
            # Retrying a previously captured utterance would risk applying
            # it to the next pupil. Never retain the audio or replay it.
            listener.close()
            self._restore(lang, listener)
            return {"text": "", "recovery": self._recognition_state(lang)}

    def status(self):
        self.poll_at = time.monotonic()
        return {
            "voice": self.speaker.status,
            "meaning": self.tutor.status,
            "asr": {lang: self._recognition_state(lang) for lang in self.listeners},
            "cloud": self.adviser is not None,
            "realtime": self.realtime.info() if self.realtime else None,
        }

    def ask(self, data):
        if type(data) is not dict or type(data.get("state")) is not dict:
            raise ValueError("packet")
        board = data["state"]
        answer = command(
            data.get("question"),
            board,
            self.adviser,
            self.tutor.classify if self.tutor.status == "ready" else None,
            data.get("alternative", ""),
        )
        return self.offer(answer, board, False)

    def authorize(self, request):
        if (
            not self.realtime
            or not self.realtime.available()
            or request != {"consent": "adult-demo", "model": self.realtime.model}
        ):
            raise ValueError("demo")
        self.permit = secrets.token_urlsafe(20)
        return {"permit": self.permit}

    def revoke(self, permit):
        if (
            self.realtime
            and self.permit
            and hmac.compare_digest(self.permit.encode(), permit.encode())
        ):
            self.permit = ""
            with self.lock:
                self.lines.clear()
            self.realtime.disconnect()

    def turn(self, body, language, permit):
        if (
            not self.realtime
            or not self.permit
            or not hmac.compare_digest(self.permit.encode(), permit.encode())
        ):
            raise ValueError("consent")
        if len(body) < 5:
            raise ValueError("turn")
        size = struct.unpack_from("<I", body)[0]
        if not 1 <= size <= 8192 or size + 4 > len(body):
            raise ValueError("metadata")
        board = json.loads(body[4 : 4 + size])
        observation = self.realtime.observe(body[4 + size :], language, board)
        if self.permit != permit:
            raise RuntimeError("revoked")
        answer = report_turn(observation, board)
        return self.offer(answer, board, True)

    def offer(self, answer, board, remote):
        # Only Godot knows whether a specific lesson can change route now.
        # Keep the recorded acknowledgement for a queued third crossing.
        changing_route = (
            board.get("island") is not None
            and (answer.get("packet") or {}).get("action") in PORTS
        )
        if (
            changing_route
            or board.get("scope") == "island"
            or board.get("task") in ("explain", "revisit", "verify", "resume")
            or board.get("page") in ("race", "finish")
        ):
            answer["say"] = ""
        line = answer.get("say", "")
        live = self.realtime.available() if remote else self.speaker.status == "ready"
        if line and board.get("voice") is True and live:
            token = secrets.token_urlsafe(18)
            with self.lock:
                self.lines.clear()
                self.lines[token] = (
                    time.monotonic() + 5.0,
                    line,
                    self.permit if remote else "",
                )
            answer["ticket"] = token
        return answer

    def speech(self, data):
        if type(data) is not dict or type(data.get("ticket")) is not str:
            raise ValueError("ticket")
        with self.lock:
            end, line, permit = self.lines.pop(data["ticket"], (0, None, ""))
        if not line or end < time.monotonic():
            raise ValueError("expired")
        if permit:
            if permit != self.permit:
                raise ValueError("revoked")
            return self.realtime.audio(line)
        return self.speaker.audio(line)

    def close(self):
        with self.listener_lock:
            self.closed = True
            readers = list(self.listeners.values())
        if self.realtime:
            self.realtime.close()
        for model in [self.speaker, self.tutor, *readers]:
            model.close()


class LocalServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True

    def handle_error(self, request, client_address):
        # A disconnected client may leave voice data on the stack.
        pass


class Endpoint(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def setup(self):
        super().setup()
        self.connection.settimeout(12)

    def log_message(self, *args):
        pass

    def headers_for(self, code, mime, length):
        self.send_response(code)
        self.send_header("Content-Type", mime)
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header(
            "Permissions-Policy",
            "camera=(), microphone=(self), geolocation=(), display-capture=()",
        )
        self.send_header(
            "Content-Security-Policy",
            "default-src 'self'; connect-src 'self'; script-src 'self' 'unsafe-inline' 'wasm-unsafe-eval' blob:; "
            "style-src 'self' 'unsafe-inline'; worker-src 'self' blob:; img-src 'self' data: blob:; "
            "media-src 'self' blob:; object-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
        )
        if length is None:
            self.send_header("Transfer-Encoding", "chunked")
        else:
            self.send_header("Content-Length", str(length))
        if code >= 400:
            self.close_connection = True
            self.send_header("Connection", "close")
        self.end_headers()

    def result(self, code, data=None):
        body = json.dumps(
            data if data is not None else {"error": "unavailable"},
            separators=(",", ":"),
            ensure_ascii=False,
        ).encode("utf-8")
        self.headers_for(code, "application/json;charset=utf-8", len(body))
        self.wfile.write(body)

    def same_host(self):
        return self.headers.get_all("Host") == [self.server.hostport]

    def do_GET(self):
        if not self.same_host():
            return self.result(403)
        path = self.path
        if path in ("/", "/index.html"):
            page = self.server.room.page
            self.headers_for(200, "text/html;charset=utf-8", len(page))
            self.wfile.write(page)
            return
        name = path[1:]
        if name not in STATIC or path != "/" + name:
            return self.result(404)
        source = (
            HERE
            if name
            in {"studio.css", "studio.js", "logbook.js", "mic_check.js", "ear.js"}
            else SITE
        )
        file = source / name
        if not file.is_file() or file.is_symlink():
            return self.result(404)
        with file.open("rb") as stream:
            self.headers_for(200, STATIC[name], os.fstat(stream.fileno()).st_size)
            while True:
                block = stream.read(131072)
                if not block:
                    break
                self.wfile.write(block)

    def send_voice(self, stream):
        try:
            first = next(stream, None)
            if not first:
                return self.result(503)
            self.headers_for(200, "application/octet-stream", None)
            chunk = first
            while chunk:
                self.wfile.write(b"%x\r\n" % len(chunk) + chunk + b"\r\n")
                self.wfile.flush()
                chunk = next(stream, None)
            if self.server.room.realtime or self.server.room.speaker.status == "ready":
                self.wfile.write(b"0\r\n\r\n")
            else:
                self.close_connection = True
        except OSError:
            self.close_connection = True
        finally:
            stream.close()

    def do_POST(self):
        room = self.server.room
        auth = self.headers.get_all("Authorization", [])
        if not (
            self.same_host()
            and self.headers.get_all("Origin") == [self.server.origin]
            and len(auth) == 1
            and hmac.compare_digest(
                auth[0].encode(), ("Bearer " + room.secret).encode()
            )
        ):
            return self.result(403)
        lengths = self.headers.get_all("Content-Length", [])
        if (
            "Transfer-Encoding" in self.headers
            or len(lengths) != 1
            or not lengths[0].isdigit()
            or len(lengths[0]) > 7
        ):
            return self.result(400)
        demo = self.path == "/api/rehearse/en"
        test = self.path == "/api/check/en"
        audio = demo or test or self.path == "/api/asr/en"
        if self.headers.get_content_type() != (
            "application/octet-stream" if audio else "application/json"
        ):
            return self.result(415)
        length = int(lengths[0])
        limit = (
            8196 + 2 * HZ * MAX_SECONDS
            if demo
            else 2 * RATE * MAX_SECONDS
            if audio
            else 8192
        )
        if length < 1 or length > limit:
            return self.result(413)
        body = self.rfile.read(length)
        if len(body) != length:
            return self.result(400)
        if self.path == "/api/status":
            return self.result(200, room.status())
        permit = self.headers.get("X-Rehearsal", "")
        if self.path == "/api/end":
            room.revoke(permit)
            return self.result(200, {"ended": True})
        if not room.busy.acquire(False):
            return self.result(409)
        try:
            if demo:
                if not room.realtime or not room.realtime.available():
                    return self.result(503)
                reply = room.turn(body, self.path.rsplit("/", 1)[-1], permit)
                return self.result(200, reply)
            if audio:
                lang = self.path.rsplit("/", 1)[-1]
                if not room.listen:
                    return self.result(503)
                if test:
                    if room.realtime or room.adviser:
                        return self.result(503)
                    return self.result(
                        200, check_microphone(room.transcribe(body, lang, "puzzle"))
                    )
                reply = room.transcribe(
                    body, lang, self.headers.get("X-Lesson-Task", "")
                )
                return self.result(200, reply)
            data = json.loads(body)
            if self.path == "/api/rehearse":
                return self.result(200, room.authorize(data))
            if self.path == "/api/ask":
                return self.result(200, room.ask(data))
            if self.path == "/api/speak":
                return self.send_voice(room.speech(data))
            return self.result(404)
        except (ValueError, TypeError, KeyError, UnicodeError, RecursionError):
            return self.result(400)
        except (OSError, RuntimeError, subprocess.SubprocessError, TimeoutError):
            return self.result(503)
        finally:
            room.busy.release()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=17847 if PORTABLE else 17846)
    parser.add_argument(
        "--no-open",
        action="store_true",
        help="Write the private lesson URL to the caller.",
    )
    provider = parser.add_mutually_exclusive_group()
    provider.add_argument(
        "--deepseek",
        action="store_true",
        help="Opt in to paid planning with DEEPSEEK_API_KEY.",
    )
    provider.add_argument(
        "--openai-demo",
        nargs="?",
        choices=MODELS,
        const=MODELS[0],
        help="Adult-only, metered Realtime rehearsal. No local AI weights required.",
    )
    parser.add_argument(
        "--light",
        action="store_true",
        help="Use pre-rendered cues and rules only for teaching.",
    )
    parser.add_argument(
        "--text", action="store_true", help="Disable audio recognition."
    )
    args = parser.parse_args()
    if PORTABLE:
        if args.openai_demo or args.deepseek:
            parser.error("The offline classroom has no cloud services.")
        args.light = True
    if not 0 <= args.port <= 65535:
        parser.error("Invalid port")
    adviser = None
    realtime = None
    if args.openai_demo:
        if args.light or args.text:
            parser.error("Choose --openai-demo alone or run locally.")
        try:
            import websockets.sync.client  # noqa: F401
        except ImportError:
            parser.error(
                "Install the opt-in Realtime support first. See docs/DEVELOPMENT.md."
            )
        key = os.environ.pop("OPENAI_API_KEY", "").strip()
        if not key and sys.stdin.isatty() and not args.no_open:
            import getpass

            key = getpass.getpass(
                "Enter the OpenAI API key here. It will not be shown or saved. Press Return to cancel. "
            ).strip()
        if not key:
            parser.error(
                "No API key supplied. Open the offline classroom to play without an API key."
            )
        try:
            realtime = Realtime(key, args.openai_demo)
        except ValueError:
            parser.error("Invalid credential format.")
        del key
    if args.deepseek:
        key = os.environ.pop("DEEPSEEK_API_KEY", "").strip()
        if not key:
            parser.error(
                "Please set DEEPSEEK_API_KEY for this process, or run without --deepseek."
            )
        adviser = DeepSeek(key)
    if not (SITE / "index.pck").is_file():
        parser.error("Run tools/build.sh web once before using this classroom.")
    try:
        http = LocalServer((BIND, args.port), Endpoint)
    except OSError:
        parser.error(
            "Local classroom port is in use. Close the previous lesson or use --port 0."
        )
    with http:
        http.hostport = BIND + ":" + str(http.server_address[1])
        http.origin = "http://" + http.hostport
        http.room = Classroom(
            adviser, models=not args.light, listen=not args.text, realtime=realtime
        )
        address = http.origin + "/#" + http.room.secret
        stopped = threading.Event()
        for sig in (signal.SIGINT, signal.SIGTERM, getattr(signal, "SIGHUP", None)):
            if sig is None:
                continue
            signal.signal(sig, lambda *_: stopped.set())
        http.timeout = 0.45
        try:
            if args.no_open:
                print(address, flush=True)
            elif sys.platform == "darwin":
                print(
                    "Tidewatch Classroom is running locally. Close the classroom tab to end in about 90 seconds, or press Control+C to stop now.",
                    flush=True,
                )
                subprocess.run(["/usr/bin/open", address], check=True, env=child_env())
            else:
                if not webbrowser.open(address):
                    print(
                        "No default browser found. Open a browser and try again.",
                        flush=True,
                    )
                    return
            while not stopped.is_set() and time.monotonic() - http.room.poll_at < 90:
                http.handle_request()
        finally:
            http.room.close()


if __name__ == "__main__":
    main()
