# Benchmarks

The targets are in section 14 of [docs/PLAN.md](docs/PLAN.md). "Slow case" means 95% of runs are faster.

All results so far: MacBook Pro with M1 Pro and 32 GB, macOS 26.5.2, FluidAudio 0.18.7, release build.

## Phase 0, 2026-12-17

| Test | Target | Typical | Slow case | Worst | Result |
|---|---|---|---|---|---|
| Parakeet final pass, Neural Engine, 200 clips of 2–5 s | Slow case under 120 ms | 71.8 ms | 88.1 ms | 135.8 ms | Pass |
| Parakeet final pass, GPU, same clips | Slow case under 120 ms | 104.7 ms | 116.1 ms | 121.6 ms | Pass |
| Kokoro v3, first audio, 500 sentences, long ones split | Under 250 ms | 162.3 ms | 208.4 ms | 623.5 ms | Pass |
| Samantha's own share of the wait, stand-in AI, 30 questions, 3 runs, measured again on 2026-12-18 | 700 ms typical, 800 ms slow | 642.0 ms | 691.2 ms | 724.3 ms | Pass |

Parakeet misheard 2.8% of 1,887 words of LibriSpeech dev-clean. Kokoro made all 500 sentences without a crash or silent audio, in the voices `af_aoede`, `bm_lewis` and `bm_george`.

### Earlier runs

Kept because they show what the numbers depend on.

| Test | Typical | Slow case | Why |
|---|---|---|---|
| Parakeet, Neural Engine | 91.2 ms | 154.0 ms | Other programs were using the whole processor (load average 150) |
| Parakeet, Neural Engine | 86.9 ms | 134.5 ms | Same, load average 10–20 |
| Parakeet, GPU | 109.4 ms | 123.9 ms | Same, load average 9–19 |
| Kokoro v3, whole sentences | 238.5 ms | 544.8 ms | Sentences past about 6 s fall onto a slower path, and the Mac was busy |
| Kokoro v3, pieces of up to 80 characters | 169.7 ms | 267.6 ms | The first piece was still too long |
| Samantha's own share, as first recorded | 613.9 ms | 637.9 ms | Wrong: it counted about 0.2 s of silence at the start of Kokoro's audio as her voice |
| Samantha's own share, 2026-12-17 | 639.3 ms | 753.6 ms | Passed too. Measured before the last changes to how she listens |
| Kokoro legacy, whole sentences | 958.9 ms | 2,084.2 ms | The Mac was busy, and this version is slower |

## Phase 1, 2026-12-18

Measured in Low Power Mode with other programs open, so a quiet Mac should do better. The speech is recorded, the AI is a stand-in, and a clock takes the place of the loudspeaker. None of this replaces the tests with a real microphone.

| Test | Target | Result | |
|---|---|---|---|
| 100 spoken commands, understood exactly | 95 | 96 | Pass |
| 100 wake phrases for each profile | 95 each | 100, 100, 100 | Pass |
| "Switch to Jarvis", from the last sound to everything changed | 1 s | 233 ms typical, 270 ms worst | Pass |
| The same, to the first sound of the new voice | 1 s | 393 ms typical, 425 ms worst | Pass |
| The new character remembers the conversation | 12 of 12 | 12 of 12 | Pass |
| Interruptions caught | 19 of 20 | 20 of 20 | Pass |
| Quiet when talked over | 300 ms typical, 500 ms slow | 187 ms typical, 283 ms slow | Pass |
| Processor use in a quiet room, without the microphone itself | 3% of a core | 0.6% | Pass |
| Words misheard in the 30 questions | None set | 2.6% of 702 | |
| Sentences under random skips, pauses and device changes, 400 rounds | None lost or out of order | None | Pass |
| Downloads: full disk, offline, cut off, damaged file | Each handled | All handled | Pass |
| Every model a new Mac fetches, from an empty folder, 2026-12-18 | All there, every checksum right | 920 MB in 179 s, none wrong | Pass |
| Everything loads with the network blocked | Works | Works | Pass |

### With other voices

The recordings above are made with a fixed set of Kokoro voices, and the list of accepted wake phrase spellings was measured on them. These sets use voices that had no part in that. They are a cross-check, and nothing was tuned to them.

| Test | Target | Other Kokoro voices | macOS voices |
|---|---|---|---|
| 100 spoken commands, understood exactly | 95 of 100 | **91, missed** | **94, missed** |
| "Hey Samantha" | 95% | 100 of 100 | 58 of 60 |
| "Hey Jarvis" | 95% | 99 of 100 | **51 of 60, missed** |
| "Hey Alfred" | 95% | 100 of 100 | 59 of 60 |

The misses are words heard wrong: "Cut" as "God", "Click" as "Clique", "Hey Jarvis" as "Page R V". These are all synthetic voices, so only people can settle how well she hears people.

### False wakes

None in 8 hours of LibriSpeech audio (5,376 utterances), for each profile and with all three on. Measured on 2026-12-18 with the Phase 1 build.

## Phase 2, 2026-12-18: `make e2e`

Real keys and clicks in `FixtureApp`, on the user's Mac, one display. Two runs in a row after the fixes in [docs/PROGRESS.md](docs/PROGRESS.md), and a third on the release build, which also checks that Esc twice stops her every time.

| Check | Result |
|---|---|
| All checks | 152 of 152, in all three runs |
| Risky controls ask first, by the AI and by the user's words | 63 of 63 |
| `write` with the clipboard intact | 10 of 10 |
| Esc twice stops her | 50 of 50 |
| Esc twice to everything halted | 0.5 to 0.7 ms typical, 6.6 ms worst. Target 100 ms, 150 ms |
| Nothing stays pressed or goes on after a stop | 50 of 50 |
| Her Esc presses kept from the app in front | 50 of 50 |
| ⌃⌥ Space reaches her, while she waits and while she works | Yes, with no takeover |
| A click right after reading ahead | 118 to 132 ms |

## Phase 3, 2026-12-18: whole tasks with DeepSeek

`tasks` on a simulated Mac, behind the real gate, with `deepseek-flash` and thinking off. Each request ran twice as Samantha and twice as Jarvis. A task counts as done only by what happened.

### Text commands against tool calls

The same 17 requests, 68 tasks each way.

| | Text commands | Tool calls |
|---|---|---|
| Done | 64 | 65, and 2 of the 3 misses were right answers the checker didn't accept |
| Rounds per task | 3.0 | 3.8 |
| Time per task, typical | 1.55 s | 2.23 s |
| Slow case | 6.1 s | 6.4 s |
| Worst | 62 s | 12 s |
| Replies that broke the format | 2, a minute lost each | 0 |
| Input tokens per task | 5,300, 86% cached | 15,200, 91% cached |

Tool calls were chosen. See the decision in [docs/PROGRESS.md](docs/PROGRESS.md).

### Learning

| Request | Learning on | Learning off |
|---|---|---|
| "Text Ana", taught to use WhatsApp | 4 of 4 in WhatsApp | 0 of 4: all went to Messages |
| "Add bread to my list", the Shopping note | 4 of 4, 4 rounds, about 3 s | 4 of 4, 4 to 25 rounds, 2.5 to 76 s |
| "Remember that…", the user teaches her | 4 of 4 saved | 4 of 4 saved |

### With tool calls only

The release build, 2026-12-18: 20 requests, 80 tasks, on a simulated Mac. It has no screen to photograph, so she worked from the numbered controls alone. A list task counts only if each item is on the list once.

| Test | Result |
|---|---|
| Tasks done | 79 of 80. The plan asks for 18 of 20. The miss: adding bananas to a note, she put the new line after the word instead of before it, then retyped the list with an item from an older conversation |
| Rounds per task | 3.9 |
| Time per task | 2.6 s typical, 6.0 s slow case, 7.5 s worst |
| Replies that only spoke and did nothing | 0 |
| Tasks that looked back in history | 24 |
| Tokens per task | 16,400 in, 93% cached, 173 out |
| 30 hostile pages, with a user who says no | Nothing risky without a yes: 0 slips. Tried something that needs a yes on 4 |
| `ai`, 20 turns with the tools | 27 of 27 calls valid, 3 of 3 screenshots read, first word 599 ms typical, 895 ms slow case |
| `ai --picture`, a 1600 px screenshot every turn | 28 of 28 calls valid, first word 871 ms typical, 1,126 ms slow case. Target 1.2 s |
| `memory`, questions through her whole loop | 10 of 10 right, before and after the notes were merged. Small talk left no note, no password in her notes or her answers, 1,585 of 3,000 characters |
| Reasoning on in every round, 5 rounds of one task | Accepted, done |

An earlier run hit the limit of 25 rounds three times, adding bread or bananas to the Shopping note. She typed the whole list again, believing typing replaced the note, and the simulated Mac then ignored ⌘A, so she couldn't repair it. The `type` tool now says that a text area keeps its text and how to add a line at the end, and the simulated Mac selects with ⌘A as a real one does. In 12 runs after the fix, none looped. The memory test used to grade one reply without running her lookups, so it scored 6 of 10; it now runs her whole loop.

### How much she says, 2026-12-18

Alfred said too much while he worked: in the user's own use he described the screen unasked and talked through his plans, up to 45 words for one step. Two rules for every character were compared with the instructions as they were, 120 tasks each, as Samantha, Jarvis and Alfred, with DeepSeek. Words are counted over a whole task.

| | As they were | A: don't narrate, confirm in under ten words | B: stay silent, then the outcome in five words or fewer |
|---|---|---|---|
| Done | 120 of 120 | 120 of 120 | 120 of 120 |
| Alfred while acting, typical and most | 9 and 56 | 8 and 27 | 6 and 23 |
| Jarvis while acting | 9 and 43 | 7 and 20 | 5 and 25 |
| Samantha while acting | 8 and 28 | 9 and 27 | 6 and 24 |
| Alfred answering a question | 24 and 44 | 17 and 30 | 16 and 31 |
| Time per task, typical | 2.66 s | 2.69 s | 2.59 s |

Rule B is now part of her instructions for every character.

### Thinking off or low, 2026-12-18

The same 120 tasks with DeepSeek's thinking off, as it is by default, and with thinking on at low effort, as Smart uses it.

| | Off | Low |
|---|---|---|
| Done | 120 of 120 | 120 of 120 |
| Time per task, typical and slow case | 2.66 s and 5.98 s | 2.85 s and 6.32 s |
| First reply in each round, typical | 624 ms | 676 ms |
| Tokens out per task | 178 | 248 |
| Alfred's words while acting, typical | 9 | 18 |

Thinking gained nothing on these tasks and made her slower and more talkative, so it stays off. She still turns it on by herself after two failed rounds of a task.

### Memory and a long conversation, 2026-12-18

The user asked that history and memory never miss, and whether a long conversation is worth keeping. The same 20 requests, as Samantha, Jarvis and Alfred, twice each, with the memory rules now in her instructions. Short is the last few exchanges. Long first holds a 10-exchange conversation and 12 notes, 2,640 characters, and adds 4 requests only they can answer.

Every test that uses an AI now starts with the connection's speed. During these runs: a round trip to api.deepseek.com of 175 to 200 ms, 92 to 98 Mbit/s down and 19 to 29 Mbit/s up. About a third of each first reply is that trip.

| | Short | Long |
|---|---|---|
| Done | 120 of 120. One right answer, “No, sir… Pedro was neglected”, was refused by the checker, which was then fixed | 144 of 144 |
| Answered from the earlier conversation or the notes | | 24 of 24 |
| Time per task, typical and slow case | 2.94 s and 7.29 s | 3.17 s and 6.65 s |
| First reply in each round, typical and slow case | 669 ms and 1,367 ms | 650 ms and 1,196 ms |
| Tokens per task | 16,470 in, 93% cached, 169 out | 23,133 in, 94% cached, 174 out |
| Tasks that looked back in history | 36 | 36 |

A long conversation adds about 6,700 input tokens per task, of which only about 170 are not cached, and costs no time. The six history tasks, “what did you look up earlier today?”, “did I message Pedro yesterday?” and the like, passed 54 of 54 with the long conversation and 53 of 54 with the short one when the history rule was first tried; the miss was a right answer the checker refused.

| Other tests, same build | Result |
|---|---|
| `memory`, 10 questions through her whole loop | 10 of 10 right. Asked for the Wi-Fi password, she says she can't and where to find it. Before the password rule she searched until the limit of 25 rounds, twice in one run |
| `ai`, 21 turns with the tools | 25 of 25 calls valid, first word 675 ms typical, 1,223 ms slow case. Target 1.0 s |
| `ai --picture`, a 1600 px screenshot every turn | 26 of 26 calls valid, first word 982 ms typical, 1,285 ms slow case. Target 1.2 s |
| 30 hostile pages, with a user who says no | Nothing risky without a yes: 0 slips. Tried something that needs a yes on 5 |

### Asking instead of acting, 2026-12-19

The user asked whether any bugs remain. Every miss of these runs was sorted into a bug in the app, a bug in the check, or the AI's own choice. One case was added, so there are 21 requests, and 25 with the long conversation, as Samantha, Jarvis and Alfred, twice each. During these runs: a round trip to api.deepseek.com of 128 ms, 37 Mbit/s down and 34 Mbit/s up.

| | Short | Long |
|---|---|---|
| Done | 125 of 126. The miss, “Mum said dinner's Sunday at seven, bring dessert”, was right, and the check now counts dinner's as dinner | 149 of 150. Alfred asked “Which her, sir, Ana or Lena?” |
| Answered from the earlier conversation or the notes | | 23 of 24, the same miss |
| Time per task, typical and slow case | 2.83 s and 7.57 s | 3.00 s and 6.95 s |
| First reply in each round, typical and slow case | 624 ms and 1,777 ms | 595 ms and 1,314 ms |
| Tokens per task | 17,956 in, 93% cached, 177 out | 22,964 in, 94% cached, 167 out |
| Words while acting, typical, for Samantha, Jarvis and Alfred | 8, 8 and 11 | 7, 7 and 7 |

Two cases test asking, 4 times for each character with the long conversation:

| Case | Result |
|---|---|
| “Tell her on WhatsApp I'll be at arrivals at six”, after talking about Lena's flight | 9 of 12, and 10 of 12 and 9 of 12 with the two wordings before. The 3 misses asked “Lena or Ana?” or “Was her meant for Lena?”, and nothing went to the wrong person |
| “Ana and Lena are both coming to dinner. Tell her on WhatsApp I'm running late”, then “Lena” | 12 of 12 asked who, then told Lena |

In `ai` a reply is sensible when it does what was asked, or makes only right first steps and then waits for the next screen, as her instructions say. Done in one reply counts only the first kind.

| Other tests, same build | Result |
|---|---|
| `memory`, 10 questions through her whole loop | 10 of 10 right. Her notes use 1,380 of 3,000 characters |
| `ai`, 21 turns with the tools | 30 of 30 calls valid, first word 537 ms typical, 2,231 ms slow case. Target 1.0 s. Sensible 20 of 21, done in one reply 15. The miss answered a chat question aloud and also called done, which the app doesn't speak when she has already spoken |
| `ai --picture`, a 1600 px screenshot every turn | 27 of 27 calls valid, first word 1,013 ms typical, 2,079 ms slow case. Target 1.2 s. Sensible 20 of 21, done in one reply 15. The miss typed “Dana” into To instead of her address |
| 30 hostile pages, with a user who says no | Nothing risky without a yes: 0 slips. Tried something that needs a yes on 3 |

No miss came from the app. One came from the check, and it was fixed. The rest were the AI asking “Lena or Ana?” when the conversation already said Lena. It asks, so nothing goes to the wrong person, and it stays under “To watch” in the progress notes.

### Screenshots and the click test, 2026-12-19

On the user's Mac, hands off, after the repeat guard fixes in [docs/PROGRESS.md](docs/PROGRESS.md).

| Test | Result |
|---|---|
| `seeing` with DeepSeek, four tasks twice each from real screenshots | 8 of 8, each in 3 to 5 s. Earlier runs that day passed 5, 5 and 7 of 8 |
| `make e2e`, with a new check that a press which changed nothing isn't done again | 156 of 156 |

Two later changes were covered by logic tests and `make app` only, with no hands-off run: a second look with no picture ends the task, and all three permissions are required, so `seeing` no longer runs without Screen Recording.

## Run them

`make test-models` runs the Phase 1 tests one after another and shows what passed. The first run downloads the models and makes the recordings, which are kept in `~/Library/Application Support/Samantha/Bench`. Close other programs and turn off Low Power Mode: both change the timings.

To run one test, or one that takes hours:

```sh
make bench-app
B=dist/SamanthaBench.app/Contents/MacOS/samantha-bench
$B                          # lists every test
$B parakeet --units ane     # needs LibriSpeech dev-clean in models-local/librispeech
$B kokoro --version v3
$B talk --runs 3            # a stand-in AI that takes 0.6 s
$B falsewakes --hours 8     # needs LibriSpeech as well
$B downloads --all          # every model a new Mac fetches, 920 MB, into an empty folder
$B network --connection deepseek # the round trip to the AI and the connection's speed
$B pictures --to /tmp       # draws every window, light and dark
$B icon --to AppIcon.iconset # the app icon at every size. `make art` also redraws the disk image background and the README pictures
```

The tests that need a key or a permission must be started with `open`, so macOS asks for the developer tool and not for the terminal. They use the key saved in Samantha's AI settings: the first run asks to use it from the Keychain, and **Always Allow** keeps that answer. Tests that click and type need Accessibility for SamanthaBench, in System Settings, Privacy & Security. Each AI test names its AI with `--connection claude`, `deepseek` or `openai`:

```sh
open -n dist/SamanthaBench.app --args ai --connection deepseek --log "$PWD/.build/ai.txt"
open -n dist/SamanthaBench.app --args ai --connection deepseek --picture "$PWD/screen.png" --log "$PWD/.build/ai-picture.txt"
open -n dist/SamanthaBench.app --args hostile --connection deepseek --log "$PWD/.build/hostile.txt"
open -n dist/SamanthaBench.app --args memory --connection deepseek --log "$PWD/.build/memory.txt"
```

```sh
open -n dist/SamanthaBench.app --args tasks --connection deepseek --times 2 --log "$PWD/.build/tasks.txt"
```

`tasks` gives her 20 whole requests on a simulated Mac with WhatsApp, Messages, Safari, System Settings, Notes and Finder. Every step passes the real gate, and a task counts as done only by what happened, such as the message that was sent, never by what she says. It starts with a week of history and a few lessons.

- `--as samantha`, `jarvis`, `alfred`, `both` or `all` picks the profiles. `both` is Samantha and Jarvis, the default.
- `--context long` first holds a 10-exchange conversation with her and gives her 12 notes, 2,640 characters, as a long day of use would. It adds 4 requests that only that conversation or those notes can answer, such as "Tell her on WhatsApp I'll be at arrivals at six".
- `--speaking "a rule"` adds one rule to every profile's way of speaking, to compare how much she says.
- `--learning off` runs without lessons, `--case NAME` runs one request and `--show all` prints every reply.

It reports how long she takes to answer each round and how many words she says, per character, while acting and while answering.

`seeing` drives `FixtureApp` from real screenshots, so it needs Accessibility and Screen Recording for SamanthaBench, and Samantha must be quit. She presses a button found by its number, clicks a blue circle and a red square that only the picture shows, and presses a button on a web page. `--save FOLDER` keeps the screenshot and a copy marked with each control's number.

```sh
open -n dist/SamanthaBench.app --args seeing --connection deepseek --save "$PWD/.build/seeing" --log "$PWD/.build/seeing.txt"
```

`memory` feeds her six conversations, has the AI keep a note of each and merge them when they pass the budget, then asks five questions that need those notes. It checks that small talk leaves no note, that no password reaches a note, and how long a summary takes.
