# Tidewatch Atoll

**An open-source sailing game that teaches English, probability, and AI literacy — built and used in a real classroom.**

You deliver oil to a lighthouse with Pixel, a small robot teacher. Along the
way you recover sailing logs, judge whether tomorrow brings a storm, and
decide how much cargo to risk. A rival forecaster claims to be right 100% of
the time. How many days did he actually get right?

Tidewatch Atoll is a local, same-screen game for 1–10 players, made with
Godot 4.7.2. Islands, boats, cargo holds, and the lighthouse are real-time
3D. The whole classroom experience — questions, answers, voice, subtitles,
teacher materials — runs in English.

## Why this exists

I teach an AI introduction class to middle-school students in the United
States. Most "AI for kids" software is a chatbot wrapper or a worksheet with
points. Tidewatch takes the opposite approach: students make a prediction,
change one variable, sail three trips, compare two real voyages, explain the
result to a partner, and then defend a choice in a situation they have never
seen. The AI character, Pixel, asks questions and explains words — it never
grades, never decides, and never sees student data leave the machine.

## Two editions

**Standard game** — offline, no account, no network, no camera, no recording.
Solo or crew voyages, free sailing, a storm run, and a cargo lab where you
replay your six loading decisions against sixty new days.

**Classroom edition** — offline packages for macOS, Windows, and Linux.
Students steer by voice through one shared microphone (or type, or let the
teacher type for them). Pixel speaks 342 pre-recorded English lines, each at
normal and slow speed, synthesized with Kokoro-82M. Speech recognition runs
locally. No student recording, transcript, or grade ever leaves the computer.

## The four islands

| Island | What students try |
|---|---|
| 01 Wind Gap | Say "Sky only," then "Both clues," and compare the records that remain |
| 02 Twin Beacons | Try ten nights, then a hundred, and watch the same forecast change |
| 03 Sun Shoal | Add a dark night, add a glow, and compare three logbooks |
| 04 Ice Reach | Find a way to repair a log with missing wind records |

One island is one lesson. The full voyage is a 44-stage story that resumes
across sessions.

## For teachers

- [Teaching with Pixel](docs/TEACHER.md) — how a lesson works, what to listen for
- [Classroom guide](docs/CLASSROOM.md) — setup, prompts, recovery
- [Quick start](docs/QUICKSTART.txt) — one page to hand to a colleague
- Printable seat cards, weather logs, and transfer questions ship in the
  teacher kit with the prebuilt classroom packages

## Privacy by design

- The standard game and offline classroom run with no account and no network.
- Pixel's voice is synthetic (Kokoro-82M, Apache-2.0). No real student was
  recorded; there is no voice cloning.
- Student speech is recognized locally and stays in the process. The model
  may suggest an experiment or an explanation — never text, grades, or data.
- An optional adult-only rehearsal mode can use the OpenAI Realtime API with
  your own key and explicit consent. It is separate from the classroom build
  and must never receive student audio or personal data.

## Run from source

Requires Godot 4.7.2.

```bash
git clone https://github.com/shicheng0810/tidewatch-atoll.git
cd tidewatch-atoll
godot --path game
```

Build and test instructions: [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).
Prebuilt classroom packages for macOS, Windows, and Linux will follow in a later release; v0.5.0 is source-only.

## Sound

Fifteen pitched music and effect tracks are tuned to A4 = 432 Hz. Waves,
rain, splashes, and thunder are noise/transient simulations. Every Pixel line
ships in normal and slow versions with natural intonation.

## License

MIT. Third-party licenses (Godot, fonts, Kokoro) are in [licenses/](licenses/).
