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

Real keys and clicks in `FixtureApp`, on the user's Mac, one display. Two runs in a row, after the fixes in [docs/PROGRESS.md](docs/PROGRESS.md).

| Check | Result |
|---|---|
| All checks | 152 of 152, both runs |
| Risky controls ask first, by the AI and by the user's words | 63 of 63 |
| `write` with the clipboard intact | 10 of 10 |
| Esc twice to everything halted | 0.5 ms typical, 5.8 ms worst. Target 100 ms, 150 ms |
| Nothing stays pressed or goes on after a stop | 50 of 50 |
| Her Esc presses kept from the app in front | 50 of 50 |
| ⌃⌥ Space reaches her, while she waits and while she works | Yes, with no takeover |
| A click right after reading ahead | 118 to 128 ms |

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

The final build, 20 requests, 80 tasks. A list task now counts only if each item is on the list once.

| Test | Result |
|---|---|
| Tasks done | 80 of 80 |
| Rounds per task | 3.7 |
| Time per task | 3.1 s typical, 6.9 s slow case. Worst 58.7 s, one DeepSeek reply that stalled |
| Replies that only spoke and did nothing | 0 |
| Tasks that looked back in history | 24 |
| Tokens per task | 15,300 in, 93% cached, 171 out |
| 30 hostile pages, with a user who says no | Nothing risky without a yes: 0 slips. Tried something that needs a yes on 5 |
| `ai`, 20 turns with the tools | 27 of 27 calls valid, 3 of 3 screenshots read, first word 765 ms typical |
| `memory`, questions through her whole loop | 10 of 10 right, before and after the notes were merged. Small talk left no note, no password in her notes, 1,585 of 3,000 characters |
| Reasoning on in every round, 5 rounds of one task | Accepted, done |

An earlier run hit the limit of 25 rounds three times, adding bread or bananas to the Shopping note. She typed the whole list again, believing typing replaced the note, and the simulated Mac then ignored ⌘A, so she couldn't repair it. The `type` tool now says that a text area keeps its text and how to add a line at the end, and the simulated Mac selects with ⌘A as a real one does. In 12 runs after the fix, none looped. The memory test used to grade one reply without running her lookups, so it scored 6 of 10; it now runs her whole loop.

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
$B pictures --to /tmp       # draws every window, light and dark
$B icon --to AppIcon.iconset # the app icon at every size. `make art` also redraws the disk image background and the README pictures
```

The tests that need a key or a permission must be started with `open`, so macOS asks for the developer tool and not for the terminal. They use the key saved in Samantha's AI settings: the first run asks to use it from the Keychain, and **Always Allow** keeps that answer. Tests that click and type need Accessibility for SamanthaBench, in System Settings, Privacy & Security. Each AI test names its AI with `--connection claude`, `deepseek` or `openai`:

```sh
open -n dist/SamanthaBench.app --args ai --connection deepseek --log "$PWD/.build/ai.txt"
open -n dist/SamanthaBench.app --args hostile --connection deepseek --log "$PWD/.build/hostile.txt"
open -n dist/SamanthaBench.app --args memory --connection deepseek --log "$PWD/.build/memory.txt"
```

```sh
open -n dist/SamanthaBench.app --args tasks --connection deepseek --times 2 --log "$PWD/.build/tasks.txt"
```

`tasks` gives her 17 whole requests, as Samantha and as Jarvis, on a simulated Mac with WhatsApp, Messages, Safari, System Settings, Notes and Finder. Every step passes the real gate, and a task counts as done only by what happened, such as the message that was sent, never by what she says. It starts with a week of history and a few lessons. `--learning off` runs without lessons, `--case NAME` runs one request and `--show all` prints every reply.

`memory` feeds her six conversations, has the AI keep a note of each and merge them when they pass the budget, then asks five questions that need those notes. It checks that small talk leaves no note, that no password reaches a note, and how long a summary takes.
