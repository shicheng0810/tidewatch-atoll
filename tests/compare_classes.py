"""Compare the English reports from two synthetic runs, one typed and one spoken.

The fixtures deliberately vary their sailing choices. Only compare what reaches
the teacher. Keep every seat, attempt, hint and reason, including missing ones.
"""

import argparse
import csv
from pathlib import Path
from datetime import datetime, timezone

HEADERS = (
    "Group,Seat,Time,Island,Session,First choice,First hint,New choice,New reason,"
    "New hint,Retry choice,Retry reason,Retry hint,Review island,Review gap hours,"
    "Review choice,Review reason,Review hint"
).split(",")
ISLANDS = {"Wind Gap", "Twin Beacons", "Sun Shoal", "Ice Reach"}


def load(file, group, phase):
    with file.open(encoding="utf-8-sig", newline="") as source:
        data = csv.DictReader(source)
        assert data.fieldnames == HEADERS, file
        rows = list(data)
    assert len(rows) == 5, file
    assert len({r["Time"] for r in rows}) == len({r["Island"] for r in rows}) == 1
    for n, row in enumerate(rows, 1):
        assert len(row) == len(HEADERS) and all(row.values()), (file, n)
        assert (row["Group"], row["Seat"]) == (group, str(n))
        assert row["Session"] == phase and row["Island"] in ISLANDS
        # Rendering and speaking take different amounts of time. The wall-clock
        # stamp can differ, but both runs must meet the delayed review boundary.
        assert (
            datetime.fromisoformat(row.pop("Time").replace("Z", "+00:00")).tzinfo
            == timezone.utc
        )
        gap = row.pop("Review gap hours")
        if row["Review island"] == "—":
            assert gap == "—" and phase == "Lesson"
        else:
            assert row["Review island"] in ISLANDS and int(gap) >= 24, (file, n)
            if phase == "Review":
                assert row["Review island"] == row["Island"]
    return rows


def paired(typed, spoken, group, phase):
    a, b = (load(path, group, phase) for path in (typed, spoken))
    for i, (x, y) in enumerate(zip(a, b), 1):
        assert x == y, (typed.name, i, [k for k in x if x[k] != y[k]])
    return a


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("typed", type=Path)
    cli.add_argument("spoken", type=Path)
    args = cli.parse_args()
    assert not args.typed.samefile(args.spoken)
    covered = {"Lesson": set(), "Review": set()}
    attempts = 0
    for cycle in range(8):
        phase = "Lesson" if cycle < 4 else "Review"
        name = f"session-{cycle}.csv"
        rows = paired(args.typed / name, args.spoken / name, "D-5", phase)
        covered[phase].add(rows[0]["Island"])
        attempts += len(rows)
    assert all(units == ISLANDS for units in covered.values())
    # This independent exercise uses different decisions at each seat.
    # Swapping two reports could go unnoticed in a perfect-score fixture.
    build = Path(__file__).resolve().parents[1] / "build"
    mixed = paired(
        build / "lesson-five-text/report.csv",
        build / "lesson-five-en/report.csv",
        "B-5",
        "Lesson",
    )
    signatures = {tuple(r[k] for k in HEADERS[5:13]) for r in mixed}
    assert len(signatures) == len(mixed), "Expected a different pattern at each seat"
    print(
        f"PASS: {attempts} matched seat reports across four lessons and four reviews, plus {len(mixed)} distinct seat reports."
    )


if __name__ == "__main__":
    main()
