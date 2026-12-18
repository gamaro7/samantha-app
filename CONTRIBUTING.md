# Contributing

Thank you for helping. Read [AGENTS.md](AGENTS.md) and [docs/PLAN.md](docs/PLAN.md) first. They hold the rules and the design, for people and AI agents alike, and [docs/PROGRESS.md](docs/PROGRESS.md) says where the work stands.

## Making a change

1. Create a branch and make your change.
2. Run `make test`. It needs no network, models or permissions.
3. List your own name, email and account names in `scan-terms.local.txt`, one per line. Git ignores the file.
4. Run `make scan`, then open a pull request.

Commit with your GitHub noreply address. The scan refuses any other.

## The rules that matter most

- **No comments in code.** Choose names and structure that explain it, and put the reasons in the pull request. `make test` fails on a comment.
- **No duplicated, dead or leftover code.** Share one piece instead of copying it, and delete what your change leaves unused, including tests, settings and doc lines.
- **Every action passes through `SafetyGate`.** Changes that add a way around it won't be merged.
- **Nothing personal or secret.** Never commit recordings of a real person, API keys, signing files or anything that names you.

## Where things are

| Folder | What it holds |
|---|---|
| `Sources/SamanthaCore` | Commands, the safety gate, profiles and the rules for what she may do |
| `Sources/SamanthaSpeech` | Listening with Parakeet, speaking with Kokoro, and the audio engine |
| `Sources/samantha-voice` | The small helper her voice runs in, so the app keeps going if it stops |
| `Sources/SamanthaControl` | Reading the screen and clicking, typing and pressing keys in other apps |
| `Sources/SamanthaBrain` | The connections to Claude, DeepSeek and OpenAI, and what she is told |
| `Sources/SamanthaSession` | The conversation: waking, interrupting, acting, history and memory |
| `Sources/SamanthaApp` | The menu bar, the pill, setup, Settings and History |
| `Sources/samantha-bench` | The developer tool that measures her, described in [BENCHMARKS.md](BENCHMARKS.md) |
| `Sources/SamanthaTesting` | Hostile web pages and messages shared by the tests and the benchmarks |
| `Sources/FixtureApp` | A small app that the end-to-end tests click and type in |
| `Profiles` | Samantha, Jarvis and Alfred |
