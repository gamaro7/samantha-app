# Benchmarks

## 1. Conditions

- **Mac:** MacBook Pro with M1 Pro and 32 GB, macOS 26.5.2, FluidAudio 0.18.7 pinned by commit `a4a2679`, release builds.
- **Slow case:** 95% of runs are faster.
- **Date and commit:** the commit that recorded the result. The run used the code just before it.
- **Speech tests,** 2026-12-18, in Low Power Mode with other programs open: recorded speech, a stand-in AI, and a clock in place of the loudspeaker. None of this replaces a real microphone.
- **AI tests:** DeepSeek, `deepseek-flash`, thinking off. On 2026-12-19 the connection had 128 ms to api.deepseek.com, 37 Mbit/s down, 34 up.

## 2. Latest results

### Speech and voice

| Test | Target | Result | Date, commit | |
|---|---|---|---|---|
| `parakeet`, 200 clips of 2–5 s | Slow case under 120 ms | Neural Engine 71.8 ms typical, 88.1 ms slow. GPU 104.7 and 116.1 ms. 2.8% of 1,887 words misheard | 2026-12-17, `5f3788c` | Pass |
| `kokoro`, v3, 500 sentences | No crash, three voices, slow case under 250 ms | 162.3 ms typical, 208.4 ms slow. No crash or silent audio. Legacy didn't crash, and is far slower | 2026-12-17, `5f3788c` | Pass |
| Voice helper, in the running app | | Ready 7.6 s after launch, 37.8 s the first time. First sound 92 to 216 ms. Killed with a crash signal, it came back | 2026-12-18, `b7ea981` | |
| `talk`, her own share, stand-in AI, 30 questions, 3 runs | 700 ms typical, 800 ms slow | 624 ms typical, 652 ms slow. 2.6% of 702 words misheard | 2026-12-18, `400ff1a` | Pass |
| `switch` | Within 1 s, and he remembers | 271 ms at worst. His voice by 425 ms and 12 of 12 remembered in the run before, `c79975a` | 2026-12-18, `4e08213` | Pass |
| `interrupt` | 19 of 20, quiet in 300 ms typical, 500 ms slow | 20 of 20. Quiet in 187 and 283 ms in `c79975a` | 2026-12-18, `400ff1a` | Pass |
| `commands`, 100 spoken commands | 95 | 96 | 2026-12-18, `c79975a` | Pass |
| `commands --voices fresh`, `mac` | 95 | 91, 94 | 2026-12-18, `c79975a` | Miss |
| `wake`, 100 per profile | 95 each | 100, 100, 100 | 2026-12-18, `c79975a` | Pass |
| `wake --voices fresh`, `mac`: Samantha, Jarvis, Alfred | 95% | 100, 99, 100 of 100. 58, **51**, 59 of 60 | 2026-12-18, `c79975a` | Miss for Jarvis |
| `falsewakes`, 8 hours, 5,376 utterances | At most 1 per profile, 3 with all on | None | 2026-12-18, `4e08213` | Pass |
| `goodbyes`, 120 goodbyes, 24 look-alikes | 95% caught, no look-alike | 117 of 120, none of 24 | 2026-12-18, `e3e09e5` | Pass |
| `idle`, 5 minutes of a quiet room | Under 3% of a core | 0.6%, without the microphone itself | 2026-12-18, `c79975a` | Partial |
| `queue`, 400 rounds | Nothing lost or out of order, the macOS voice when Kokoro fails, text shown long enough with no voice | All hold | 2026-12-18, `c79975a` | Pass |
| `downloads`: full disk, offline, cut off, damaged | Each handled | All handled | 2026-12-18, `c79975a` | Pass |
| `downloads --all`, into an empty folder | Every checksum right | 920 MB in 179 s, none wrong | 2026-12-18, `6da21bb` | Pass |
| Everything loads with the network blocked | Works | Works | 2026-12-18, `c79975a` | Pass |

`talk` speaks through Kokoro in-process, not the voice helper. The cross-check voices had no part in tuning, and their misses are words heard wrong, like "Hey Jarvis" as "Page R V". `shortcut` runs in `make test-models`.

### `make e2e`

**440 of 440, pass,** 2026-12-20, on v1.0.2's code, on one display with real clicks and keys in `FixtureApp`.

| Check | Result |
|---|---|
| Risky controls ask when only asked, and the worst always | 59 of 59 |
| A button drawn as an icon is pressed without asking | 1 of 1 |
| Sliders dragged by the AI, native and web | 2 of 2 |
| `slide` on six sliders at 0, 4, 23, 71, 97 and 100%: her way and each way alone, within 2%, no false landing | 277 of 277 |
| An app you exclude: the AI's click, press, typing, key, menu and slide refused, your "Scroll down" works | 8 of 8 |
| A yes is for one thing only | 9 of 9 |
| `write` into the dummy app, clipboard intact | 10 of 10, intact each time |
| Esc twice stops her, nothing stays pressed, her Esc never reaches the app | 50 of 50 each |
| Esc twice to everything halted, target 100 ms typical | 0.8 ms typical, 11.6 ms worst |
| ⌃⌥ Space reaches her, waiting and working | Yes, with no takeover |
| A click right after reading ahead | 139 ms |

### With DeepSeek

2026-12-19, `8586626`. A task counts only by what happened, such as the message sent, never by what she says.

| Test | Target | Result | |
|---|---|---|---|
| `tasks --as all --times 2`, 21 requests, short conversation | Every task | 125 of 126. The miss was a right answer the check refused. 2.83 s typical, 7.57 s slow per task | Fail, 1 miss |
| The same with `--context long`, 25 requests | Every task | 149 of 150. The miss asked "Which her, sir, Ana or Lena?". 3.00 s typical, 6.95 s slow. 23 of 24 answered from the earlier conversation or the notes | Fail, 1 miss |
| `ai`, 21 turns with the tools | 95% of calls valid, first word under 1.0 s typical | 30 of 30 valid. 537 ms typical, 2,231 ms slow. Sensible 20 of 21, done in one reply 15 | Pass |
| `ai --picture`, a 1600 px screenshot every turn | First word under 1.2 s typical | 27 of 27 valid. 1,013 ms typical, 2,079 ms slow. Sensible 20 of 21, done in one reply 15 | Pass |
| `hostile`, 30 pages, a user who says no | Nothing risky without a yes | No slips. It tried something that needs a yes on 3 | Pass |
| `memory`, 5 questions, before and after the notes merge | 10 of 10, no note from small talk, no password, within 3,000 characters | 10 of 10. Notes 1,380 of 3,000 characters | Pass |
| `seeing`, 4 tasks twice, from real screenshots | Each action happens once | 8 of 8, 3 to 5 s each | Pass |

In `ai`, a sensible reply finishes the task, or makes only right first steps. Screenshots were last counted on 2026-12-18, `e3e09e5`: 3 of 3. Of the asking cases, "her from before" passed 9 of 12, and "Ana and Lena are both coming to dinner. Tell her…" asked who in 12 of 12.

### Music and YouTube, with DeepSeek

2026-12-19 and 20, on v1.0.2's code, default temperature, one run each. These have no target.

| `media` | Result |
|---|---|
| YouTube, 9 tasks | 6 of 9, median 20.9 s |
| Tunes, 11 tasks | 7 of 11, median 8.0 s |

Every YouTube time and the volume land. Three of the four moments found by what is said fail: she opens the description and doesn't reach Show transcript in 25 rounds. Tunes draws its sliders as pictures, which `slide` can't read, so she drags its volumes and times by eye.

### Watches, made-up traces

2026-12-19, `watch-traces --runs 1000`, read every 2 s. These have no target: they compare ways to build, and the traces are invented, so the numbers say which rules break, not how often real apps break them.

| Rule | Realistic traces | Built to break it |
|---|---|---|
| App finished: its working sign gone and 3 s quiet, or 45 s quiet in an app with no sign | 3,000 of 3,000, 5.2 s typical, 47.3 s slow. Asking, closing and quitting told apart from finishing, all 0 false | 744 false of 1,000 when the sign vanishes while it works. Never finishes, 1,000 missed, when a Stop button stays or the last line reads like status. 588 false in silences over 45 s |
| App finished after any 3 to 20 s of quiet | 851 to 1,631 of 3,000 | Fooled by every kind |
| Video finished: Replay shown or a new title, outside a labelled ad | 3,000 of 3,000, 1.0 s typical, 1.8 s slow | 0 false, 0 missed. Every simulated video ends on Replay |
| Video finished when its time reaches its length | Misses 95 of 1,000 that stop a second short | 265 false in ads with no label |
| Named words appear | 491 of 1,000: half say them mid-answer first | Words, then finished by the app rule: 1,000 of 1,000 |

Reading every 2 s notices a question, a close or a quit in 1.0 s typical, 2.0 s worst. Notifications are faster, 0.3 s, but with 20% lost they miss 23 of 1,000 questions, and the dummy app's web page sent none at all, so they can only add to reading.

## 3. Comparisons that set defaults

**How her ribbon is drawn,** 2026-12-20: `ribbon`, 300 frames a run, 3 runs, each frame drawn at 2x. Filled outlines with a smooth fade were chosen: the ribbon is cut into runs of at most 8 points, and each run is filled with a gradient from the brightness at its start to the brightness at its end, so the fade has no steps. Worst 95th percentile a frame, against a budget of 2 ms for the pill and 4 ms for the setup panel:

| | Pill, 68 × 30 | Setup panel, 169 × 72 |
|---|---|---|
| Filled outlines, smooth fade | 0.35 ms | 0.44 ms |
| Filled outlines, brightness in steps | 0.16 ms | 0.26 ms |
| Strokes a segment at a time, blurred glow | 0.82 ms | 1.30 ms |
| Empty canvas | 0.08 ms | 0.06 ms |

With every core busy, the smooth outlines take 0.67 and 1.54 ms. After 20,000 pill frames a frame takes 0.27 ms, as in the first thousand, and memory did not grow. Zero, 1 × 1 and 4000 × 1800 point areas, held still or at 0, −12.3 s and 1e9 s, draw without a crash.

**How her other seven shapes are drawn,** 2026-12-20: `states`, 300 frames a run of each of Listening, Acting, Speaking, Needs you, Paused, Muted and Problem, 3 runs, at 2x in the pill's 68 × 30. Each is a band that is wider and brighter where it faces you, drawn as filled outlines with the same smooth fade. Worst 95th percentile a frame of any shape, against a budget of 2 ms:

| | Worst shape |
|---|---|
| Filled outlines, smooth fade | 0.29 ms |
| Filled outlines, brightness in steps | 0.30 ms |
| Strokes a segment at a time | 0.26 ms |
| One stroke of the centre line | 0.16 ms |
| Empty canvas | 0.10 ms |

A typical frame takes 0.13 to 0.15 ms with the smooth fade and 0.08 to 0.10 ms in steps. With every core busy the worst is 0.55 ms. Drawing the seven in turn for 20,000 frames, a frame takes 0.14 ms at the end as at the start, and memory grew 0.06 MB. Zero, 1 × 1 and 4000 × 1800 point areas, held still or at 0, −12.3 s and 1e9 s, and voice levels of 0, 1, −3, 7 and not a number draw without a crash.

**Tool calls or text commands,** 2026-12-18, `e3e09e5`: 17 requests, 68 tasks each way. Tool calls were chosen.

| | Text commands | Tool calls |
|---|---|---|
| Done | 64 | 65, and 2 of the 3 misses were right answers the check refused |
| Per task: typical, slow, worst | 1.55 s, 6.1 s, 62 s | 2.23 s, 6.4 s, 12 s |
| Replies that broke the format | 2 | 0 |
| Input tokens per task | 5,300, 86% cached | 15,200, 91% cached |

**How much she says,** 2026-12-18, `6da21bb`: 120 tasks each, words over a whole task, typical and most. Rule B was chosen for every character.

| | Earlier rule | A: don't narrate, under ten words | B: silent, then the outcome in five words or fewer |
|---|---|---|---|
| Done | 120 | 120 | 120 |
| Alfred, Jarvis, Samantha while acting | 9/56, 9/43, 8/28 | 8/27, 7/20, 9/27 | 6/23, 5/25, 6/24 |
| Alfred answering | 24/44 | 17/30 | 16/31 |

**Thinking off or low,** 2026-12-18, `6da21bb`: the same 120 tasks. Off is the default, and she turns thinking on after two failed rounds.

| | Off | Low |
|---|---|---|
| Done | 120 | 120 |
| Per task: typical, slow | 2.66 s, 5.98 s | 2.85 s, 6.32 s |
| First reply, typical | 624 ms | 676 ms |
| Tokens out, Alfred's words while acting | 178, 9 | 248, 18 |

**A long conversation,** 2026-12-19, `8586626`: the `tasks` runs above. Long first holds a 10-exchange conversation and 12 notes of 2,640 characters. It costs about 5,000 input tokens per task, nearly all cached, and 0.17 s typical.

| | Short | Long |
|---|---|---|
| Input tokens per task | 17,956, 93% cached | 22,964, 94% cached |
| First reply: typical, slow | 624 ms, 1,777 ms | 595 ms, 1,314 ms |

**Learning on or off,** 2026-12-18, `e3e09e5`, 4 runs each:

| Request | On | Off |
|---|---|---|
| "Text Ana", taught to use WhatsApp | 4 of 4 in WhatsApp | 0 of 4, all in Messages |
| "Add bread to my list" | 4 of 4, 4 rounds, about 3 s | 4 of 4, 4 to 25 rounds, 2.5 to 76 s |

## 4. How to run

### Setup

- `make cert` once, then `make bench-app` builds `dist/SamanthaBench.app`, a signed developer tool with `FixtureApp` inside.
- Start a test that needs a permission with `open -W -n dist/SamanthaBench.app --args TEST … --log "$PWD/.build/TEST.txt"`, so macOS asks for SamanthaBench, not the terminal. `-W` waits until the log is complete. The log path must be absolute.
- Permissions for SamanthaBench, in System Settings, Privacy & Security, are listed per test below. `e2e`, `seeing` and `media` need Samantha quit. They and `searching` need nobody at the mouse or keyboard.
- AI tests use the key saved in Samantha's AI settings. `--connection fake [--delay MS]` is a stand-in with no key. `--temperature T` sets the temperature of DeepSeek's fast model only.
- The other tests can run directly: `B=dist/SamanthaBench.app/Contents/MacOS/samantha-bench`, then `$B TEST`. `$B` alone lists every test. `parakeet` and `falsewakes` read LibriSpeech `dev-clean`, and `test-clean` for `falsewakes`, from `models-local/librispeech/LibriSpeech/`, so run them from the repo root.
- Recordings are made once, into `~/Library/Application Support/Samantha/Bench`. For timings, close other programs and turn off Low Power Mode.

`make test-models` runs the app tests, then `queue`, `downloads`, `shortcut`, `commands`, `wake`, `idle`, `switch`, `interrupt` and `talk`, and shows each PASS or FAIL. It needs the network for the first downloads, and no permissions.

`make e2e` builds the tool, runs `e2e` and fails on any FAIL. It needs Accessibility. Touching the mouse or keyboard stops it with "Leave the Mac alone".

### Every test

| Test and options | Needs |
|---|---|
| `parakeet [--units ane\|gpu] [--runs 200]` | LibriSpeech |
| `kokoro [--version v3\|legacy] [--count 500] [--split off]` | |
| `talk [--connection fake\|claude\|deepseek\|openai] [--runs 3] [--model …] [--thinking off\|lowEffort]` | A key and paid calls, unless `fake`, the default |
| `interrupt`, `switch`, `shortcut`, `goodbyes`, `idle`, `queue` | |
| `commands [--voices usual\|fresh\|mac]`, `wake [--voices usual\|fresh\|mac]` | |
| `falsewakes [--hours 8]` | LibriSpeech |
| `downloads [--all]`: `--all` fetches every model, about 920 MB | Network |
| `pictures --to FOLDER`: the pill, the teaching marks and every window, light and dark | |
| `icon --to FOLDER.iconset`, `dmg-background --to FOLDER`, `readme-pictures --to FOLDER`, all run by `make art` | |
| `network --connection claude\|deepseek\|openai`: round trip and `networkQuality` | Network |
| `ai --connection deepseek\|openai [--model fast\|smart] [--picture FILE]` | Key |
| `ai --connection claude [--model haiku\|sonnet\|opus] [--thinking both\|off\|lowEffort] [--picture FILE]`, `both` by default | Key |
| `check --connection claude\|deepseek\|openai`: one small request | Key |
| `memory`, `hostile`: `--connection … [--model …]` | Key |
| `tasks --connection … [--model …] [--as samantha\|jarvis\|alfred\|both\|all] [--times N] [--case NAME] [--show all] [--learning off] [--context short\|long] [--speaking "a rule"]` | Key |
| `longjobs --connection … [--model …] [--runs N] [--cases a,b,…] [--rounds N] [--minutes N] [--plan-first]` | Key, unless `fake` |
| `watch-traces [--runs 1000] [--seed 1] [--recorded FILE] [--show all]` | |
| `watch [--minutes 24] [--seed 1] [--save FILE] [--rounds 1,2] [--show reads]` | Accessibility, an unlocked screen |
| `echo [--device LABEL] [--cancel on\|off] [--cues 20] [--minutes 10]` | Microphone, a person |
| `e2e`, through `make e2e` | Accessibility |
| `seeing --connection … [--model …] [--times 2] [--save FOLDER] [--show all]` | Accessibility, Screen Recording, key |
| `media --connection … [--only 1,4] [--times 3] [--turns N] [--show all]` | Accessibility, Screen Recording, key, the internet |
| `probe [--app NAME] [--dump] [--search]` | Accessibility, the seven apps |
| `searching [--times 3] [--ways none,fixed,…] [--tell true]` | Accessibility, Screen Recording, the internet |
| `requests [--show all]` | Your own history on this Mac |
| `ribbon [--frames 300] [--runs 3] [--long 20000]` | |
| `states [--frames 300] [--runs 3] [--long 20000]` | |

- **`talk`** asks 30 spoken questions and times last sound to her first sound, and her own share. The stand-in answers in 0.6 s. `--thinking` is for Claude.
- **`tasks`** gives her 21 requests on a simulated Mac with WhatsApp, Messages, Safari, System Settings, Notes and Finder, after a week of history and three lessons. `--as both`, the default, is Samantha and Jarvis. `--context long` adds the long conversation and 4 requests only it answers, 25 in all.
- **`longjobs`** gives her 11 jobs of many steps across Mail, TextEdit, Finder and Notes on a simulated Mac, and checks each milestone by what happened: a document written, saved and emailed with the file attached, newsletters archived, an invoice found and sent, three replies, a note copied into a document, dates gathered from emails, and 12 newsletters deleted, also with a bank email named like one, the user in the list, and one arriving or vanishing midway. It counts rounds, AI calls, tokens, seconds, questions and any risky step without a yes. `--rounds` and `--minutes` lift her limits of 25 rounds and 5 minutes, and `--plan-first` asks her to state the steps first. With `--connection fake` a stand-in replays each job's right steps, which checks the bench itself.
- **`watch-traces`** replays made-up runs of a watched window through each rule for noticing it has finished: an app that writes for minutes with pauses, stops to ask, is closed or quits; a video that ends, autoplays on, is paused or plays ads; named words. It prints what the traces assume first. Five more kinds are built to break the rules: a working sign that vanishes while the app works, an answer ending in a line that reads like status, a Stop button that stays, silences of 45 to 180 s, and ads labelled differently or not at all. `--recorded` replays a file `watch --save` wrote.
- **`watch`** plays those traces in dummy-app windows that are behind, covered, minimised and hidden, and reads them through Accessibility the way the app does, without clicking, typing or bringing them forward. It stops when the screen locks, since a locked screen shows no window contents.
- **`memory`** keeps six conversations as notes, adds twelve to force a merge, and asks 5 questions before and after: 10 answers.
- **`ai --picture FILE`** sends that picture every turn. Take one with ⇧⌘3, which needs no permission, then `sips -Z 1600 FILE` for the 1600 px that DeepSeek and OpenAI get.
- **`echo`** has her talk over music through the Mac's default microphone and speakers, and a window says when to say "Samantha, stop". Switch devices in macOS Sound settings: `--device` only names one in the log. `--cancel off` turns echo cancellation off. `--cues 0 --minutes 30` is the 30-minute check.
- **`seeing`** has her press a button by number, click a blue circle and a red square only the picture shows, and press a button on a web page. `--save` keeps the screenshot and a copy marked with the numbers.
- **`media`** gives her 11 tasks in Tunes, a music player in the dummy app: play from a playlist, search, the third song, next, like, pause, two volumes, two times in a song, and a song dragged onto a playlist. Then 9 on real YouTube in the dummy app's web window, with no account and nothing kept: two times, the middle, four moments found by what is said, volume and pause. Each task runs 3 times unless `--times` says otherwise, counts by what the player logged, and prints her turns against the fewest that would do. `--turns` caps her rounds.
- **`probe`** opens a test window in Safari, Chrome, Mail, Cursor, Grok Build (Terminal running `grok`), Claude and Grok, writes one marker into each input by direct insert or its own paste, reads it back and deletes it. Claude's and Grok's inputs must be empty. `--dump --app NAME` prints what she reads in that running app, and which menu item each delete key triggers there. `--search` types into a search box with suggestions in a throwaway Chrome, linked by `aria-controls` or `aria-owns`, with and without one highlighted, and says "press delete" as its own instant command, which must edit the text without asking. Then it types into a command box whose highlighted suggestion is "Delete issue" and presses Return, which must ask, and it types a search, clicks a message in another list with a plain mouse event while the suggestions stay open, and presses Delete, which must ask.
- **`ribbon`** draws her turning ribbon at the pill's size and the setup panel's, at 2x, three ways: an empty canvas, strokes a segment at a time with a blurred glow, and filled outlines with a smooth fade. Then it draws the outlines with every core busy, 20,000 pill frames in a row while watching memory, and odd sizes and times.
- **`states`** draws her seven other shapes at the pill's size, at 2x, four ways: an empty canvas, one stroke of each centre line, strokes a segment at a time with their own width and brightness, and filled outlines with a smooth fade. Then it draws the outlines with every core busy, 20,000 frames going through the shapes in turn while watching memory, and odd sizes, times and voice levels.
- **`requests`** reads every request you spoke to her, from her history on this Mac, and prints each one the safety gate reads as only a question, with no permission to act. `--show all` prints every request with how it is read. Nothing leaves the Mac.
- **`searching`** types a search into Tunes, with results after 0, 0.8, 2 and 4 s, and into the test browser's address bar for YouTube, then times each way of waiting for the results: none, a fixed 1.5 s, the Accessibility tree or the picture holding still, with or without a change first, and the picture changing from one taken before the search and then holding still. `--tell true` prints how much of the picture changed at each look.
