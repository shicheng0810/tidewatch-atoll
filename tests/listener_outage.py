"""Inject failures in the test's own English subprocess. Never part of a build."""

from pathlib import Path
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "radio"))
import server  # noqa: E402

index = 0
original = server.Worker


class Outage(original):
    def _start(self):
        if self.language == "en" and index:
            assert self.argv[-1] == "cpu"
            time.sleep(1.1)
        return super()._start()

    def interpret(self, pcm, mode, paired):
        global index
        if self.language == "en":
            index += 1
            if index in (1, 3, 4):
                self.process.terminate()
                self.process.wait(timeout=3)
            if index == 2:
                assert self.argv[-1] == "cpu"
        return super().interpret(pcm, mode, paired)


if __name__ == "__main__":
    server.Worker = Outage
    server.main()
