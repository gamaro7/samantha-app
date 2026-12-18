# Contributing

Thank you for helping. Read [AGENTS.md](AGENTS.md) and [docs/PLAN.md](docs/PLAN.md) first. They hold the rules and the design, for people and AI agents alike, and [docs/PROGRESS.md](docs/PROGRESS.md) says where the work stands. AGENTS.md also lists every `make` command.

## Making a change

1. You need Xcode 26, and Python 3 for `make dmg`. Run `make cert` once, so macOS keeps the permissions you give between builds.
2. Create a branch and make your change.
3. Run `make test`. It needs no network, models or permissions. CI runs it, `make app` and `make scan` on every pull request.
4. List your own name, email and account names in `scan-terms.local.txt`, one per line. Git ignores the file.
5. Run `make scan`, then open a pull request.

Commit with your GitHub noreply address. The scan refuses any other.

## The rules that matter most

- **No comments in code.** Choose names and structure that explain it. Reasons and decisions go in [docs/PROGRESS.md](docs/PROGRESS.md) and the plan, not only in the pull request. `make test` fails on a comment.
- **The plan's decisions are settled.** If one proves wrong, show the evidence in an issue or the pull request before changing it.
- **No duplicated, dead or leftover code.** Share one piece instead of copying it, and delete what your change leaves unused, including tests, settings and doc lines.
- **Every action passes through `SafetyGate`,** including instant commands. Changes that add a way around it won't be merged.
- **Nothing personal or secret.** Never commit recordings of a real person, API keys, signing files or anything that names you.

## Where things are

| Folder | What it holds |
|---|---|
| `Sources/Samantha` | The app's launcher, which starts `SamanthaApp` |
| `Sources/SamanthaApp` | The menu bar, the pill, setup, Settings and History |
| `Sources/SamanthaCore` | Commands, the safety gate, profiles and the rules for what she may do |
| `Sources/SamanthaSpeech` | Listening with Parakeet, speaking with Kokoro, the audio engine and the model downloads |
| `Sources/samantha-voice` | The small helper her voice runs in |
| `Sources/SamanthaControl` | Reading the screen and clicking, typing and pressing keys in other apps |
| `Sources/SamanthaBrain` | The connections to Claude, DeepSeek and OpenAI, and what she is told |
| `Sources/SamanthaSession` | The conversation: waking, interrupting, acting, history, notes and learning |
| `Sources/SamanthaTesting` | The simulated Mac, the scenarios, and the hostile web pages and messages shared by the tests and the benchmarks |
| `Sources/samantha-bench` | The developer tool that measures her, described in [BENCHMARKS.md](BENCHMARKS.md) |
| `Sources/FixtureApp` | A small app that the end-to-end tests click and type in |
| `Tests` | The tests, one target for each module they cover |
| `Profiles` | Samantha, Jarvis and Alfred |
| `Support` | The app's property lists, entitlements and icon, the disk image layout, and the public half of the release certificate |
| `scripts` | Signing certificates for local builds and releases, and the scan for secrets and personal details |

`make art` redraws the README pictures, the icon and the disk image background with the app's own code.

## How she works inside

- **Hearing.** Silero VAD, run with Core ML, notices speech, and Parakeet, run with FluidAudio, turns it into text, both on the Mac. She starts reading the screen as soon as you begin speaking, so it is ready when you stop.
- **Seeing.** She reads the window in front through macOS Accessibility: every button, field, tab and link, numbered, with its place on the screen. During a task a picture of the screen goes with it at each step, 1,600 pixels on its long side, or 1,920 for Claude, so the AI can find what has no name. Password managers and excluded apps are left out of both.
- **Thinking.** The AI gets the request, the screen and the conversation, and answers with tool calls: press, type, select, scroll, drag, open, write to another app, point, look back in history, learn. The instructions and tools come first in every request, so the providers can cache them and each step costs less.
- **Acting.** Every action, including instant commands, passes `SafetyGate` before it happens. Clicks and keys reach the app through macOS, as if you made them. Her own input is marked, so she can tell it from yours.
- **Speaking.** Kokoro speaks each sentence as soon as the AI writes it, in a separate helper process, `samantha-voice`, so a problem with the voice can't take the app down. If the helper stops, the app starts it again and the Mac's own voice fills in.
- **Files.** The speech models are pinned by commit and checked by SHA-256 as they download, into `~/Library/Application Support/Samantha/Models`. History, notes, what she learned and your own profiles live beside them in `~/Library/Application Support/Samantha`. Core ML keeps compiled models in `~/Library/Caches`, under the app's and the helper's names. **Delete my data** removes all of it.
