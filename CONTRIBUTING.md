# Contributing

Thank you for helping. Read [AGENTS.md](AGENTS.md) first. It holds the rules, for people and AI agents alike, and lists every `make` command.

## Making a change

1. You need Xcode 26, and Python 3 for `make dmg`. Run `make cert` once, so macOS keeps the permissions you give between builds.
2. Create a branch and make your change.
3. Run `make test`. It needs no network, models or permissions. CI runs it, `make app` and `make scan` on every pull request.
4. List your own name, email and account names in `scan-terms.local.txt`, one per line. Git ignores the file.
5. Run `make scan`, then open a pull request.

Commit with your GitHub noreply address. The scan refuses any other.

## The rules that matter most

- **No comments in code.** Choose names and structure that explain it. Reasons and decisions go in the pull request, not in the code. `make test` fails on a comment.
- **Settled decisions stay settled.** If one proves wrong, show the evidence in an issue or the pull request before changing it.
- **No duplicated, dead or leftover code.** Share one piece instead of copying it, and delete what your change leaves unused, including tests, settings and doc lines.
- **Every action passes through `SafetyGate`,** including instant commands. Changes that add a way around it won't be merged.
- **Nothing personal or secret.** Never commit recordings of a real person, API keys, signing files or anything that names you.

## Where things are

| Folder | What it holds |
|---|---|
| `Sources/Samantha` | The app's launcher, which starts `SamanthaApp` |
| `Sources/SamanthaApp` | The menu bar and its moving icon, the pill, Face to Face, setup, Settings and History |
| `Sources/SamanthaCore` | Commands, the safety gate, characters, called `Profile` in the code, and the rules for what she may do |
| `Sources/SamanthaSpeech` | Listening with Parakeet, speaking with Kokoro, the audio engine and which models to download |
| `Sources/samantha-voice` | The small helper her voice runs in |
| `Sources/SamanthaControl` | Reading the screen and clicking, typing and pressing keys in other apps |
| `Sources/SamanthaBrain` | The connections to Claude, DeepSeek, OpenAI and a model on the Mac, the test a model on the Mac passes first, and what she is told |
| `Sources/SamanthaSession` | The conversation: waking, interrupting, acting, history, notes and learning |
| `Sources/SamanthaRemote` | Remote's rules: pairing, signing in, visits, their messages, and what is sealed by the security chip |
| `Sources/SamanthaUpdate` | What a new version must prove before it may take her place, the exchange, and the way back |
| `Sources/samantha-remote` | The small sandboxed helper that holds the link to the device |
| `Sources/samantha-guard` | The small program that locks the Mac if she stops while a device uses it |
| `docs` | The website, and in `docs/remote` the page the device opens. The helper runs its `link.js` too |
| `Sources/SamanthaTesting` | The simulated Mac, the scenarios, and the hostile web pages and messages shared by the tests and the benchmarks |
| `Sources/samantha-bench` | The developer tool that measures her, described in [BENCHMARKS.md](BENCHMARKS.md) |
| `Sources/FixtureApp` | A small app that the end-to-end tests click and type in |
| `Tests` | The tests, by module. `SamanthaAppTests` also covers `SamanthaSpeech` |
| `Profiles` | Samantha, Jarvis and Alfred |
| `Support` | The app's property lists, entitlements and icon, the disk image layout, and the public half of the release certificate |
| `scripts` | Signing certificates for local builds and releases, the scan for secrets and personal details, the address of the device page, and tagging a release |

`make art` redraws the README pictures, the icon and the disk image background with the app's own code. It saves the pictures as WebP with `cwebp`, from `brew install webp`.

## How she works inside

- **Hearing.** Silero VAD, run with Core ML, notices speech, and Parakeet, run with FluidAudio, turns it into text, both on the Mac. She starts reading the screen as soon as you begin speaking, so it is ready when you stop.
- **Seeing.** She reads the window in front through macOS Accessibility: every button, field, tab and link, numbered, with its place on the screen. The full list stays on the Mac. At each step of a task the AI gets a picture of the screen, 1,568 pixels on its long side, or 1,920 for Claude, and less on a squarer display, and the control with the cursor. It looks up the numbers of other controls by name. Password managers and excluded apps are left out of both.
- **Thinking.** The AI gets the request, the screen, the conversation, her settings and where you are, and answers with tool calls: find, read, press, type, select, slide, scroll, drag, open, use a menu, arrange a window, write to another app, point, look back in history, learn, set a goal, or ignore talk meant for someone else. The instructions and tools come first in every request, so the providers can cache them and each step costs less.
- **Acting.** Every action, including instant commands, passes `SafetyGate` before it happens. Clicks and keys reach the app through macOS, as if you made them. Her own input is marked, so she can tell it from yours. When a step needs a yes, `Question` knows the plain answers at once. For any other wording the AI gets a small separate question, `HeardAnswer`, and `StepTarget` compares what you named with the step itself.
- **Waiting.** After a step she watches the window until it has changed and settled, for up to 10 seconds, before the next one. In a browser its own buttons show her that a page is still coming: Reload has another name or look until then. The AI is told when nothing changed, or when something is still loading.
- **Showing.** Every state has a shape, drawn twice: for the pill in `Band` and `Ribbon`, and for the size of a menu bar icon in `MenuBarIcon`. A new state needs both. The icon is what people see from the start, and `Pill.mustShow` decides what drops out of it. The pill shows everything, once **Menu bar only** is turned off.
- **Face to Face.** `FaceKeeper` decides when she comes up and which window shows. `FaceToFace` draws her background and puts each window back. Every look at a window runs off the main thread, so her line and the fades never wait for an app.
- **Speaking.** Kokoro speaks each sentence as soon as the AI writes it, in a separate helper process, `samantha-voice`, so a problem with the voice can't take the app down. If the helper stops, the app starts it again. A sentence that fails before it is heard gets a second try, and then she shows the error.
- **Remote.** The device's page and the helper find each other through public trackers, with offers sealed by a key only they have, then talk over a direct WebRTC link. When a Wi-Fi blocks it, the helper opens a TCP port for that one device: `SideDoor` decides who may use it, what it carries and when it closes. `Visits` decides everything the Mac answers: who may sign in, what a device may ask and when a visit ends. A request from the device passes `SafetyGate` like any other, marked as from the device. While a device uses the Mac, `Cover` hides the screens and `InputMonitor` holds back the keyboard and mouse. The Mac accepts devices from one page only, whose address `scripts/page.sh` gives the app when it is built. A fork gets the address of its own GitHub Pages, so publish its `docs` folder there.
- **Files.** The speech models are pinned by commit and checked by SHA-256 as they download, into `~/Library/Application Support/Samantha/Models`. History, notes, what she learned and your own profiles live beside them in `~/Library/Application Support/Samantha`. Core ML keeps compiled models in `~/Library/Caches`, under the app's bundle identifier and the helper's name. **Delete my data** removes all of it.
