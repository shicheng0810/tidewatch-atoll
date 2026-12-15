"""Compare decoded shipped cues with independent 432 and 440 Hz renders.

Use a fresh temp tree for each tuning. Never invoke the score generator in
the project. Vorbis streams have per-file IDs, so compare decoded waveforms.
"""

import csv
import json
from pathlib import Path
import subprocess
import sys
import tempfile

import numpy as np
import soundfile

from voices import A4, ASSETS, PITCHED, ROOT, UNTUNED


def rerender(path, base):
    folder = path / str(base)
    script = folder / "tools/score.py"
    script.parent.mkdir(parents=True)
    (folder / "game").mkdir()
    source = (ROOT / "tools/score.py").read_text()
    assert source.count("return 432 * 2 **") == 1
    source = source.replace("return 432 * 2 **", f"return {base} * 2 **")
    script.write_text(source)
    subprocess.run([sys.executable, "-I", "-B", str(script)], cwd=folder, check=True)
    return folder / "game/audio"


def decoded(path, name):
    data, rate = soundfile.read(path / (name + ".ogg"), dtype="float64", always_2d=True)
    assert rate == 32000 and np.all(np.isfinite(data)), name
    return data


def contrast(y, reference):
    assert y.shape == reference.shape
    # Waveform correlation is unaffected by any constant volume change.
    energy = np.sqrt(np.sum(y * y) * np.sum(reference * reference))
    assert energy > 0
    r = np.sum(y * reference) / energy
    return round(float(r), 9)


def main():
    report = []
    assert A4 == 432
    with tempfile.TemporaryDirectory(prefix="tidewatch-tuning-") as tmp:
        reference = rerender(Path(tmp), 432)
        other = rerender(Path(tmp), 440)
        names = sorted(file.stem for file in ASSETS.glob("*.ogg"))
        assert names == sorted(PITCHED + UNTUNED)
        for name in names:
            y = decoded(ASSETS, name)
            master = decoded(reference, name)
            control = decoded(other, name)
            r1 = contrast(y, master)
            r2 = contrast(y, control)
            row = dict(
                name=name,
                seconds=round(len(y) / 32000, 4),
                pitched=name in PITCHED,
                identical432=bool(np.array_equal(y, master)),
                identical440=bool(np.array_equal(y, control)),
                correlation432=r1,
                correlation440=r2,
            )
            print(name, r1, r2, flush=True)
            report.append(row)
    result = ROOT / "build/qa/tuning.json"
    result.parent.mkdir(parents=True, exist_ok=True)
    result.write_text(json.dumps(report, indent=2) + "\n")
    for row in report:
        assert row["correlation432"] > 0.995, row
        if row["pitched"]:
            # Even a brief percussive sound can be highly correlated.
            # A different tuning must measurably change the waveform.
            assert row["correlation432"] - row["correlation440"] > 0.02, row
            assert not row["identical440"]
        else:
            assert row["correlation440"] == row["correlation432"], row
    table = ROOT / "output/Tidewatch-tuning.csv"
    table.parent.mkdir(parents=True, exist_ok=True)
    with table.open("w", newline="", encoding="utf-8-sig") as f:
        sheet = csv.writer(f, lineterminator="\n")
        sheet.writerow(
            [
                "Source file",
                "Duration (s)",
                "Tuning",
                "Identical samples at 432",
                "Identical samples at 440",
                "Waveform correlation at 432",
                "Waveform correlation at 440",
            ]
        )
        for row in report:
            sheet.writerow(
                [
                    row["name"] + ".ogg",
                    row["seconds"],
                    "A4 = 432 Hz" if row["pitched"] else "Unpitched",
                    "Yes" if row["identical432"] else "No",
                    "Yes" if row["identical440"] else "No",
                    row["correlation432"],
                    row["correlation440"],
                ]
            )
    print(
        f"PASS: {len(PITCHED)} pitched cues agree with A4=432 masters. {len(UNTUNED)} environmental sounds unchanged by tuning."
    )


if __name__ == "__main__":
    main()
