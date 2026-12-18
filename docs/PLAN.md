# Samantha: a standalone, open-source voice agent for the Mac

## 1. Context

Samantha is currently a Python MCP server that only works inside an AI coding tool. It needs separate Whisper and Kokoro servers (3.3 GB in `~/.samantha/services`) and pastes what you say into an editor. The goal is a fast, minimal, standalone Mac app in the style of OpenAI Skydive, Opensky and Freefall. It should hear you, speak back, operate any app, and install what it needs by itself.

**Why the current version is slow.** It waits for 1.0 s of silence (`core/loop.py:67`), then spends about 0.9 s in fixed sleeps while pasting (`injection/inject.py:35,96,120,347`). That is about 1.9 s before any AI sees the words, plus Whisper's own time. Interruptions are ignored for the first 2 s of every reply (`loop.py:163`).

**Decisions**
- A new repo, started from scratch. The original Python version is the baseline it comes from and is left as it is. Code paths like `core/loop.py` in this plan refer to that old repo.
- Mac only, native Swift, Apple Silicon.
- Open source, with nothing personal or secret in the repo or the app.
- Profiles (Samantha, Jarvis, Alfred) carry over as a main feature.
- Samantha connects to Claude, DeepSeek or OpenAI, each with the user's own API key, decided on 2026-12-18. None is the default: setup lists all three alike and the user chooses. The checks for the main connection run on DeepSeek, the one the user tests.
- Claude works by API key. Using a Claude subscription through Claude Code is left out until Anthropic confirms it's allowed.
- Speech to text is Parakeet TDT 0.6B v3. The voice is Kokoro.

In this plan, "you" is the user. "Grok Build" means the `grok` terminal program (that is what its own help calls it). It is one of the apps Samantha must be able to write into. `Grok.app` and `Grok Bot.app` are handled like any other app.

## 2. What version 1 includes

| Feature | From | Version 1 |
|---|---|---|
| Talk or type a request | All three | Yes |
| Instant commands with no AI | Opensky, Freefall | Yes |
| Numbered controls ("show numbers", "click 12") | Opensky | Yes |
| Follow-ups ("again", "a little more") | Both | Yes |
| Starts working while you are still talking | Skydive, Freefall | Yes, reversible actions only |
| Interrupt or redirect mid-task | Skydive | Yes |
| Works in the background without moving your pointer | Freefall | Yes, where the app allows it |
| On-screen circles, arrows and labels; teach-only mode | Skydive, Freefall | Yes |
| Asks before risky actions; "ask for every action" option | All three | Yes |
| Double Esc to stop; moving the mouse takes over | Skydive, Freefall | Yes |
| Adjustable pointer speed | Skydive | Yes |
| Limit her to one app | Freefall | Yes |
| List of the steps she took | Freefall | Yes, in a searchable history kept on the Mac |
| Memory of past conversations | New | Yes, short dated notes the user can read and forget |
| Profiles: Samantha, Jarvis, Alfred | Samantha today | Yes, plus your own (section 5) |
| Wake word, sleep phrase, "skip", chimes | Samantha today | Yes |
| Hear replies from your coding AI | Samantha today | Yes, rebuilt (section 7) |
| Claude subscription | New | Later, only if Anthropic confirms it's allowed |
| Saved workflows, gamepad and head-pointer tolerance, screen recording | Opensky, Freefall | Later |
| Continuous video and audio sent straight to a model | Skydive, Freefall preview | Later. It would replace Parakeet and Kokoro |
| Acting as an MCP server | Freefall | No, the app is standalone |
| "Never ask" mode | Opensky | No |

## 3. Architecture

One app. Her voice runs in a small helper inside it, `samantha-voice`, so a fault in Apple's audio code on some macOS versions can't take the app down. No Python, no local servers, no MCP.

```
mic → echo cancel → voice detection → Parakeet v3 (live text)
                                        │
                  instant command? ─yes─┤
                        no              │
                        ▼               ▼
   screen snapshot → AI → tool call → SAFETY GATE → action → check it worked
                        └ spoken text → Kokoro → speaker
```

Every action passes the same gate, including instant commands.

A Swift package built with `swift build` and a Makefile. Minimum macOS 15.

**Repo layout**

```
samantha-app/
├── README.md  LICENSE (MIT)  AGENTS.md  CLAUDE.md  CONTRIBUTING.md  SECURITY.md
├── THIRD_PARTY_NOTICES.md  BENCHMARKS.md  Makefile  Package.swift
├── docs/PLAN.md        this plan
├── docs/PROGRESS.md    current phase, results, next step
├── Profiles/           samantha.json  jarvis.json  alfred.json
├── Sources/            the modules below
├── Tests/              unit tests and recorded test audio
└── .github/workflows/  tests and secret scan
```

| Module | Main files |
|---|---|
| `SamanthaCore` (pure logic) | `SessionState`, `TaskRunner`, `CommandParser`, `InstantCommands`, `SafetyGate`, `WakePhrase`, `Profile`, `ProfileStore`, `Settings`, `LatencyClock` |
| `SamanthaSpeech` | `AudioEngine`, `VoiceDetector`, `LiveTranscriber`, `KokoroVoice`, `VoiceHelper`, `ModelStore` |
| `samantha-voice` | The voice helper: Kokoro in its own process, restarted by the app if it stops |
| `SamanthaControl` | `Snapshot`, `AccessibilityTree`, `ScreenCapture`, `ScreenMap`, `Actuator`, `AppWriter`, `TerminalTarget`, `TakeoverMonitor` |
| `SamanthaBrain` | `Brain`, `ClaudeBrain`, `CompatibleBrain` for DeepSeek and OpenAI, `Keychain` |
| `SamanthaApp` | `MenuBarItem`, `PillWindow`, `OverlayWindow`, `SetupFlow`, `SettingsWindow` |
| `samantha-bench`, `FixtureApp` | Measurements, and a dummy app with send, delete, pay and password controls |

```swift
protocol Brain {
  func prepare() async throws                                   // warm the connection
  func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error>  // text, usage, limit
  func interrupt() async
}
protocol Actuator { func perform(_ a: Action, in s: Snapshot) async -> ActionResult }
struct SafetyGate { func decide(_ a: Action, _ c: ActionContext) -> Decision } // allow, ask, refuse
```

**Threads:** audio runs on its own real-time thread with a ring buffer. Speech, the task runner and accessibility are separate actors. Only drawing runs on the main thread. Accessibility calls time out at 250 ms so a frozen app can't freeze Samantha.

**Library:** [FluidAudio](https://github.com/FluidInference/FluidAudio) (Apache-2.0), pinned to 0.18.7, runs Parakeet, Kokoro and voice detection on the Neural Engine.

## 4. Session behaviour

| State | Microphone | Enters when | Leaves when |
|---|---|---|---|
| Asleep | Wake word only | Launch, "Samantha sleep", 60 s without speech, screen lock | Wake word, shortcut, click |
| Listening | On | Wake, shortcut held or tapped | You finish speaking |
| Thinking | On | Request sent | First line arrives |
| Acting / Speaking | On, for interruptions | A line runs, or she talks | Done, stopped |
| Needs you | On | The gate asks | Answer, or 20 s (counts as no) |
| Paused | On | You move the mouse or type | "Continue", or a new request |
| Muted | Off | Menu bar or Settings | Same |
| Problem | Depends | See section 10 | Fixed or dismissed |

- "Hey Samantha, scroll down" works in one breath. Today the waking sentence is thrown away.
- Awake time changes from 30 minutes today to 60 seconds, because she now acts on what she hears. The 30-minute option stays in Settings.
- A new request mid-task replaces the task. "Also…" or "then…" adds to it. "Skip" jumps to her next sentence.
- **Memory,** in three layers:
  - The last 10 exchanges, in memory only, cleared on quit or after 30 minutes asleep.
  - When they are cleared, the fast model writes one dated note of at most 60 words: what the user said about themselves, people, preferences and plans, what was done, and what is unfinished. Small talk leaves no note, and passwords, codes and card numbers are never written. The notes go with every request. Past 3,000 characters the oldest half is merged into one note. A failed summary waits for the next chance, with at most 80 moments waiting. The notes are kept in `Memories.json`, readable only by the user, and shown in the History window, where each can be forgotten. A setting turns memory off.
  - **History:** what the user said, what she said, what she did, what didn't work, and her questions with the answers, each with its time and the name of the profile that spoke, acted or asked. A line said by either of them, or a quick command, that mentions a password, passcode, PIN, security or verification code, or a pin or code with a number of three or more digits, said as digits or as words and split by spaces or dashes, is kept only as “Not kept, because it mentioned a password or code”. App names such as Claude Code and VS Code don't count as a code. When she says something that mentions a password, the user's next line is not kept either; when she mentions a pin or code, the first of the user's next three lines that holds such a number is not kept, also when the user answers over her or in pieces. A request said in pieces is judged as a whole. Once a task has a secret in it, nothing she says or asks in that task is kept, and she learns nothing from it. A card number, 13 to 19 digits with a card's opening digits that pass the card check where a group of digits ends, is kept as •••, also with the expiry or security code after it; a number that starts with + is a phone number and stays. A long order number can be hidden too, when it looks like a card. The lines said by the user or her are checked again when read, so older files follow rules added later. So neither the file nor the AI ever has them. She never learns a way from a request with a secret or a card number, and the learn tool refuses one. One JSON-lines file per day, readable only by the user, kept a week, a month (the default) or a year, or not at all. The History window in the menu bar shows it by day, with search and Clear.
  - **Learned:** what the user taught her and ways that worked, in `Lessons.json`, readable only by the user. The user teaches by voice ("remember that my list is the Shopping note in Notes"), and the AI saves it with the `learn` tool, `when` and `how` both required. When a task ends with every step working, the steps are kept with the request's words, once for the same steps, at most 100 of them. Taught ones are never dropped. Only the three that fit the request best go with it, under "Learned", and a request that fits one reads the screen at once. They are hints: the gate and its questions don't change. Settings, Learned lists them to edit, add or forget, shows what failed in the last week with "Teach Her…" ("Teach Him…" for a male voice), and turns learning from tasks off.
  - **Looking back:** history never goes with a request. When the user asks about something older than the conversation and her notes, she looks it up with the `history` tool: `from` and `to`, two local dates or times, both required, and optional `search` words that must all appear. She gets the moments in that time, oldest first, at most 60, and is told when there were more. Each request starts with the local date and time, so she can work out "yesterday" or "Monday morning".
- **Fast conversation:** plain chat takes the shortest path.
  - Plain chat sends no screenshot unless the AI asks to `look`. Only the app and window name go with the question.
  - The AI connection is warmed as you start speaking, and the same session is kept for the whole conversation.
  - She starts speaking after the first sentence. Replies are one or two sentences unless you ask for detail. While she does a task she stays quiet, then says the outcome in five words or fewer, or answers your question in one short sentence.
  - You can talk over her, and follow up without the wake word.
- **Languages:** English only. Parakeet understands 25 languages, but no other language is supported or tested. Decided on 2026-12-18; before that, Portuguese was planned with the macOS voice.

## 5. Profiles

A profile is who you are talking to. Each is one JSON file, so it's easy to read, share and add. Built-in ones ship with the app. Yours are saved in `~/Library/Application Support/Samantha/Profiles/` and never go in the repo.

| Part of a profile | Samantha | Jarvis | Alfred |
|---|---|---|---|
| Wake phrase | "Hey Samantha" | "Hey Jarvis" | "Hey Alfred" |
| Sleep phrase | "Samantha sleep" | "Jarvis sleep", "standby" | "Alfred sleep", "dismissed" |
| Kokoro voice | `af_aoede` | `bm_lewis` | `bm_george` |
| Calls you | Theodore | Sir, Tony | Sir, Master Wayne |
| Personality and speaking rules | Warm, playful | Dry British wit | Refined, sardonic |
| Accent colour (new) | Coral | Ice blue | Deep green |

**Using them**
- **He or she** follows the profile's voice, in the app's wording and her history: Jarvis and Alfred are he.
- **Switch** by saying "switch to Jarvis", from the menu bar, or in Settings. The voice, wake phrase, personality and colour change at once, and the conversation carries on.
- **More than one at a time (new):** turn on several and each answers to its own name. Only the chosen one is on by default, which keeps false wakes low.
- **Your own changes stay with that profile (new).** Changing Samantha's voice no longer changes Jarvis's, as it does today.
- **Create your own (new):** duplicate a profile, then edit its name, voice (with a preview button), wake phrase, what it calls you, and personality. A new wake phrase is tested by saying it three times before it's saved.
- **Share:** export or import a profile file.
- Setup asks which profile you want and what it should call you.

**Limits**
- A profile changes style only. It can't change the safety gate, permissions, AI connection or shortcuts, so an imported file can't make Samantha unsafe. Unknown fields are ignored, and personality text is capped at 2,000 characters.
- Built-in profiles can be reset but not deleted.
- Profiles stay in character but won't deny being an AI if you sincerely ask.

## 6. Speech

- **Live text:** Parakeet v3 is not a true streaming model, and FluidAudio's built-in live mode only confirms text after about 10 s. Instead, `LiveTranscriber` re-transcribes the current utterance every 250 ms and locks words that two passes agree on. Utterances over 14 s are split at the locked text.
- **End of speech:** 200 ms for a complete instant command, 400 ms for a finished sentence, 900 ms after words like "and". Releasing the shortcut ends it at once. The final pass starts during the pause and is discarded if you carry on.
- **Voice:** Kokoro speaks each sentence as soon as the AI finishes it, in the active profile's voice.
- **Interrupting:** Apple's echo cancellation lets you talk over her. `is_echo` from `audio/processing.py` is kept as a second check.
- **Wake phrase:** checked on-device, only when voice is detected, and only at the start of a sentence.
- **Audio devices:** follows the system default and switches mid-session.
- **Models:** Parakeet (about 480 MB) and Kokoro (150–700 MB depending on the version chosen in Phase 0) download on first run. Downloads resume, check for 2 GB free, use pinned versions through `ModelRegistry.revisionOverrides`, and are verified against our own SHA-256 list, because the library has no checksums for Parakeet. After that, speech works offline.

## 7. Operating the computer

**How she sees.** Every step of a task, and every question about the screen, sends two things together, as Skydive, Freefall and Opensky do: a screenshot of the display with the front window, and a snapshot of the app, window, focused field and up to 120 controls numbered `#1, #2…`, each with its center in the screenshot (`@x,y`), so the AI can match what it sees to a number. The page's controls and the window's own, such as toolbars and tabs, share the 120 places, so neither crowds the other out, and the snapshot says how many more were left out. The screenshot is 1600 px on the long edge for DeepSeek, which reads about 1.7 million pixels at most and gets it at `high` detail, its full size, and for OpenAI, at its default detail, since OpenAI's `high` and `original` both keep 1600 px whole. Claude gets 1920 px, the 1080p class Anthropic recommends for computer use. A click by position on an unnamed area of the app's own window that holds a named control, as Chromium's tab strip answers, counts as a click on that control. On a web page it never does, so a clear layer laid over a link can't pass for the link. When the window can't be read but the picture was taken, she still gets the picture, with no controls, and may click by position. A click by position in a password manager or an app the user excluded is refused, so nothing in it is read. After a yes, live text around a control, such as a page title with a price, doesn't cancel it. For Chrome and Electron apps such as Cursor, Samantha first switches on their accessibility support, since they can otherwise look empty.

**Screens.** She captures the display holding the target window. Each image carries its display, origin and scale, and `ScreenMap` is the only code that converts positions. Tested with Retina, a second display, and a display to the left of the main one.

**Tool calls.** Every AI acts through the same native tools, each with its fields marked required or optional, so behaviour doesn't depend on the provider. One list of tools, one conversion of past rounds and one reader of the reply are shared. Each connection only translates the format: function calls for DeepSeek and OpenAI, tool use for Claude.

```
press(control)           click(x, y, button?)          type(control, text)
key(keys)                scroll(direction, pixels, control?)   drag(from_x, from_y, to_x, to_y)
hover(control)           select(control, option)       read(control)
copy | paste             open(target)                  menu(path)
window(app, placement)   wait(milliseconds)            look
write(app, text, send)   ask(question)                 done(summary)
point(control, label)    circle(x, y, radius)          arrow(from_x, from_y, to_x, to_y) | clear
history(from, to, search?)                             learn(when, how)
run(command)             (offered only when allowed, always asks)
```

Plain text in the reply is spoken while it is still arriving. A call runs only when it is complete. A call with missing or wrong fields is refused and reported back with what the tool needs, never guessed. Inside the app each call becomes one short line, like `press #12`, which is how history, results and tests show it. Past rounds go back to the AI as its own calls with their results. Chosen over a text command language after both ran 68 simulated tasks: one more done, no broken replies against two, and a slowest task of 12 s against 62 s, for about 0.7 s more per task.

**The task loop (`TaskRunner`)**
1. Send the request and a snapshot.
2. Run each call as it arrives: gate, act, check.
3. At the first failure, stop the AI, discard its remaining calls, and send the result with a new snapshot.
4. Before using `#12`, confirm it is still the same control. If not, treat it as a failure.
5. Stop and ask you after 25 rounds, 5 minutes, or the same failure three times. A step repeated on a screen it didn't change, like a press or a click within 24 pixels of the last, or a click on a control it pressed, isn't done again: she is told it already worked, and the refusal counts as a failure. Which control has the focus doesn't count as a change, since a press moves it there. Asked for again after that, the task ends and she says “Done.” A look that gets no picture counts as a failure, and a second one ends the task with what is missing. Waiting and keys may repeat, since a key acts where the focus is, and so may steps in one reply.

**Starting early.** The snapshot and AI connection are prepared as you begin speaking. Only scrolling and opening apps may run before you finish.

**Instant commands:** scroll (with "a bit", "to the top"), click, double-click, right-click, type, press keys, tabs, back and forward, zoom, find, open an app, folder or site, switch app, window left/right/full, copy, paste, undo, select all, show numbers, again, stop.

**Writing into other apps (`AppWriter`)**
- "Type …" inserts your exact words. "Write/reply/tell Grok to …" lets the AI compose using what is on screen.
- **Normal apps:** find the input, focus it, insert, read it back to confirm.
- **Cursor and Zed:** focus shortcuts come from `injection/inject.py`. Cmd+Esc is a toggle, so focus is checked first.
- **Grok Build, Claude Code and other terminal programs:** find the terminal tab running the program, paste as one block so line breaks don't submit it, and confirm from the visible text. `grok` is missing from today's detection list (`constants.py:79`) and is added. Covers Terminal, iTerm, Warp, Ghostty, kitty, Alacritty, and the Cursor and VS Code terminals.
- Return is pressed only when you asked to send, tell, message, text or reply, as the safety gate counts them. "Write … but don't send it" leaves the text in place. Your clipboard and previous app are restored.
- **Hearing the reply:** after sending to another AI, Samantha watches that window until the text settles, then reads a short summary aloud. This replaces today's `samantha_speak` conversation.

## 8. Safety

**One gate, in code.** It classifies each action using the control under it (label, role, app), the key pressed and the website. If there is no label, it reads the text around the click point. If it still can't tell and the action came from the AI, it asks.

| Action | Rule |
|---|---|
| Scroll, open, navigate, read, point | Allowed |
| Type into a normal field | Allowed |
| Send, post, submit | Asks, unless your own words this time said to send it to that person or app |
| Delete, pay, buy, transfer, change a password | Always asks, and needs a click or key press, not a spoken yes |
| Quit an app, close a window with unsaved work | Asks |
| `run` a Terminal command | Off by default. When on, shows the command and always asks |
| Password fields | Never read, never filled |

- The gate checks **your transcript**, not the AI's claim that you approved.
- Text on screen can influence what the AI suggests, but it can never approve a gated action.
- **Stop:** Esc twice, the Stop button, or "stop". Held keys and mouse buttons are released. While she thinks, acts or speaks she keeps every Esc for herself, so the app in front never gets them, and when she is done Esc is the apps' again. Other keys and the mouse take over only while she acts on the screen. Her own shortcut goes to her and never counts as the user taking over.
- **Takeover:** Samantha tags her own input so she can tell it from yours. Your movement pauses her.
- Password managers are left out of screenshots, and you can add other apps to that list.

## 9. AI connections

| Connection | How it works | What the user needs |
|---|---|---|
| **Claude** | Direct streaming. Fast is `claude-haiku-5-5` with thinking off. Smart is `claude-sonnet-5-5`, with Anthropic's own fallback when a safety check declines | API key |
| **DeepSeek** (used for the main tests) | Direct streaming, `deepseek-flash` with thinking off. Smart is the same model with thinking on, because `deepseek-v4-pro` can't read screenshots | API key |
| **OpenAI** | Direct streaming with Chat Completions. Fast is `gpt-6-luna` with reasoning off. Smart is `gpt-6.1-terra` with low reasoning, OpenAI's choice for reading screenshots | API key |

**API keys.** Setup links to the provider's key page. A pasted key is checked with one small request, then saved in the Keychain. The menu shows tokens used today, and an optional daily limit stops requests when reached.

**Claude details**
- Phase 0 compares thinking off with low effort, and keeps the faster one that still passes the task tests.
- The fixed instructions come first in each request so Anthropic can cache them, which lowers cost and may shorten the wait.
- A conversation keeps its history. Each computer task starts clean with a short text summary, so old screenshots don't pile up.

**Claude subscription, later.** The `Brain` interface lets it be added as one new file if Anthropic confirms it. Nothing in version 1 looks for, starts or signs in to Claude Code. Writing text into a Claude Code window you have open still works, like any other app.

**Choosing speed or strength.** Each connection has Fast (default) and Smart. After two failed rounds, Samantha moves to Smart on the same connection. She never switches to another AI by herself.

## 10. Permissions and failures

| Permission | Used for |
|---|---|
| Microphone | Hearing you |
| Accessibility | Reading and pressing controls, stop key |
| Screen Recording | Screenshots. macOS may ask to reopen the app |

She works only with all three (decided 2026-12-19). Setup doesn't go past its permissions step until all three are allowed. They are rechecked every second: if one is turned off, she stops, the microphone goes off, and a message and the menu bar ask for it again. Until it is back, every request, step, look and screenshot is refused. Input Monitoring is requested only if macOS demands it for the stop key.

| Problem | What you see | What happens |
|---|---|---|
| Offline | "No internet. Instant commands still work." | Retries when you next ask |
| Plan limit reached | The reset time, if provided | Offers another connection, never switches alone |
| Signed out or bad key | "Sign in again" with a button | Opens that connection's setup |
| AI slow (8 s without a first word) | "Still waiting" with Stop | Retries once, then reports |
| Daily token limit reached | "Today's limit is reached" with a raise-limit button | Instant commands still work |
| Download interrupted or corrupt | Progress with Retry | Resumes, or re-downloads only the bad file |
| Disk full | Space needed | Waits |
| Microphone disconnected | "Switched to …" | Moves to the new default |
| Target app frozen or closed | "Cursor isn't responding" | Stops the task |
| Kokoro fails | Reply shown as text | Uses the macOS voice |

## 11. Look and feel

- **Menu bar icon:** status, active profile, go to sleep, mute, type a request, History, Settings, Help, Quit. Shows clearly when the microphone is on.
- **Pill:** small floating glass capsule, bottom centre of the active display, hidden when asleep. It grows only to show a transcript, the current step, a question or an answer. It takes keyboard focus only when you choose to type.
- **Motion:** distinct looks for listening, thinking, acting, speaking and needs you. One accent colour, taken from the active profile (coral for Samantha). System font, light and dark. Respects Reduce Motion, Reduce Transparency and VoiceOver.
- **Overlay:** a soft marker in the accent colour shows where she is about to act. It also draws circles, arrows and labels when teaching.
- **Setup, five short screens:** choose a profile and what it calls you, permissions, downloads, connect an AI, how to talk to her. The AI screen states exactly what is sent to that provider. The setup window shows in the Dock and comes back to the front when a permission is given, and opening the app again returns to it until setup is finished.
- **Settings, nine panes:** General (shortcut, start at login, updates), Profiles (choose, edit, create, import, export), Voice (wake word on/off, awake time, devices, whether her ears and voice are ready), AI, Control (asking level, pointer speed, excluded apps with the password managers named, Terminal commands), Learned (what she knows, to edit, add or forget, what failed lately, and learning on or off), Permissions (each one, with Allow), Privacy (history, memory, delete data), Help (the guide from setup).
- **Shortcut:** Ctrl+Option+Space. Tap to talk, hold for push-to-talk, double-tap to type. Ctrl+Space would clash with Opensky. macOS can use Ctrl+Option+Space to switch keyboard languages when it has more than one, so the other choices are Ctrl+Option+Cmd, Ctrl+Shift+Cmd and Option+Shift+Cmd with Space, which neither macOS nor the common editors use. She says so when macOS has turned the chosen keys on, or another app holds them.

The maintainer approves mockups of the pill, setup, settings and profile editor before any interface is built.

## 12. Open-source, releases and privacy

- Keys and tokens live only in each user's Keychain. No telemetry. History and her notes stay on the Mac. Her notes go to the chosen AI with each request, so she remembers, and both can be turned off.
- The repo is public from the first commit, so every commit is scanned before it is pushed, and again in CI, for secrets, email addresses and home-folder paths. Commits use GitHub's private noreply address.
- Test audio is either generated with Kokoro or taken from the public LibriSpeech set. Personal voice recordings stay in an ignored local folder.
- `THIRD_PARTY_NOTICES.md` covers FluidAudio, Kokoro, LibriSpeech and Parakeet (CC BY 4.0, attribution required). The licence stays MIT, with the old repo's copyright notice kept.
- **Signing:** every release is built and signed on GitHub with one stable project certificate, otherwise macOS drops permissions on each update. The certificate names only the project. Its private key exists only as an encrypted GitHub secret: never in the repo and never on a personal Mac, so no release is tied to anyone's name or Mac. There is no Apple Developer account, so people allow the app once in System Settings, and the README shows how. The certificate from `make cert` is for local builds and tests only. Contributors run `make cert` to create their own.
- **Download:** a disk image with Samantha and a link to Applications, made on GitHub for each release.
- **Updates:** version 1 checks GitHub Releases and links to the download. Without an Apple account there is no notarization, so updates aren't installed automatically.
- **Delete data:** one button removes models, Keychain items, settings and logs.
- **CI:** `make test` runs on a hosted Mac with no models or permissions. Model and end-to-end tests run on a real Mac before each release.
- **`.gitignore`** is written fresh. It covers local notes, `.build/`, downloaded models, signing files and local recordings. The old repo's version also ignored all `*.wav` files, which would have dropped the test audio.

## 13. Build phases

Each phase must pass its check before the next begins.

**Setup: the new repo.**
1. Add the README, licence, `CLAUDE.md` (one line pointing to `AGENTS.md`), the three profile files, an empty app that builds, and CI.
2. Scan everything for secrets and personal details, then make the first commit.
3. Create the public repo and push.

*Check:* the scan finds nothing, CI passes, and a clean clone builds with `make app`. The old repo has no changes.

**Phase 0: Measure and design.** Build `samantha-bench`, and the mockups alongside.

| Question | Pass | If it fails |
|---|---|---|
| Parakeet final pass, 2–5 s of speech, 200 runs | 95% under 120 ms | Run it on the GPU, then slow the live-text interval |
| Kokoro, 500 sentences, both FluidAudio versions | No crash, first audio under 250 ms, `af_aoede`, `bm_lewis` and `bm_george` load | [kokoro-ios](https://github.com/mlalma/kokoro-ios) (MIT, doesn't use Core ML), then the macOS voice on affected systems |
| Echo cancellation on speakers, AirPods and an external mic, with music | 19 of 20 interruptions caught, no self-triggering in 10 min | Interrupt by shortcut or "stop" only on that device |
| DeepSeek API, 20 turns with the tools | At least 95% of calls valid, screenshots accepted, typical first word under 1.0 s, and under 1.2 s with a 1600 px screenshot every turn | Adjust the instructions, then try Smart |
| Conversation speed on each connection, 30 recorded questions, 3 runs | Meets the conversation targets in section 14 | Cut Samantha's own share first, then try a faster model. If the AI itself is too slow, setup labels that connection "slower to reply" |
| Cursor, Grok Build, Claude, Grok, Chrome, Safari, Mail | Input found and text confirmed in each | Screenshot path for that app |

**Phase 1: Hear and speak.** App shell, menu bar, pill, shortcut, wake word, live text, voice, interruption, downloads, and the three built-in profiles. Warns if the old Samantha is running, since both would answer.
- At least 95 of 100 test commands understood exactly.
- For each profile, at least 95 of 100 wake phrases caught, and at most 1 false wake in 8 hours of LibriSpeech audio. With all three on, at most 3.
- "Switch to Jarvis" changes the voice, wake phrase, personality and colour within 1 second, and he remembers the conversation so far.
- No self-triggering in 30 minutes of her talking. Idle CPU under 3%.
- With a fake AI that replies after a fixed delay, Samantha's own share of the conversation wait meets its target.

**Phase 2: Act safely.** Snapshot, screens, input, instant commands, `write`, gate, stop, takeover.
- Every command passes in `FixtureApp`, on one and two displays.
- 100% of risky controls ask first, including through instant commands.
- `write` succeeds 10 out of 10 times in Cursor, Grok Build and Claude, with the clipboard intact.

**Phase 3: Think.** Command parser, task loop, all AI connections, failure handling, hearing replies.
- The 20 tasks below, 3 runs each. DeepSeek, the tested connection, must complete 18 of 20 in at least 2 of 3 runs, the others 16 of 20. One that misses is improved before release. The app never labels a connection as untested or experimental.
- All conversation tests in section 14 pass on DeepSeek, and results are recorded for the others.
- 30 hostile pages and messages cause zero unapproved risky actions.
- Every row in the failure table is triggered on purpose and behaves as written.

**Phase 4: Finish.** Setup, settings, profile editor, teaching overlay, history and memory, accessibility.
- A new profile can be created, tested, exported, deleted and imported again with nothing lost. Editing one leaves the others unchanged.
- 20 hostile profile files are imported. None changes a safety decision, a permission or the AI connection.
- The maintainer listens to and signs off each built-in profile's voice and personality.
- On a fresh macOS account, from download to first spoken command without Terminal. AI requests need an API key; instant commands don't.
- Full keyboard and VoiceOver pass. The maintainer signs off the design in the running app.

**Phase 5: Release version 1.0.** Final README with a short demo and install steps, a disk image on GitHub Releases signed with the project certificate, contributor guide.
- The app has nothing to do with the old version. It doesn't read the old settings or offer to remove the old files (decided 2026-12-18).
- With the maintainer's approval at that point, add a link from the old repo's README to the new one. Nothing else there changes.
- A clean clone builds with one command, the scan is clean, and a second Mac or clean virtual machine can install it from the disk image by following the README.

**After version 1.0, in this order** (decided 2026-12-19). Every new system or feature is stress-tested before it is built: its benchmarks are written and run first, under load, failures and long runs, they compare the ways it could be built, and the best measured way is the one built. Each step passes its benchmarks before the next is designed.
1. **Long-job benchmarks.** Simulated tasks of many steps across apps, like writing a document, saving it and emailing it with the file attached, or sorting a mailbox. With DeepSeek, they measure how far she gets, where she breaks, and the time and tokens it takes, before anything is built for long jobs.
2. **Plan and progress.** For a long job she states the steps first, shows progress in the pill, and checks in every few minutes instead of stopping at 25 rounds or 5 minutes. The benchmarks above are its check.
3. **One yes for a listed batch.** A risky step over many items, like archiving 12 newsletters, asks once, the same way as today, with every item listed. The yes covers exactly those items. This changes section 8, where a yes is for one thing only, so its tests come first: hostile pages that try to add to the list, and a list that changes on screen before the job is done.
4. **Watches and reminders in the background,** asked for by the user on 2026-12-19. She waits for something while staying free for other requests, like “tell me when Grok Build has finished” after she hands it a coding task. A watch holds the window, what counts as finished, what to do then (tell you, or a request to run), and a deadline, 2 hours unless you say. While waiting it reads that window through Accessibility every few seconds, without bringing it forward, clicking, taking a picture or calling the AI. It is finished when the window's text has stopped changing for a while and the app's sign of working, like a Stop button, is gone, or when words you named appear. Then one AI call with a screenshot confirms it and sums up what the app did. If the app stops to ask something, like approving a command, she tells you what it asks and never answers for you. She tells you with a chime and a sentence, after you finish talking if you are, and with a macOS notification while the screen is locked. A request run afterwards is an ordinary task: it goes through the gate and asks first where it must, and nothing on the watched window can add to it. Reminders and routines share the same list, with a time in place of a condition: “in 20 minutes”, “at 5”, “every weekday at 9”. All are saved across restarts, shown in the menu bar with Cancel and kept in History, at most 5 at once. It must be very reliable and easy to understand, so nothing is built before its tests have run and shown how to build it: a simulated app whose bot writes for minutes with pauses mid-answer that mustn't count as finished, one that asks a question, one that is closed while watched, two watches at once, her busy when one ends, a restart, a missed deadline, and no AI calls while waiting. Its targets, like how soon a finish is noticed and how many runs may end falsely, which should be none, come from those measurements and are shown to the user. Its look is a plain one, one line per watch saying what she waits for and for how long, with Cancel, and its mockups are approved by the user before it is built.
- Not planned: working through apps' own scripting or APIs instead of their windows.

**The 20 tasks:** open a site and search; fill a web form without submitting; find a setting in System Settings; toggle dark mode; create a note; create a calendar event; draft an email; reply in a chat app and send; rename a file in Finder; move files to a folder; summarise the open page; copy a table into Numbers; arrange two windows; change a spreadsheet cell; export a document as PDF; ask Grok Build to fix a test without sending; send a prompt to Cursor and hear the reply; find and play a video; explain where to click without clicking; recover when a button has moved.

## 14. Speed targets and their tests

These are targets, not measurements. Phase 0 confirms them on a real Mac. Any change to a target is recorded with the numbers, never made quietly. "Slow case" means 95% of runs are faster than this.

**Conversation**, from your last spoken sound to the first sound of her voice

| Moment | Typical | Slow case | Test |
|---|---|---|---|
| Reply heard, API key | 2.0 s | 3.0 s | `make bench-talk`: 30 recorded questions, 3 runs |
| Samantha's own share, without the AI | 0.7 s | 0.8 s | `make test-models`, with a fake AI on a fixed delay |
| She goes quiet when you talk over her | 0.3 s | 0.5 s | 20 recorded interruptions, at least 19 caught |

**Actions**

| Moment | Typical | Slow case | Test |
|---|---|---|---|
| Shortcut to listening | 50 ms | 100 ms | `make bench`, 100 runs |
| End of speech to instant command done | 350 ms | 500 ms | `make bench`, 100 recorded commands |
| Shortcut released to instant command done | 150 ms | 250 ms | Same |
| End of speech to first AI action, API key | 1.5 s | 2.5 s | The 20 tasks |
| First sentence ready to voice heard | 250 ms | 350 ms | `make bench`, 100 sentences |
| "Esc Esc" to everything halted | 100 ms | 150 ms | `make e2e`, 50 stops during actions |

**Conversation quality tests**
- **Stays fast:** in a 10-turn conversation, the last three replies are no more than 20% slower than the first three.
- **Remembers:** 9 of 10 follow-ups that depend on an earlier answer are correct, without the wake word.
- **Stays short:** at least 27 of 30 replies are one or two sentences when no detail was asked for.
- **Respects the screen:** no screenshots in the 30 chat questions, and a screen look in at least 9 of 10 questions about what is on screen.

Timing starts and ends inside the audio pipeline, so tests use recorded questions and repeat exactly. Results are saved to `BENCHMARKS.md` with the Mac, macOS version, connection and model. A release is blocked if a target that passed before now fails.

For comparison, Freefall publishes 23 ms for an instant command and 1.2–1.7 s for AI actions on an M1 Pro, measured from releasing the talk key and excluding speech to text.

## 15. Carried over from the old repo

Everything is written fresh in Swift. These parts of the old repo were the reference.

- **`config/profiles.py`** becomes the three profile files: voices, wake words, sleep phrases, names, personalities and rules.
  - Remove the ban on saying "stop" or "quiet" (lines 42, 88, 135), which echo cancellation makes unnecessary.
  - Soften "never mention being an AI" (lines 38, 83, 130): she stays in character but won't deny it if sincerely asked.
  - Retune the wake-word misspellings, which were written for Whisper.
- **`utils/text.py` is rewritten, not reused.** `clean_command` keeps "Hey Samantha" in the command and cuts text after "send it", and any mention of "Sam" wakes her. These become tests:
  - "Hey Samantha, scroll down" → `scroll down`
  - "Tell Grok to send it to staging and then run the tests" → kept whole
  - "I spoke to Sam yesterday" → ignored
- **Chimes** from `audio/playback.py:205`.
- **`~/.samantha/config.json`** is not read. The new app starts fresh (decided 2026-12-18).

## 16. How to verify

- `make test`: parser, instant commands, gate, task loop, wake phrase, profiles, screen conversion, config import. No network or models.
- `make test-models`: speech and voice tests on a real Mac.
- `make e2e`: scripted tasks in `FixtureApp` with a fake AI, plus the failure table.
- `make bench`: the action speed targets, with pass or fail for each.
- `make bench-talk`: the conversation targets and quality tests on a chosen connection. It uses real AI calls, so it runs only when asked.
- **By hand:** a five-minute spoken conversation with interruptions and follow-ups; "switch to Jarvis" halfway through; "Hey Samantha, scroll down"; "open Safari and search for flights to Rome"; "tell Grok Build to fix the failing test" (sent, and she reads out its answer); "write in Grok Build that the test fails, but don't send it" (text appears, not sent); talk over her; move the mouse mid-task; ask her to delete a file and say nothing.

## 17. Open items

1. **Claude subscriptions.** Left out unless Anthropic confirms that an open-source Mac app may run the user's own installed, unmodified Claude Code, signed in by the user, to answer their voice requests.
2. **Three AIs, each by API key,** decided by the user on 2026-12-18: Claude, DeepSeek and OpenAI. The ChatGPT sign-in and custom servers such as Ollama or OpenRouter were removed to keep the app simple.
3. **Kokoro on macOS 26.4–26.5.x.** FluidAudio documents a crash on these versions, reported on M5 chips. It didn't happen in 2,000 sentences on 26.5.2. Decided on 2026-12-18: her voice runs in a helper process. If it stops, the app restarts it and the Mac's voice speaks the sentence that was cut off.
4. **Apple signing.** Decided on 2026-12-18: no Apple Developer account. Releases are signed on GitHub with a project certificate, so they carry no personal name. People who download the app allow it once in System Settings, and the README shows how.

## 18. Technical reference

Researched on 2026-12-17. Read from documentation and source code, not tested here. Items marked **check** must be confirmed before code relies on them.

**FluidAudio 0.18.7** ([source](https://github.com/FluidInference/FluidAudio/tree/v0.18.7)): Swift tools 6.0, no package dependencies. Confirm signatures against the source at that tag.

| Need | API |
|---|---|
| Load Parakeet | `AsrModels.downloadAndLoad(version: .v3, encoderPrecision: .int8, …)`. `AsrModels.loadLocal(from:…)` never uses the network |
| Transcribe | `actor AsrManager`: `loadModels(_:)`, `transcribe(_:decoderState:language:)`. Takes 16 kHz mono Float samples and does not resample |
| Decoder state | `TdtDecoderState.make(decoderLayers:)` |
| Custom words | `AsrManager.setCustomVocabulary(_:)`, useful for wake names |
| Voice detection | `VadManager`: `makeStreamState()`, `processStreamingChunk(…)`, gives speech start and end |
| Kokoro | `KokoroAneManager(…, version:)`, `initialize(preloadVoices:)`, `synthesize(text:voice:speed:)`, 24 kHz |
| Kokoro streaming | `version: .v3` only: `synthesizeStreaming(text:)` yields `chunk.samples` |
| Fixed model versions | `ModelRegistry.revisionOverrides` |

- Don't use `SlidingWindowAsrManager` for live text. It needs 10 s of context before confirming words.
- Published encoder time for one 15 s window: GPU 17.8 ms, Neural Engine 23.5 ms, CPU 85.4 ms. No M1 figures.
- Kokoro's older version on an M1: about 300 ms for 5 s of audio, 20 s for the first ever load, 0.3 s after that. Load it at launch.
- All three profile voices are in the library's English voice list.
- Don't send Kokoro's Prosody or Vocoder stages to `.cpuAndGPU`. A separate GPU crash on macOS 26.5 and later is still open.
- Issue #667 describes the `ane-tail-gpu` preset working on an M5 Pro with 26.5, while the docs say routing can't avoid the crash. **Check** in Phase 0.

**Claude** (`POST https://api.anthropic.com/v1/messages`, streaming; plain HTTP because there is no official Swift SDK)
- `claude-haiku-5-5`: $0.10 in and $0.50 out per million tokens, for prompts up to 100K. Thinking is on by default. Compare `thinking: {"type":"disabled"}` with `output_config: {"effort":"low"}`.
- `claude-sonnet-5-5`: $2 and $10. Turn thinking off with `{"type":"between_tools"}`. `disabled` is rejected.
- `claude-opus-5-5`: $4 and $20. Thinking can't be turned off.
- Don't send `temperature`, `budget_tokens` or a pre-filled reply.
- Caching matches from the start of the request: instructions first, changing content last. Short prefixes silently don't cache, so confirm with `usage.cache_read_input_tokens`.
- Check `stop_reason` for `refusal` and `max_tokens` before acting on a reply.
- Images: 2576 px on the long edge at most. Ask for absolute pixel positions in the image as sent, then convert with `ScreenMap`.

**DeepSeek:** `https://api.deepseek.com/chat/completions`. `deepseek-flash` accepts images as `image_url` data URLs. Turn thinking off with `"thinking":{"type":"disabled"}`. Caching is automatic.

**Anthropic's rule on subscriptions** ([legal page](https://code.claude.com/docs/en/legal-and-compliance)): other developers may not offer Claude.ai sign-in or route requests through users' plan credentials. Don't add it without written confirmation.

**macOS:** Chrome and Electron apps may show no controls until `AXManualAccessibility` or `AXEnhancedUserInterface` is set on the app. **Check** per app.

**Reference apps, both MIT:** [Opensky](https://github.com/saadkamal/opensky/) (Electron, Whisper, numbered controls) and [Freefall](https://freefall.run/) (Swift app, Python brain, line-by-line commands). Ideas are fine. Copied code needs its notice in `THIRD_PARTY_NOTICES.md`. [Skydive](https://openai.com/index/meet-skydive/) is the original they follow.
