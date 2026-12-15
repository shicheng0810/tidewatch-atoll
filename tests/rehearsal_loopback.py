"""Offline Realtime wire fixture, only for synthetic audio in Playwright.

The production WebSocket client connects to this loopback peer. Dummy credentials
never leave 127.0.0.1. No OpenAI API calls, no model, no real student recordings.
"""

import array
import base64
import json
import math
import os
import sys
import threading
from pathlib import Path
from unittest.mock import patch

from websockets.sync.client import connect
from websockets.sync.server import serve

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "radio"))
from realtime import HZ, MODELS
from server import main

RESPONSES = iter(
    [
        ("Can we talk about dinosaurs?", "outside"),
        ("How many days matched?", "count"),
        ("I choose number two", "move"),
        ("Please try ice", "new_conditions"),
        ("Can I put it in the box?", "cost"),
        ("Pause the game", "move"),
        ("Let's continue", "move"),
        ("I need a teacher. I choose three.", "adult"),
    ]
)


def fixture(socket):
    def send(kind, **data):
        socket.send(json.dumps({"type": kind, **data}))

    assert socket.request.headers["Authorization"] == "Bearer loopback-test"
    send("session.created", session={"id": "offline-only"})
    setup = json.loads(socket.recv(3))
    assert setup["type"] == "session.update"
    config = setup["session"]
    assert config["audio"]["input"] == {
        "format": {"type": "audio/pcm", "rate": HZ},
        "turn_detection": None,
    }
    assert config["audio"]["output"]["voice"] == "marin"
    send("session.updated", session=config)
    for number, payload in enumerate(socket):
        event = json.loads(payload)
        assert event["type"] == "response.create"
        body = event["response"]
        assert body["conversation"] == "none"
        rid = f"mock_{number}"
        response = {"id": rid, "metadata": body["metadata"]}
        send("response.created", response={**response, "status": "in_progress"})
        part = body["input"][0]["content"][0]
        if body["output_modalities"] == ["text"]:
            assert (
                body["tool_choice"] == "required"
                and body["tools"][0]["name"] == "classroom_turn"
            )
            assert part["type"] == "input_audio"
            raw = base64.b64decode(part["audio"], validate=True)
            assert HZ < len(raw) < HZ * 20 and len(raw) % 960 == 0 and any(raw)
            words, purpose = next(RESPONSES)
            item = {
                "type": "function_call",
                "name": "classroom_turn",
                "status": "completed",
                "call_id": "test",
                "arguments": json.dumps({"words": words, "purpose": purpose}),
            }
        else:
            assert (
                body["output_modalities"] == ["audio"] and body["tool_choice"] == "none"
            )
            assert part["type"] == "input_text" and (
                "matching days" in part["text"] or "Course set for ice" in part["text"]
            )
            # A quiet, one-second sine tone makes playback duration observable.
            pcm = array.array(
                "h", (round(900 * math.sin(432 * math.tau * i / HZ)) for i in range(HZ))
            ).tobytes()
            for i in range(0, len(pcm), 2400):
                send(
                    "response.output_audio.delta",
                    response_id=rid,
                    delta=base64.b64encode(pcm[i : i + 2400]).decode(),
                )
            item = {
                "type": "message",
                "role": "assistant",
                "status": "completed",
                "content": [{"type": "output_audio", "transcript": part["text"]}],
            }
        usage = {
            "input_token_details": {"text_tokens": 400, "audio_tokens": 20},
            "output_token_details": {"text_tokens": 20, "audio_tokens": 40},
            "output_tokens": 60,
        }
        send(
            "response.done",
            response={
                **response,
                "status": "completed",
                "output": [item],
                "usage": usage,
            },
        )


if __name__ == "__main__":
    with serve(fixture, "127.0.0.1", 0) as fake:
        host, port = fake.socket.getsockname()
        thread = threading.Thread(target=fake.serve_forever, daemon=True)
        thread.start()

        def redirect(url, **kwargs):
            assert url == "wss://api.openai.com/v1/realtime?model=" + MODELS[0]
            assert kwargs["proxy"] is None
            return connect(f"ws://127.0.0.1:{port}/", **kwargs)

        with (
            patch("websockets.sync.client.connect", redirect),
            patch.dict(os.environ, OPENAI_API_KEY="loopback-test"),
        ):
            main()
