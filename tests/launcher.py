"""Exercise the Mac entry point in an isolated source checkout without a GUI."""

import os
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
FAKE = r"""#!/bin/bash
set -eu
if [[ "$1" == --version ]]; then
    echo "${MOCK_VERSION:-4.7.2.stable.official.test}"
elif [[ "$#" -eq 4 && "$1" == --headless && "$2" == --path && "$3" == "$PWD/game" && "$4" == --import ]]; then
    echo import >> "$TRACE"
    exit "${IMPORT_RESULT:-0}"
elif [[ "$#" -eq 2 && "$1" == --path && "$2" == "$PWD/game" ]]; then
    echo play >> "$TRACE"
else
    exit 9
fi
"""


def check(project):
    for name in (
        "Play Tidewatch.command",
        "tools/engine.sh",
        "tools/preview_mac.sh",
        "game/project.godot",
    ):
        (project / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ROOT / name, project / name)
    engine = project / ".cache/engine/4.7.2/bin/godot"
    engine.parent.mkdir(parents=True)
    engine.write_text(FAKE)
    engine.chmod(0o700)
    trace = project / "trace"

    def run(args=(), *, expected=(), success=False, **settings):
        trace.write_text("")
        env = dict(
            os.environ, TRACE=str(trace), GODOT="", MOCK_VERSION="", IMPORT_RESULT=""
        )
        result = subprocess.run(
            ["bash", "./Play Tidewatch.command", *args],
            cwd=project,
            env={**env, **settings},
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            timeout=15,
        )
        assert (result.returncode == 0) == success, result.stdout
        assert trace.read_text().splitlines() == list(expected), result.stdout
        return result.stdout

    run(["--verify"])
    run(["--unexpected"])
    assert "Need Godot 4.7.2" in run(MOCK_VERSION="4.8.stable.official.test")
    run(IMPORT_RESULT="6", expected=["import"])
    run(success=True, expected=["import", "play"])
    other = project / "test engine"
    engine.rename(other)
    run(GODOT=str(other), success=True, expected=["import", "play"])


if __name__ == "__main__":
    with TemporaryDirectory(prefix="tidewatch-source-") as root:
        check(Path(root) / "source with spaces")
    print(
        "PASS: verification, version, failed import, source launch and engine override."
    )
