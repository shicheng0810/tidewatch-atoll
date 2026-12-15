# Contributing

Thanks for helping Tidewatch Atoll. This project is maintained by a working
teacher and used in a real classroom, so changes are reviewed for classroom
safety first and features second.

## Run the tests

The test suite lives in `tests/` (GDScript, Node, Python, and shell checks).
See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) for setup (Godot 4.7.2) and
the exact commands, and [docs/QA.md](docs/QA.md) for what each check covers.
Please run the relevant tests before opening a pull request and say which
ones you ran.

## Privacy red lines

These are not negotiable:

- **No student data, ever.** Pull requests must not contain student names,
  recordings, transcripts, grades, rosters, or school-identifying material —
  not in code, tests, fixtures, screenshots, or commit messages.
- **No credentials.** API keys are read from the environment only. Never
  commit a key, token, or `.env` file.
- **Offline by default.** The standard game and classroom edition must keep
  working with no account and no network. Anything that sends data off the
  machine needs explicit discussion in an issue first, and the adult-only
  rehearsal mode must stay separate from the classroom build.
- **Pixel never grades.** The AI character may ask questions and explain
  words; it must not score, rank, or decide anything about a student.

## Good contributions

- Bug fixes with a failing test first
- New islands or lesson content that follows the predict → experiment →
  compare → explain pattern in [docs/COURSE.md](docs/COURSE.md)
- Translations of teacher materials
- Accessibility and classroom-hardware fixes (projectors, shared microphones,
  big-button controllers)

Open an issue before large changes so we can agree on the classroom impact.
