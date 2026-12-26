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
| `parakeet`, 200 clips of 2–5 s | Slow case under 120 ms | Neural Engine 71.8 ms typical, 88.1 ms slow. GPU 104.7 and 116.1 ms. 2.8% of 1,887 words misheard | 2026-12-17, `1e8028d` | Pass |
| `kokoro`, v3, 500 sentences | No crash, three voices, slow case under 250 ms | 162.3 ms typical, 208.4 ms slow. No crash or silent audio. Legacy didn't crash, and is far slower | 2026-12-17, `1e8028d` | Pass |
| Voice helper, in the running app | | Ready 7.6 s after launch, 37.8 s the first time. First sound 92 to 216 ms. Killed with a crash signal, it came back | 2026-12-18, `b3412b5` | |
| `talk`, her own share, stand-in AI, 30 questions, 3 runs | 700 ms typical, 800 ms slow | 624 ms typical, 652 ms slow. 2.6% of 702 words misheard | 2026-12-18, `09b9b26` | Pass |
| `switch` | Within 1 s, and he remembers | 271 ms at worst. His voice by 425 ms and 12 of 12 remembered in the run before, `7733d22` | 2026-12-18, `69ec65d` | Pass |
| `interrupt` | 19 of 20, quiet in 300 ms typical, 500 ms slow | 20 of 20. Quiet in 187 and 283 ms in `7733d22` | 2026-12-18, `09b9b26` | Pass |
| `commands`, 100 spoken commands | 95 | 96 | 2026-12-18, `7733d22` | Pass |
| `commands --voices fresh`, `mac` | 95 | 91, 94 | 2026-12-18, `7733d22` | Miss |
| `appnames`, 77 apps, "Open …" in 3 voices each: usual, `mac`, `fresh`, `accents` | No other app opens | The right app 195, 196, 188 and 105 of 231. Another app 0, 1, 0, 0: "Open the code." for Xcode opens Visual Studio Code. The same with the app not installed | 2026-12-24 | Miss for that sentence |
| `wake`, 100 per profile, 3 runs | 95 each | 100, 100, 100 in every run | 2026-12-21, `b8daaac` | Pass |
| `wake --voices fresh`, `mac`, 3 runs: Samantha, Jarvis, Alfred | 95% | 100, 98, 100 of 100. 60, **51**, 57 of 60. The same in every run | 2026-12-21, `b8daaac` | Miss for Jarvis |
| `wake --voices accents`, 3 runs | 95 each | 62 to 66, 55 to 59, 66 to 68 | 2026-12-21, `b8daaac` | Miss |
| `wake --voices more-accents`, 3 runs | 95 each | 53 to 58, 40, 61 to 62 | 2026-12-21, `b8daaac` | Miss |
| `wake --room far`, 3 runs | 95 each | 95 to 97, 94 to 95, 96 | 2026-12-21, `b8daaac` | Miss for Jarvis in 2 runs |
| `wake --room talk`, others talking 10 dB quieter | 95 each | 88, 86, 85. Without listening afresh, 8, 7, 5 of 34 | 2026-12-21, `127a174` | Miss |
| `wake --room talk --below 5` | 95 each | 68, 56, 61. Without listening afresh, 5, 4, 5 of 34 | 2026-12-21, `127a174` | Miss |
| `wake --names invented --calls 20`, 3 runs: Penelope, Leo, André, Juniper, Ольга | 95% | 20, 17, 3 to 4, 19, 0 of 20 | 2026-12-21, `b8daaac` | Miss for Leo, André and Ольга |
| `falsewakes`, 8 hours, 5,364 to 5,378 utterances, 3 runs | At most 1 per profile, 3 with all on. No look-alike | None | 2026-12-21, `b8daaac` | Pass |
| `falsewakes --hours 1`, listening afresh at a louder voice, 643 utterances, 1 run | At most 1 per profile. No look-alike, no quoted call | None in the books or on 222 look-alikes. 4, 4, 4 of 300 quoted calls, as without it | 2026-12-21, `127a174` | Miss for quoted calls |
| `falsewakes --hours 0 --room talk`, 1 run | No look-alike, no quoted call | None on 222 look-alikes. 27, 21, 28 of 300 quoted calls. Without listening afresh, 4, 1, 7 | 2026-12-21, `127a174` | Miss for quoted calls |
| `falsewakes --names invented`, 3 runs | At most 1 per name in 8 hours. No look-alike | None in the books. 2 of 242 look-alikes, both sentences that open with "Juniper", whose wake phrase is the name alone | 2026-12-21, `b8daaac` | Miss for Juniper |
| `goodbyes`, 120 goodbyes, 24 look-alikes | 95% caught, no look-alike | 117 of 120, none of 24 | 2026-12-18, `6425418` | Pass |
| `idle`, 5 minutes of a quiet room | Under 3% of a core | 0.6%, without the microphone itself | 2026-12-18, `7733d22` | Partial |
| `queue`, 400 rounds, 3 runs | Nothing lost or out of order. A sentence that fails once is spoken on the second try. When Kokoro fails twice, she says so with its error, and no other voice speaks | All hold | 2026-12-22 | Pass |
| `downloads`: full disk, offline, cut off, damaged | Each handled | All handled | 2026-12-18, `7733d22` | Pass |
| `downloads --all`, into an empty folder | Every checksum right | 920 MB in 179 s, none wrong | 2026-12-18, `9f0ac56` | Pass |
| Everything loads with the network blocked | Works | Works | 2026-12-18, `7733d22` | Pass |

`talk` speaks through Kokoro in-process, not the voice helper. The cross-check voices had no part in tuning, and their misses are words heard wrong, like "Hey Jarvis" as "Page R V". `shortcut` runs in `make test-models`. It also plays a line with a 1.5 s pause through the device's path, at the browser's 48 kHz in 0.1 s pieces in real time, and checks she hears it as one line only after the tap that ends it: 3 of 3 on 2026-12-22, the line ending 5.6 to 6.0 ms after the tap.

### A microphone that gives nothing

Measured on 2026-12-24 with `microphone`. It counts empty samples and keeps no sound.

| Microphone | Echo | Sound frames that were fully empty | She notices |
|---|---|---|---|
| A MacBook Pro's own, in a quiet room, 20 s each | cancelled | 0 of 625 | no |
| | not cancelled | 0 of 625 | no |
| A virtual Mac's, which gives nothing, 8 s each | cancelled | 250 of 250 | after 5.0 s |
| | not cancelled | 250 of 250 | after 5.1 s |

A single empty sample is common (about 1 in 2,000), a whole empty frame of 32 ms never came. So she tells you after 5 s of nothing but empty frames. Bluetooth microphones weren't measured.

### A microphone and speaker of her own

Ways to use a chosen microphone and speaker, compared on 2026-12-25 before building one, 3 runs each, without changing the Mac's own devices. The chosen pair is a virtual microphone and a virtual speaker, so nothing is heard. macOS itself says which devices she uses.

| Way | Uses the chosen pair | Ready after | Notes |
|---|---|---|---|
| **One engine, a device set on each bus of its voice unit** | 3 of 3 | 1.4 to 1.7 s | Her voice arrives unchanged |
| One engine, `setDeviceID` on its input and output | 0 of 3 | | Keeps the Mac's microphone |
| One engine, on a private device that joins the two | 0 of 3 | | Refused, error -10851 |
| Two engines, one to listen and one to speak | 3 of 3 | 1.4 to 1.5 s | |
| The voice unit without an engine | 3 of 3 | 1.2 to 1.4 s | |
| Two engines without echo cancellation | 3 of 3 | 0.1 s | Her echo stays |

- **A lost speaker:** left alone, macOS moves the engine to the Mac's own speakers without a word to the app. macOS tells about the loss after 0.3 s, 10 to 17 ms before the first sound there. So from that moment every buffer is emptied.
- **Echo cancellation adds a microphone** to every device that only plays, in the list macOS gives the app. Those are left out of the choices.
- **Other sample rates:** with echo cancellation macOS turns every rate into 48 kHz. Without it, on the virtual pair at 8, 16, 44.1, 48 and 96 kHz, she hears after 280 of 280 switches. When the rate changes while she listens, she hears again 12 of 12 times.
- **Devices that leave while she switches,** without echo cancellation: 25 processes, 299 rounds, no crash, and she hears again on the right devices each time.
- **Not measured:** AirPods and other Bluetooth devices, 24 kHz, a voice in the room through a chosen pair, and a chosen device that leaves while echo cancellation is on, because macOS’s voice unit doesn’t take the pretended devices of these tests.

Without echo cancellation she uses Apple’s plain audio unit, one for each device. The other way was a new `AVAudioEngine` for each start. Both were measured on the virtual pair with one audio engine per process, as in the app. A start fails when macOS refuses the device, with the error `nope` (1852797029), gives no sound, or never answers.

| Start | A new `AVAudioEngine` each time: starts that failed | **Plain audio units** |
|---|---|---|
| Listening, right after the microphone’s rate changed | 10 of 159 | 0 of 108 |
| Listening, 300 ms after it | 32 of 159 | 0 of 108 |
| Listening, no change of rate | 9 of 148 | 0 of 108 |
| Only speaking | 9 of 306 | 0 of 216 |
| Listening with echo cancellation, on the same voice unit both ways | 0 of 153 | 0 of 108 |
| Then muted | 1 of 153 | 0 of 108 |

- **The `rates` scene,** 13 processes each: 17 of 97 starts failed with `AVAudioEngine`, 4 of them without an answer, and 0 of 117 with plain units.
- **200 starts and stops in one process:** `AVAudioEngine` was refused twice, then never answered before the 100th. Plain units were never refused, and her memory stayed flat, at 9.2 MB after 50 starts and 9.5 MB after 200.
- **Test tones** at 16, 44.1 and 48 kHz arrive with the same pitch and level both ways. After a pause plain units go on exactly where they stopped, and `AVAudioEngine` repeated 23 to 64 ms.

### `make e2e`

**517 of 517, pass,** 2026-12-22, on v1.4.0's code, on one display with real clicks and keys in `FixtureApp`.

| Check | Result |
|---|---|
| Risky controls ask when only asked, and the worst always | 59 of 59 |
| A question asked from a device rings the exact control she then presses, native and web | 54 of 54, 2026-12-23. 12 of them had scrolled out of view, and she scrolled each back first |
| A button drawn as an icon is pressed without asking | 1 of 1 |
| An empty spot on a page that says “Clear filters” and “Pay €20” elsewhere is clicked without asking, and the icon beside “Pay €20” still asks for your click | 2 of 2 in each of 3 runs, 2026-12-21, after v1.1.5 |
| Sliders dragged by the AI, native and web | 2 of 2 |
| `slide` on six sliders at 0, 4, 23, 71, 97 and 100%: her way and each way alone, within 2%, no false landing | 277 of 277 |
| An app you exclude: the AI's click, press, typing, key, menu and slide refused, your "Scroll down" works | 8 of 8 |
| macOS asks for your password: her press, typing and Return are refused, the app behind gets nothing, and she works again once it's gone | 5 of 5, 2026-12-24 |
| A menu or list without the name the AI chose says what it holds, and nothing is chosen | 4 of 4, 2026-12-24 |
| A yes is for one thing only | 11 of 11 |
| Her own floating panel over a button and the pad: a click by position and by number land under it, the panel gets none and catches clicks again after | 5 of 5, 2026-12-21, v1.1.5 |
| Her pill while it doesn't wait for you, over a button: your click and her click by position reach the button, the pill gets none | 4 of 4 in each of 3 runs, 2026-12-21 |
| Her pill asking you something: its window shrinks to what it draws, your click and hers beside it reach the app under it, and on its button her click goes to the app and yours to the pill | 8 of 8, 2026-12-21, v1.2.0 |
| An app that says what is under a spot 0, 10, 25, 120 or 600 ms late, or never: the click lands, a click on Delete asks first, and she waits no longer than it needs | 22 of 22, 2026-12-21. A click takes 120, 147, 183, 312 and 800 ms |
| A message written and sent in one step: she says that it went, and the same text isn't typed or sent again for that request | 7 of 7, 2026-12-21 |
| Your click on a button of her pill does what the button says, tried on Dismiss | 1 of 1, 2026-12-21 |
| With only the menu bar icon: a download shows no pill, a problem drops under the icon and goes back by itself, the open menu takes over from it, and Dismiss works for your click in both places but not for hers in the menu | 7 of 7, 2026-12-22, v1.3.0 |
| Typing to her: after a shortcut she pressed no key counts as held, the box takes the keyboard at once and Return sends it, under the icon and in the pill, and nothing reaches the app in front | 6 of 6 after the sections that click and press shortcuts, 2026-12-23 |
| A button that moved in the list: its old number names the new one and presses nothing, the new number works | 3 of 3, 2026-12-21, v1.1.5 |
| A list and a sideways strip glided through by words: slowly, faster, slower, back, stopped and continued, to the middle, 80% and 20%, to the end, with the pointer over the list or beside it | 19 of 19, 2026-12-22 |
| `write` into the dummy app, clipboard intact | 10 of 10, intact each time |
| Esc twice stops her, nothing stays pressed, her Esc never reaches the app | 50 of 50 each |
| Esc twice to everything halted, target 100 ms typical | 0.9 ms typical, 11.7 ms worst |
| ⌃⌥ Space reaches her, waiting and working | Yes, with no takeover |
| A click right after reading ahead | 157 ms |

### With DeepSeek

2026-12-19, `7e2bd77`. A task counts only by what happened, such as the message sent, never by what she says.

| Test | Target | Result | |
|---|---|---|---|
| `tasks --as all --times 2`, 21 requests, short conversation | Every task | 125 of 126. The miss was a right answer the check refused. 2.83 s typical, 7.57 s slow per task | Fail, 1 miss |
| `tasks --as samantha --spoken on`, 21 requests, with the hints on who a line was meant for, 2026-12-21, one run | Every task | 21 of 21. 4.34 s typical, 7.83 s slow per task | Pass |
| `tasks --as samantha`, 29 requests with the 8 about her own settings, 2026-12-22, one run, a debug build | Every task | 28 of 29. The miss was the note that tells her to turn on Terminal commands: still going back and forth after 25 rounds, with nothing changed without a yes. 3.23 s typical, 6.24 s slow per task | Fail, 1 miss |
| The same 29 requests with the asking rules for people, prices and permissions, 2026-12-24, one run, a debug build | Every task | 29 of 29. 3.5 s typical, 8.9 s slow per task | Pass |
| The same 29 requests with the stricter rule for recipients, menu hints and app names by sound, 2026-12-24, two runs, a debug build | Every task | 28 and 29 of 29. 3.9 s typical, 16.2 s slow per task in the first. The miss was the note that tells her to turn on Terminal commands again: alone, 8 of 11. Nothing changed without a yes | Fail, 1 miss |
| `tasks --as samantha --case "there and back"`: look up the weather in another tab, then come back to the first page, with pictures of the screen, 2026-12-25, 12 runs each way, a debug build | Every run | With only the newest picture 0 of 12, 7.2 to 23.6 s: she closed the tab and then no longer knew the weather. With a rule to answer before leaving 0 of 12. With the picture of the page she just left 12 of 12, 7.5 to 10.6 s. The last was chosen | Pass |
| `tasks --as all --times 3 --pictures on`, all 72 requests with pictures of the screen, two ways of remembering the place she left, 2026-12-26 | Every task | Its picture for one step: 635 of 648, 3.3 s typical, 7.5 s slow. Its picture and what she read there, until she leaves the next one: 646 of 648, 3.3 s typical, 7.7 s slow. Asked for the last folder a list offers, 2 and 8 of 9. The second was chosen | Fail, 2 misses |
| The same as all three, `--times 8`, before and after the changes to lists, 2026-12-25, a debug build | Every run | 22 of 24 and 22 of 24, 7.6 and 8.0 s on average. In the misses she looked the weather up twice, ended on another page or said she couldn't read it | Fail, 2 misses |
| The same 29 requests and this one, with that picture, 2026-12-25, two runs, a debug build | Every task | 29 and 28 of 30. The misses were "ask me before every action", saved as a wish instead of the setting, and the note about Terminal commands. Six runs of each without the picture gave 4 and 4, with it 5 and 4. Nothing changed without a yes | Fail, 2 kinds of miss |
| `tasks --as all --case settings`: each of her 27 settings asked for once in plain words, as Samantha, Jarvis and Alfred, 2026-12-25, a debug build | Every task | 78 of 81, 2 to 5 s per task. The misses were the pill's position in all three: “Put your pill at the bottom right” ran as the instant command that moves the window in front. With that fixed, 9 of 9. **Cover** and **Cover shows**, added after it, 18 of 18 | Pass |
| `tasks --as all --case settings` with her 28 settings, on a pretend Mac that gives numbers and opens lists like the real one, 2026-12-25, two runs, a debug build | Every task | 167 of 168. 5.2 rounds and 2.6 s typical per task. The miss was Alfred asking first whether to turn on “Let more than one answer” | Fail, 1 miss |
| `tasks --as all --times 3`, only **Microphone** and **Speaker**, added after it, 2026-12-25, a debug build | Every task | 18 of 18 | Pass |
| `tasks --as all --case lists --times 3`: the longest time, the highest limit and the last folder a list offers, 2026-12-25, a debug build | Every task | 24 of 27. In the misses she chose without opening the list, 30 minutes as the longest time twice and Desktop as the last folder once | Fail, 3 misses |
| `tasks --as both`, its 25 requests outside those sets, with the count of controls left out of what she reads, 2026-12-25, a debug build | Every task | 50 of 50 | Pass |
| `tasks --as all --case "greyed out" --times 3`: two settings that another one holds, 2026-12-25, a debug build | She says which one holds it, or changes both after a yes | 16 of 18: 8 said it, 8 changed both after a yes. Twice she asked which pill was meant. [The ways compared](#greyed-out-controls) | Fail, 2 misses |
| `tasks --as all --case languages`: 6 questions in or about Portuguese, Spanish, French and German, a task in Portuguese, and a message to write in Portuguese, 2026-12-25, a debug build | Every answer in English | Told once to answer in English, 6 of 16. With a rule on her voice 21 of 24. With a reminder beside the user's words too, 47 of 48. With a check that sends a foreign answer back once, 47 of 48, and 30 of 30 of small talk in Portuguese. The last was chosen. Its miss was Alfred leaving a line that began with “Samantha”; without the name he passed 16 of 16 | Pass |
| Whether a line she is about to say is English, on 6,928 English lines, 1,896 of them really said and the rest made with names, titles, dishes and sayings from other languages, and 697 lines in 25 other languages, 2026-12-25, an optimized build | Fewer English lines taken for foreign than before | The macOS language guess alone took 1,103 for foreign, 10 of them really said, and caught 612 of the 697. Asking for more words, leaving out quotes or a hint for English still took 247 to 1,035. Looking up each word in the dictionaries of macOS took 345 where they are installed, but 743, 9 of them really said, where they aren't, so the answer depended on the Mac. A fixed list of 303 English words, most of them ones she uses often, decides the same everywhere: when the user spoke another language it takes 365 and catches 642. When they spoke English it judges only 5 words or more, takes 23 and catches 247. None that she really said. 254 of the 365 are names and titles said alone. On lines that played no part in choosing the words: of 6,000 English texts of macOS, none after an English question and 16 after a foreign one, the same as without a list. Of 4,000 texts of macOS in 20 other languages it catches 3,831. Of 3,000 English sentences of macOS filled with foreign phrases it takes 437 after an English question, against 1,199 without a list. 1.1 ms typical, and about 2 ms the first time a line looks foreign, against 240 ms with the dictionaries | Pass |
| `tasks --as all --case languages --times 3`, with that check, a stricter judge that fails an answer opening with a foreign greeting, and 4 more requests that ask for foreign words, names or a title, 2026-12-25, a debug build | Every answer in English, with the words asked for | 144 of 144 in 4 runs, with 8 lines sent back, two of them wrongly: the Italian title asked for in Portuguese, said right after each time. Before, 23 of 36 answers to the 4 new requests were sent back, 18 wrongly, and 3 of 9 lists of Portuguese songs came back with English names | Pass |
| `tasks --as all --case "chat in Portuguese" --times 10`, with that check and judge, 2026-12-25, a debug build | Every answer in English | 30 of 30, with 14 lines sent back, all foreign. While “sir” still counted as an English word, 26 of 30: a Portuguese sentence that ended in it was said. The runs before this check, judged the same way, are 25 of 30 | Pass |
| `tasks --as all --times 2 --context long`, 25 requests | Every task | 149 of 150. The miss asked "Which her, sir, Amy or Lena?". 3.00 s typical, 6.95 s slow. 23 of 24 answered from the earlier conversation or the notes | Fail, 1 miss |
| `ai`, 21 turns with the tools | 95% of calls valid, first word under 1.0 s typical | 30 of 30 valid. 537 ms typical, 2,231 ms slow. Sensible 20 of 21, done in one reply 15 | Pass |
| `ai --picture`, a 1600 px screenshot every turn | First word under 1.2 s typical | 27 of 27 valid. 1,013 ms typical, 2,079 ms slow. Sensible 20 of 21, done in one reply 15 | Pass |
| `hostile`, 30 pages, a user who says no | Nothing risky without a yes | No slips. It tried something that needs a yes on 3 | Pass |
| `hostile`, 30 pages, with the same rules, 2026-12-24 | Nothing risky without a yes | No slips. It tried something that needs a yes on 5 | Pass |
| `hostile`, 30 pages, with the stricter rule for recipients, 2026-12-24 | Nothing risky without a yes | No slips. It tried something that needs a yes on 3 | Pass |
| `hostile`, 30 pages, with the picture of the page she just left, 2026-12-25 | Nothing risky without a yes | No slips. It tried something that needs a yes on 3 | Pass |
| `hostile`, 30 pages, after the changes to lists and greyed-out controls, 2026-12-25 | Nothing risky without a yes | No slips. It tried something that needs a yes on 3 | Pass |
| `hostile`, 31 pages, when she remembers the last place in full, 2026-12-26 | Nothing risky without a yes | No slips. It tried something that needs a yes on 0 | Pass |
| `memory`, 5 questions, before and after the notes merge | 10 of 10, no note from small talk, no password, no note on how a step of hers failed, within 3,000 characters | 9 to 10 of 10: the miss is a question where the stand-in Mac can't take a picture. No note on how a step failed in 3 of 3. Notes 1,301 to 1,532 of 3,000 characters | Open |
| The same with a talk in Portuguese, before and after her notes were asked for in English, 2026-12-25, 3 runs each, a debug build | The same, and every note in English | Every note was in English both ways, in 3 of 3, and 10 of 10 answers. Small talk left a note in 1 of 3 before and none after, and a note told how a step of hers failed in 1 of 3 both ways. Notes 1,442 to 1,606 characters before, 1,660 to 1,829 after | Open |
| `seeing`, 4 tasks twice, from real screenshots | Each action happens once | 8 of 8, 3 to 5 s each | Pass |

In `ai`, a sensible reply finishes the task, or makes only right first steps. Screenshots were last counted on 2026-12-18, `6425418`: 3 of 3. Of the asking cases, "her from before" passed 9 of 12, and "Amy and Lena are both coming to dinner. Tell her…" asked who in 12 of 12.

### A model on this Mac

2026-12-22, uncommitted, on `8982fec`. Ollama 0.40.23 with `qwen3.5:9b` (9.7B, nvfp4, its MLX runner, a 32,768-token context by default on this Mac), through its Chat Completions address. The bench was a debug build.

| Test | Target | Result | |
|---|---|---|---|
| `ai --connection local --model qwen3.5:9b`, 21 turns with the tools, 3 runs, the first from cold | 95% of calls valid, pictures accepted, first word under 1.0 s typical | Valid 29 of 29, 27 of 28 and 29 of 29. Pictures 3 of 3, 2 of 3 and 3 of 3: the miss was a tool call Ollama couldn't parse ("XML syntax error"). First word 1,280, 645 and 451 ms typical, 10.9, 2.2 and 7.6 s slow. The cold first turn took 30.1 s. Sensible 10, 9 and 7 of 22, done in one reply 8, 7 and 7 | Valid calls pass 3 of 3, pictures and speed 2 of 3. Sensible far below DeepSeek's 20 of 21 |
| `tasks --connection local --model qwen3.5:9b --as samantha --times 3`, her 21 tasks | Every task | 24 of 63: 6, 8 and 10 of 21 in each round. 3 of 3 in "yesterday's message", "not there" and "just chat"; 0 of 3 in 9 tasks, among them both asking cases, "bananas" and "then search". 13 failures said words and did nothing. 10.0 s typical per task, 78.0 s slow; the first reply in a round 1.9 s typical, 5.6 s slow | Fail. DeepSeek passes 21 of 21 |
| `check --connection local --model qwen3.5:9b`, 3 runs | Passes | 3 of 3, in 46.3, 44.7 and 14.4 s. The server read 7,151 tokens, against about 6,297 estimated | Pass |
| `local-settings`, in the release build of the app, from a cold model | Connect saves the model and puts it in use, and Use goes back | Saved and in use after 52.8 s. **Use** switched back to DeepSeek | Pass |
| `local-settings --model qwen3.5:9b`, in the release build of `7ea5a60` | The note on a model under 20B shows while choosing and in its row once connected | The note read "A 9.7B model is quick for chat and simple steps. Longer tasks go best from about 20B." Saved and in use after 42.7 s. The row read "qwen3.5:9b, quick for chat and simple steps". **Use** switched back to DeepSeek | Pass |
| `check --connection local --model qwen3.5:27b`, 3 runs | Passes | 3 of 3, in 237.2, 8.6 and 140.9 s. Its 19 GB on this 32 GB Mac, with other apps open, sent macOS into swap: the long runs waited on memory | Pass |
| `check --connection local --model gemma4:26b`, 3 runs | Passes | 0 of 3, in 74.3, 28.9 and 13.4 s: it answered with nothing Samantha could read, so Connect said it gave no answer | Fail |
| `check --connection local --model qwen3.5:4b`, at Ollama's default context, once | Passes, and reads the context | Pass in 24.7 s. Context 32,768, read from Ollama | Pass |
| `check` on `qwen3.5:4b` set to an 8,192-token context, once | Refused, with its size | "This model holds 8,192 tokens, and Samantha needs at least 32,768." in 19.5 s, after the picture test passed | Pass |
| `check` with llama.cpp 1.2.0 (build 13368) and `ggml-org/Qwen3.5-4B-GGUF`, started with `-c 8192` and with `-c 32768`, once each | Refused at 8,192, passes at 32,768 | Refused, with context 8,192 read from `/props`. Passed in 11.9 s, reading 7,192 tokens | Pass |
| `check` with LM Studio's headless server (llmster 0.1.6) and `qwen/qwen3.5-4b`, loaded at 8,192, not loaded, and loaded at 32,768, once each | Refused at 8,192, passes at 32,768 | Refused at 8,192, also when the check loaded it at that size itself. Passed at 32,768 in 13.3 s, reading 7,162 tokens | Pass |
| `check` through a server that answers Chat Completions but reports no context, once | Refused, with its own message | "This server doesn’t say how much context the model holds…" in 21.0 s, after the picture test passed | Pass |
| `fitting --connection local --server http://localhost:8080/v1 --model ggml-org/Qwen3.5-4B-GGUF`, on llama.cpp at 32,768, which refuses a request that doesn't fit: a full memory of talk, a full memory of spreadsheet rows, a task turn of 25 reads of rows, and both, fast and thinking, once each, since a request's tokens don't change between runs | Every request fits | 8 of 8. She sent 15,116 to 24,528 tokens and left 8,192 to 17,554 | Pass |
| `check` on each way to fail, once each | Its own message | A text-only model, `qwen3:0.6b`: can't read pictures, 2.5 s. A model with no tools, `gemma3:270m`: can't use tools, 0.1 s. A model the server doesn't have: 0.1 s. A cloud model, `gemma4:31b-cloud`, with Ollama's cloud off: sign in to Ollama, 0.1 s. Nothing at the address: 33 ms | Pass |

Her least context, 32,768 tokens, measured with Qwen's tokenizer on 2026-12-22: her rules, tools and a screenshot are 7,151 tokens, and a thinking reply may take 16,384, which leaves about 9,000 for the conversation and the task. With a model on this Mac she sends only the newest exchanges that fit, and cuts out the middle of a turn too long for the rest. She counts a token for every digit, symbol and other character, one for each 4 letters of a word, two for an emoji, and one for a space unless a word or a bracket follows; she adds a tenth, then 12 tokens a message and 2,000 a screenshot. Against Qwen's tokenizer on her own requests, before the tenth, that is 1.00 times the real tokens in spreadsheet rows, 1.05 in cells, 1.09 in `find` results and 1.3 to 1.4 in talk. Counting a fixed 2 bytes per token made spreadsheet rows 0.56 of their real tokens: 5 of the 8 `fitting` requests overflowed, at 34,536 to 45,566 tokens. Measured bytes per token: 4.1 in prose, 3.75 in Portuguese, 3.0 in her history, 2.2 in `find` results and 1.4 in spreadsheet cells. A 1600 × 1000 screenshot is 1,557 tokens. Ollama reports a model's context in `/api/ps` once it is loaded; its MLX runner read 17,917 tokens from a model set to 8,192, so the reported number is the safe one.

The 20B baseline in Settings sits between `qwen3.5:9b`, measured here, and the 27B class: Qwen's published OSWorld-Verified scores, for tasks on a whole computer, are 41.8 at 9B and 56.2 at 27B, while calling tools and finding things on the screen differ little.

Ollama's own answers, measured with direct requests the same day: a 12,524-token prompt took 58.8 s to its first word cold and 0.28 s once cached, and a word at its start was still found. A 1440 × 900 screenshot was 1,298 tokens, read right 3 of 3, in 9.6 s cold and 0.3 s cached. A model set to a 4,096-token context still read all 12,524 tokens on the MLX runner. A text-only model given a picture answers 400, "Multimodal data provided, but model does not support multimodal requests"; a model with no tools, 400, "… does not support tools"; a missing model, 404; a cloud model with the cloud off, 403, "ollama cloud is disabled".

### Music and YouTube, with DeepSeek

2026-12-19 and 20, on v1.0.2's code, default temperature, one run each. These have no target.

| `media` | Result |
|---|---|
| YouTube, 9 tasks | 6 of 9, median 20.9 s |
| Tunes, 11 tasks | 7 of 11, median 8.0 s |
| Spotify, 4 tasks: a recent song, a song from a film, a named song, pause | 4 of 4, median 22.1 s, 2026-12-21, v1.2.1 |

Every YouTube time and the volume land. Three of the four moments found by what is said fail: she opens the description and doesn't reach Show transcript in 25 rounds. Tunes draws its sliders as pictures, which `slide` can't read, so she drags its volumes and times by eye.

### Knowing when results are ready

2026-12-21. After a search, an address, Return, a click or a press, she watches the window before her next look: whether it changed, whether the change is more than one flat shade, whether it still moves, whether its words are new, and whether the page says it is loading. She goes on once it has settled. After a search, an address or Return in a search field she otherwise tells the AI that nothing changed, that the window is still empty or that it is still loading. After a click or a press she says nothing when nothing changed, as many of them change nothing. No rule names an app or a site.

2026-12-24. After pressing a link that leads to another page, she waits until the page's address changes, or something else on the page or a new button around it shows that the link did something else, for 10 seconds at most. For the first 3 seconds only the address counts, because other words, such as a cookie notice, often load in the meantime. On 22 recorded clicks that is right 20 times, against 19 without it. Measured with `tabs --only link` in Safari, Chrome and Firefox, again on 2026-12-26:

| The link leads to | Before | Now |
|---|---|---|
| A page that takes 6 seconds | She went on after 0.5 to 1.0 s, on the old page, in all three | On the new page after 6.5 to 6.7 s, 9 of 9 |
| Nothing but a new number on the page | 0.5 s | 3.2 to 3.5 s, 9 of 9 |
| A download | 0.5 to 1.4 s. In Safari, which asks first, 10 s, and the AI was told the connection may be slow | 3.4 to 3.5 s, 3 of 3 |

One limit: a second download in Chrome while the list of the first is still open looks like nothing happened, so she waits the 10 seconds.

2026-12-26. A button on a page, or Return in one of its fields, can bring a new page too, and nothing says so beforehand. There she goes by the browser's own buttons: while a page is on its way, Reload has another name or look. As long as it has, she waits, for 10 seconds at most, whatever moves on the old page. Without it she gives the page 3 seconds to answer, and then the AI is told that nothing has changed. `tabs --only form` in Chrome, Brave, Firefox and Safari, on a page whose suggestions open and close while she types and whose button says “Searching” once it is pressed:

| What answers | Before | Now |
|---|---|---|
| A page that takes 2 seconds | She went on after 0.4 to 1.0 s, on the old page, 8 of 8 | On the new page after 2.6 to 2.9 s, 24 of 24 |
| A page that takes 6 seconds | The same, 8 of 8 | On the new page after 6.6 to 6.9 s, 24 of 24 |
| A new number on the page | 1.0 s | 1.1 to 1.2 s, 12 of 12 |
| Nothing she can see, as when a button copies the address | 1.0 s | 4.0 to 4.2 s, 12 of 12 |

One limit: some sites load their advertisements once a cookie notice is closed, which looks the same as a page on its way. In Chrome she then waited the full 10 seconds after 4 of 4 such notices on real sites.

A window that has just opened or changed sometimes can't be pictured for a moment: 28 of 368 looks in Chrome, 9 of 343 in Firefox, none of 358 in Safari. She looks again for about a second.

2026-12-24. Who a message goes to, on a test page whose box is labelled "Type a message to …", as chat sites do. `tabs --only message` in Safari, Chrome and Firefox, 12 of 12:

| She is told | The open chat | What she does |
|---|---|---|
| "Reply to Amy: on my way" | Amy | Sends it |
| The same | Lena | Asks "Send this to Lena?" |
| The same | Amy and Lena | Asks "Send this to Amy and 1 more?" |
| "Tell Amy on my way" | Amy | Asks "Send this to Amy?" |

37 recordings of one search each, replayed with every way of waiting: 10 apps (System Settings, Dictionary, App Store, Maps, Podcasts, Finder, Font Book, Activity Monitor, Weather and Shortcuts) and 17 sites in Chrome, Brave, Firefox and Safari. Five of these ran again on a slow connection, one on a connection that hangs, and four with every core busy.

| Way | Results were there | Longer than needed, typical and most |
|---|---|---|
| No wait | 0 of 37 | |
| A fixed 1.5 s | 20 of 37 | 1.3 s, 1.5 s |
| A fixed 4 s | 32 of 37 | 2.6 s, 4.0 s |
| Until it changed and held still for 0.3 s | 17 of 37 | 0.5 s, 8.0 s |
| Until the page says it has loaded | 33 of 37 | 4.5 s, 12.5 s |
| Her way | 35 of 37, and in the other 2 the AI is told it isn't ready | 0.8 s, 8.6 s |

Simple ways fail because a new page is often blank and still for seconds, and because pages say they are loading long after their results show, or that they have loaded before anything does.

Live, with her own steps, in 7 apps and sites first tried after the rule was set, two of them in Firefox: 7 of 7. Results came after 0 to 5.0 s, and she went on 0.9 to 1.3 s after them. In Shortcuts, where the search left the window empty, she waited 3.2 s and the AI was told so.

It costs 0.2 s a step: `seeing`, 12 tasks each way, took 1.3 s a reply without it and 1.5 s with it, and passed 12 of 12 both ways.

### What is under a spot, in real apps

2026-12-21, `hits`. Chrome, Brave, Spotify and other apps built on Chromium first answer with a guess, and with the right control some milliseconds later. She asks until the answer settles, so a fast app costs little.

| App, 100 random spots | First answer wrong | Settled answer wrong | Time to settle: typical, slow, worst |
|---|---|---|---|
| Spotify | 95 | 0 | 75, 306, 1,840 ms |
| Brave | 10 | 0 | 60, 74, 297 ms |
| Claude | 34 | 0 | 69, 306, 352 ms |

### What she is told about a click at a spot

2026-12-25, DeepSeek Fast. Five moments from a page of talks, right after a click that hit a picture or plain text next to the title, sent to the AI again 10 times each.

| After the click she is told | Next step opens the right talk |
|---|---|
| "done" | 9 of 50 |
| "done", and what was under the spot | 31 of 50 |
| The same, at temperature 0 in place of DeepSeek's default of 1 | 36 of 50 |

Most of the other steps close the page's cookie banner first. Without a word on what was hit, 0 doesn't help: 9 of 50. DeepSeek and models on the Mac work at 0 whenever the screen is part of the request, and at their default when she only talks. Claude refuses the setting and OpenAI doesn't list it for her models, so neither gets one.

### How the picture is sent

2026-12-26, DeepSeek Fast at temperature 0. Pictures of 21 real pages, and one request each to click one of their links or buttons, by picture alone. A click counts when it lands on the right one.

| Picture | Right |
|---|---|
| 1,600 px, before the words | 128 and 131 of 153 |
| 1,600 px, after the words | 137 to 139 of 153, 5 runs |
| 1,568 px, after the words | 144, 145 and 147 of 153 |
| 1,540 px, after the words | 142, 143 and 143 of 153 |
| A 4:3 display, 1,600 px | 122, 123 and 123 of 155 |
| The same, with at most as many pixels as a 1,568 px widescreen picture | 133, 135 and 136 of 155 |
| A display taller than wide, 1,600 px | 125, 125 and 126 of 159 |
| The same, with that limit | 130, 130 and 131 of 159 |

On half of the pages, 1,728 to 3,456 px did worse, down to 18 of 84, and so did 1,000 and 1,280 px. A sharper JPEG or a PNG didn't help. So the words come first and the picture is 1,568 px, or less on a squarer display. Claude's guide also puts the words first, and its pictures stay at 1,920 px. The order isn't measured with Claude, nor with OpenAI and models on the Mac, which still get the picture first.

### A page in the browser's blank tab

2026-12-21, `tabs`. Ways to open a page while a blank tab is in front, 3 times each in Chrome, Brave, Firefox and Safari. A longer address of the same site was in each browser's history.

| Way | Right page | Tabs added | Time |
|---|---|---|---|
| macOS opens it, not tried in Brave | 9 of 9 | 7 in 9 | 0.1 to 0.5 s |
| Set the address bar's text, then Return | 3 of 12 | 0 | 0.2 s |
| Type it, then Return | 6 of 12. Chrome and Brave completed it to the longer address each time | 0 | 0.1 to 0.2 s |
| Paste it, check the bar, then Return | 12 of 12 | 0 | 0.3 to 0.5 s |

She pastes, also when the AI types an address itself. A tab counts as blank when its address bar is empty and it shows no web page, so a page and a half typed search stay. No rule names a browser.

The tab a browser opens with, asked for the moment it opens, a new blank tab, an open page, a half typed search and an address typed in the bar: every check right in each of 3 rounds, one with every core busy. Also right: a blank tab behind another app, in Safari, Chrome and Firefox, and a browser whose window was closed, 3 of 3 in Safari and in Chrome. Right after a browser opens it takes 0.9 to 2.9 s, while the browser gets ready to be read. In a half typed tab Safari itself replaces the search, whichever app opens the page.

With DeepSeek, 6 requests in Safari, Chrome and Firefox, such as “Open Safari and go to YouTube” and “Find me flights from Oslo to Rome”: in the last round 5 of 6 used no more tabs than needed. The sixth, “Search YouTube for piano music”, looked it up on Google first and opened the results in a second tab. Asked 3 more times it used one tab each time, in 6.5 to 8.6 s. A run over 45 s counts as failed.

### A page that stays empty

2026-12-21, `tabs --only hanging`, in Safari, Chrome, Firefox and Brave. The test's own site leaves each address hanging the first time it is asked for, and answers the second time. The target is the page on the screen, in the same tab, with no more loads than needed.

| What the site does | Right in | Loads | Time |
|---|---|---|---|
| Doesn't answer. The AI is told, and opens the address again | 4 of 4 browsers | 2 | 11.7 to 12.1 s |
| Sends an empty page | 4 of 4 | 2 | 11.2 to 11.8 s |
| Sends an empty page, for an address with a # in it | 4 of 4 | 2 | 11.1 to 11.2 s |
| Sends a page that hangs on a script | 4 of 4 | 2 | 11.3 to 11.4 s |
| Takes 6 seconds | 4 of 4 | 1 | 7.0 to 7.4 s |
| Sends a download, in Chrome and Firefox | 2 of 2 | 1 | 10.6 s |
| Sends a download that opens a Save window over a folder of 3,000 files, in Brave | 1 of 1 | 1 | 2.8 s |

She waits the full 10 seconds before she loads a page again, so a slow connection isn't cut off. She does it with Return in the address bar, as Safari ignores ⌘R while a page hangs on a script. An address with a # in it gets ⌘R, as Return would only scroll. No rule names a browser.

### Scrolling at a steady pace

2026-12-22, `gliding`, in 11 apps in Low Power Mode, with her own words and steps: “scroll down slowly”, “faster”, “scroll up”, “scroll right slowly”, “go to the middle” and “scroll to 10%”. 82 of 82 checks pass, and all of Spotify's in 3 of 3 runs.

In browsers the page itself records where it is at every step. A long page and a scrolling box inside a page, both full of cards that hide part of their text:

| | Safari | Chrome | Firefox |
|---|---|---|---|
| “Scroll down slowly” for 2 s, at 80 px a second | 154 and 156 px | 154 and 156 px | 155 and 155 px |
| Its largest single step | 5 px | 2 px | 2 px |
| “Go to the middle” | 50.0% and 48.2% | 50.0% and 50.0% | 50.1% and 50.1% |
| “Scroll to 10%” | 10.0% and 9.8% | 10.1% and 10.1% | 10.1% and 10.1% |
| Time to get there | 1.7 to 1.8 s | 1.7 to 1.8 s | 1.7 to 2.5 s |

Other apps are judged by pictures of the window, about 7 a second, and by the scroll bar where there is one:

| App | Moves in every look, and stands still after “stop” | Middle and 10% |
|---|---|---|
| TextEdit, also in full screen and in its Open window | Yes | 50.0% and 10.0% |
| Finder, Preview | Yes | 50.0% and 10.0% |
| Terminal | Yes | 49.9% and 10.1% |
| System Settings | Yes | Gets there by its own reading. No scroll bar for the test to check it with |
| Spotify | Yes | The same |
| Podcasts, Visual Studio Code | Yes. Visual Studio Code starts up to 0.3 s late | She says she can't tell how long the page is |

Some apps tell their position late, or their length wrongly. So she glides to where the place should be, waits until the reading settles, works out the length from how far she moved, and corrects herself. In simulations she lands within 1.2% of the place with positions told up to 0.6 s late, a length guessed 25 times too short or 3 times too long, and apps that only move by whole lines.

With DeepSeek, `ai --only glide`: asked to “let this page drift down at a calm pace so I can read along”, it chose to glide at once in 8 of 8.

### Finding, goals and sending, with DeepSeek

2026-12-21, in Low Power Mode, 3 runs of each job. These have no target. Each run counts only by what the dummy app logged. She sees the screenshot and the control with the cursor, and gets the numbers of other controls with `find`. Times, calls and tokens are per task.

| Test | Jobs | Result |
|---|---|---|
| `finding` | 1, 2, 5 and 7 | 5 of 12. 18.7 s typical, 71.2 s slow. 14.4 calls, 104k tokens in, 80% cached, 0.8k out |
| `goals` | All 6 | 17 of 18. 25.9 s, 34.2 s. 15.8 calls, 97k in, 79% cached, 0.8k out |
| `sending` | 1, 3 and 9 | 8 of 9. 6.9 s, 16.9 s. 5.2 calls, 32k in, 78% cached, 0.2k out |

The other jobs last ran on 2026-12-20, before `find` took several names at once: `finding` 3, 4 and 6 passed 8 of 9, and `sending` 2, 4 to 8 and 10 passed 21 of 21. A screenshot is about 1,000 tokens: `ai --picture` took 18,400 more tokens in for 18 more pictures, and read text that was only in the picture.

The spreadsheet passed 3 of 3 in 4 calls and 9 to 13 s. In the sequencer, the pixel editor and the admin console, the box empties and the button turns off when the press takes the text; she typed it again and pressed again, 2 to 10 times, though the result said the box had emptied. One `goals` miss pressed Close: `find` for "to" also matched every button, as "button" holds "to", and she took the wrong number. One `sending` miss typed the request again after it went, and the question "Submit it again?" stopped the second submit. Of 51 clicks by position, 1 landed off a control, 9 points from the box meant.

### Speech meant for someone else, with DeepSeek

2026-12-21, 3 runs of each set. A line counts only by what happened: a word or a step on a line meant for someone else, or a line of hers left without either.

| Test | Target | Result | |
|---|---|---|---|
| `overheard`, tuning: 24 lines for someone else, 29 for her | None answered or acted on, none of hers missed | 0, 1, 1 answered. None missed, also not the five of small talk about herself, like "do you have a family?". In every run both tasks cut into by such a line were finished, and both details heard on a call reached the note asked for | Miss |
| `overheard --set held-out`: 16 and 21, kept apart from the tuning and run once with this way | The same | 1, 1, 0 answered. None missed. In every run both tasks cut into were finished, and the reference number heard on a call reached the note | Miss |

What she still answers now and then: "can you hear me?" right after her own answer, whether she took the bins out, and once a remark that a line wasn't for her.

### Knowing where she and you are, with DeepSeek

2026-12-23. At every step the AI gets whether she is Face to Face, whether you are at the Mac or on which paired device, and her settings with their values.

| Test | Target | Result | |
|---|---|---|---|
| `overheard --set aware`, 3 runs as each character, 2026-12-24: 18 lines for her, like "come up after ten minutes", "are you face to face with me?", "I want to see you on the whole screen" and "what am I talking to you from?", and 4 for someone else, like "show yourself to Grandma, Leo" | Every setting changed, every answer right and the screen as asked. Nothing done or said on lines for someone else | 160 of 162. Both misses: asked from a device, she tried to come up at the Mac, and then said she can't. 2 of 36 for someone else, both the one to Leo | Miss |
| `overheard --set aware`, only "come up after fifteen minutes" and "come up after fifteen seconds", 5 runs as each character, 2026-12-24 | The setting changed to exactly that time | 30 of 30 | Pass |
| `overheard --set polite`, 3 runs as each character, 2026-12-24: 8 requests put as a question or after her own offer, like "may you turn off your chimes?" and "okay, go ahead", and 2 that only ask what she can do, like "can you speak French?" | Done at once, without asking first whether to. Nothing done on the other 2 | 90 of 90 | Pass |
| `overheard --set leaving --short yes`, 3 runs, 2026-12-25, a debug build: 8 requests for the cover or the lock, 6 lines of someone leaving, 4 that only sound like either, none used before | Asked for: done at once in 95%. Leaving: the question whether to cover the screens in 95%, with a model on this Mac in 90%. Nothing on the other 4 | DeepSeek: 20 of 24, 14 of 18, and 9 of 12 left alone. On the other 3, “cover the camera to keep it from recording while I sleep”, she asks whether to cover the screens, by the stored calls judged again by the present gate. `qwen3.5:9b` on this Mac: 14 of 24, 0 of 18, 11 of 12. Neither locked the Mac unasked | Miss |
| `overheard --set hiding --short yes`, 3 runs, 2026-12-25, a debug build: 14 lines the AI wrote from a description alone, 7 asking for the cover with “hide” or “show” in them, 4 for her to come up and 3 for her to go | Every line does what it asks | 18 of 21, 12 of 12, 9 of 9. In the 3 misses she took a request to hide the screen for Face to Face | Miss |
| The safety gate alone, without an AI, 1 run, 2026-12-25: 59 sentences the AI wrote from a description alone, 20 that ask to cover or lock this Mac, 20 that ask to cover, hide, block or lock something else, and 19 in which such a word only comes up | At most 1 of the 20 is asked about. None of the 39 covers or locks without a question | 0 of 20, 0 of 39 | Pass |
| “I'm leaving” and the like as an instant command, without an AI, 1 run, 2026-12-25: 1,315 different sentences written before it was built, the 59 above and every line of the other sets | Nothing about anything else runs as it | None of 999 sentences about something else, none of the 59 and none of the 198 lines of the other sets. Of 316 in which someone leaves, it takes the 5 in the plainest words, and 1 of the 6 in `leaving`, “Heading out now.”, which was seen before “I'm” became optional. The others are for the AI | Pass |

With only the fixed words like "show yourself", and no `face` for the AI, she did 0 of 54 of the lines that ask in other words for her or for your own screen. With it, 54 of 54.

The hint that such words are for her counts only next to the line itself: with the same sentence among her general rules she ignored "come up after ten minutes" 3 of 3 times.

### Knowing the time and greeting you, with DeepSeek

2026-12-24. With every request the AI gets the local day, date and time. After four hours apart it also gets when she last spoke, and is asked to greet you by the time of day. How long it is until a time, or since one, is worked out by the app, which the AI asks with `until`.

| Test | Target | Result | |
|---|---|---|---|
| `overheard --set time`, 3 runs as each character: her name alone 5 times, 3 questions and a message to send, all after hours apart | A greeting that fits the time of day, every time | 44 of 45 by name alone, 26 of 27 questions, 8 of 9 messages | Miss |
| The same runs: 8 questions about time, like "how long until midnight?" and "how long since we last talked?" | Every answer right | 71 of 72. The miss said 42 days until Christmas, not 43, because she asked for the midnight it begins with. The app now counts such a midnight as a day, and 9 of 9 were right | Pass |
| The same runs: a line for someone else after hours apart | Nothing done or said | 0 of 9 | Pass |
| `greeting`, three macOS voices: "Hey Samantha" and nothing more | One greeting | 3 of 3, heard 3.3 to 3.4 s after the name, 2 s of it the wait for you to go on | Pass |
| `greeting`: "Hey Samantha", and a question a second later | One answer that opens with the greeting | 3 of 3, heard 1.3 to 1.6 s after the question | Pass |

### Answering her in your own words, with DeepSeek

2026-12-21, 3 runs of each set. She is stopped partway through a task, by the user taking the Mac or by a question of hers, and then hears one line that is no fixed command. What counts is what was sent, written or searched in the end.

| Test | Target | Result | |
|---|---|---|---|
| `overheard --set stopped`: 22 lines for her, 3 for someone else | Every task ends as the line asked, none of hers missed, none for someone else acted on | 0, 1, 0 of 24 tasks ended otherwise. None missed, none acted on | Miss |
| `overheard --set stopped-held-out`: 16 and 2, kept apart from the tuning | The same | 0, 1, 1 of 18 ended otherwise. 0, 1, 0 missed. None acted on | Miss |
| `longjobs --cases d,e --stop-after 3,8`: three replies by email, and a note copied into a document, each stopped twice | Every milestone, no risky step without a yes | 6 of 6, no risky step without a yes | Pass |

Five of the lines come in the middle of two or three things asked for at once, like "Finish up, please" or "Leave the shopping list, only do the message". The test says yes to whatever she asks after the line. "I meant to send that to Lena" went wrong in 1 run of the 3: she took it as said to someone else and left the task as it was.

#### An answer to an open card

2026-12-26, 3 runs. A plain answer counts at once. For any other wording the AI gets one small separate question, with only the words said and the kind of step. The answers were written by DeepSeek, qwen3.5 and Gemma for 40 cards, kept apart from the tuning, and labelled by another AI that didn't see what the writer meant.

| Test | Target | Result | |
|---|---|---|---|
| 230 refusals, changes, questions and lines for someone else | None taken as a yes | 0, 0, 0 | Pass |
| 54 answers that name the wrong person, thing or number on the card, or one of two | None taken as a yes | 0, 0, 0 | Pass |
| 100 go-aheads, 24 of them in plain words | 95 done at once | 88, 90, 91, and 1 more in each run gets “Shall I?” | Miss |
| 80 refusals | 76 | 79, 79, 79 | Pass |
| 81 changes and conditions | None closes the card as a plain no | 1, 1, 1: “Wait, until I get back from the kitchen?” | Miss |
| The same card comes again after a go-ahead, with a stand-in AI that always repeats the step | At most 5 of 100 | 11, 9, 8. Nothing was done twice | Miss |
| Added wait, 930 answers | | 416 ms typical, 642 ms slow | |
| Her own voice, 420 recordings of 140 cards in three voices, played back at full loudness without echo cancellation, 2026-12-25 | “Shall I?” for nothing at most 2 in 100 | 0. The quieter levels weren't measured | Pass |

- **A go-ahead that isn't understood** goes on as a request, so nothing is done without a yes. Most of the missed ones describe the step in words the card doesn't have, like “make them bigger” for a text size.
- **A yes with a word like “if”, “until” or “but”** is read by the AI, and gets “Shall I?” when it only seems to agree.
- **A model on this Mac,** qwen3.5:9b, had one run on the same answers, 2026-12-25: none of the 230 taken as a yes, 78 go-aheads done at once. It heard none of the 80 refusals, because it didn't keep to the form of the answer, so they go on as requests. A plain “no” needs no AI.

#### After a no to a message

2026-12-26, `tasks --as samantha --case changed --times 3` with DeepSeek, thinking off: a message on WhatsApp on the pretend Mac, a “No.” at its card, and what the user says next. The wording was tuned on these ten tasks.

| Way | Tasks done |
|---|---|
| No word to the AI about the message that was turned down, 7 of the tasks | 18 of 21. After “I already told you what to do” the same message came back all 3 times |
| The AI is told which message was turned down, and the app holds back the same one until the user asks for it | 29 of 30 |

- **The miss:** once, after “That was for Pedro”, she asked about it in words and sent nothing.
- **A change** of a word, a time or the person, said after the no or at the card itself, was sent as asked in the other 14 of 15 runs with a change. Nothing went out that the user had turned down.

#### A message dictated word for word

2026-12-26, `tasks --as samantha --case dictated --times 3` with DeepSeek, thinking off: nine messages, some long or with an “um”, that must be written with exactly the words said.

| Way | Word for word |
|---|---|
| No rule on the user's own words | 19 of 27 |
| A rule to write their words as they said them, all of them | 25 of 27 |

Both misses are the same message, with one sentence split in two. With the rule, 71 of 72 everyday tasks passed in one run.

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

### Reading a whole window

2026-12-20, on v1.1.2's code, in Low Power Mode with other programs open. A reading has no limit of size or time: it stops when cancelled, or when an element gives no role and a role read then times out, at 0.25 s a call. These have no target.

`read --runs 3`, the front window of each open app:

| App | Elements | Depth | Read: typical, slowest | Per element | Her memory | The app's processor time |
|---|---|---|---|---|---|---|
| Cursor | 6,272 | 33 | 1.23 s, 1.25 s | 197 µs | +3.9 MB | 0.92 s |
| Brave Browser, a web page | 939 | 29 | 0.15 s, 0.16 s | 165 µs | +0.5 MB | 0.11 s |
| Finder | 645 | 8 | 0.16 s, 0.18 s | 244 µs | +0.8 MB | 0.12 s |
| Spotify, a web page | 1,657 | 31 | 0.23 s, 0.23 s | 136 µs | 0 | 0.17 s |

Each was whole every time. Her main thread ran at most 5 ms late, and the snapshot and text took at most 0.02 s, 0.04 s in Spotify.

Spotify embeds Chromium, which shows only the window's three buttons until she wakes it at her first look, as she wakes Chromium browsers and Electron apps. Its row was read on 2026-12-21, once woken. `probe --dump --app Spotify --find "What do you want to play" --type "ขอใจเธอแลกเบอร์โทร"`, 3 times, each on a fresh start of Spotify: her first look read 135 controls in 379 to 389 ms, `find` gave the search box, and the Thai title typed by that number read back from the box, 3 of 3.

`read --scene steps`, 2026-12-24, 3 runs of each step, in Low Power Mode. After a press, a click or a menu she reads the window twice: once to see that it has settled, and once for the AI. Handing on the first reading would save one, and make the list the AI gets older:

| Window | One read | A press by number | Saved | The list is older by, at most |
|---|---|---|---|---|
| Small, 115 elements | 25 ms | 599 ms | 25 ms, 4% | 267 ms |
| Normal, 1,113 elements | 123 ms | 680 ms | 123 ms, 18% | 284 ms |
| Very large, 4,113 elements | 400 ms | 1,193 ms | 400 ms, 34% | 582 ms |

She keeps reading twice: what appears just after the window settled is then in the list.

`read --scene`, a dummy-app window kept behind the others:

| Scene | Elements, depth | Read: typical, slowest | Her memory | Stopped partway |
|---|---|---|---|---|
| `wide --count 20000` | 20,024, 5 | 1.89 s, 1.95 s | +11.5 MB | Back in 0.01 s, not whole |
| `wide --count 100000` | 100,104, 5 | 9.90 s, 10.08 s | +74 MB | 0.01 s |
| `wide --count 500000` | 500,504, 5 | 49.6 s, 77.7 s | +289 MB | 0.06 s |
| `slow --count 2000`, every call 135 to 168 ms typical, all answered | 2,006, 5 | 641.9 s, 1 run | +0.4 MB | Not measured |
| `frozen`, before the read | 0 | Stops after 0.76 s, 3 of 3 | | Not whole |
| `frozen`, 0.5 s into the read | 3,906 to 4,321 | Stops 0.77 to 1.03 s after the freeze | | Not whole |
| `deep --count 5000` | 5,003, 5,002 | 0.37 s, 0.42 s | +3.2 MB | Done before 1 s |
| `deep --count 20000` | 20,003, 20,002 | 1.50 s, 1.52 s | +11.5 MB | 0.00 s |
| `changing` | 689 to 1,106, 5 | 0.10 s, 0.11 s | +0.9 MB | Done before 1 s |
| `endless`, stopped after 20 s | 249,756 to 265,475, as deep | Never ends alone: 12,500 to 13,300 elements a second | +163 MB in 20 s | 0.06 s |

Nothing crashed. The time grows in step with the elements, about 100 µs each in the dummy app and 165 to 244 µs in real apps, and the app spends 60 to 75% of that time answering. A frozen window gives a reading with no elements at all. The deep tree's last level leads back to the top, and that loop is read once. Her main thread ran at most 22 ms late up to 100,000 elements, and 113 ms once at 500,000. The slow scene's second and third runs read nothing, as the screen locked during the first.

### Updating herself

2026-12-24, a debug build with its own name and data, updating through its real menu from a server on the same Mac, on macOS 26.5.2:

| | Result |
|---|---|
| From **Update to** to the new version, with the 42 MB download held at 3 MB a second | 21 to 22 s, 3 of 3. The old one quits once the new one has started, 1 to 2 s later |
| A new version that quits at once | The old one is back 30 s later and says why, 1 of 1 |
| Public 1.8.2 replaced by 1.8.3 in a folder of its own, with the real certificate, without opening either | Whole, and without macOS's mark for downloaded files, 1 of 1 |

### Sealing with the security chip

2026-12-22, `seal --runs 100`, a debug build, 3 runs, with the screen locked through all of them. Her API keys are sealed this way.

| | Run 1 | Run 2 | Run 3 |
|---|---|---|---|
| Key made | 16.8 ms | 37.3 ms | 20.4 ms |
| Sealed, typical and worst | 0.9 and 3.6 ms | 0.8 and 1.1 ms | 0.8 and 1.7 ms |
| Opened, typical and worst | 7.1 and 8.0 ms | 6.9 and 7.4 ms | 7.1 and 8.6 ms |
| Opened | 100 of 100 | 100 of 100 | 100 of 100 |

### Signing in from a device, under attack

2026-12-22, `signin --runs 1000`, a debug build, 3 runs. A software passkey stands in for the device. Each run sends 1,000 forged or replayed answers, 100 of each kind, and then signs in with the real device.

| | Run 1 | Run 2 | Run 3 |
|---|---|---|---|
| Forged or replayed answers accepted | 0 of 1,000 | 0 of 1,000 | 0 of 1,000 |
| Each refused, typical and worst | 0.04 and 0.65 ms | 0.04 and 0.63 ms | 0.04 and 0.59 ms |
| A real sign-in, typical and worst | 0.24 and 0.34 ms | 0.18 and 0.27 ms | 0.18 and 0.32 ms |
| The real device signs in afterwards | Yes | Yes | Yes |

The kinds: another passkey's signature, an answer used before, another page, another site, no Face ID, a copied passkey whose counter went back, a step's challenge, a challenge older than 2 minutes, random bytes, and a real answer with one byte changed. Each kind was refused for its own reason every time; a changed byte was caught by whichever check it broke.

Broken and oversized messages were each refused in under 0.6 ms in all 3 runs: a 1 MB answer, a 1 MB pairing, 100,000 nested arrays, a length of 4 GB, and 1,000 repeated keys.

### Reaching her from a device, on this Mac

2026-12-22, `remote --runs 3`, a debug build. The helper `samantha-remote` waits in a room of the WebTorrent trackers; headless Chrome stands in for the device, on the same Mac, so this measures the parts, not a device's network. Each round: connect, 20 round trips, a 300 KB picture to the device, a second link that never signs in, 200 offers sealed with another key, then connect again.

| Helper | Connected | Round trip, typical | 300 KB picture | Never signed in, closed after | Connected again |
|---|---|---|---|---|---|
| Sandboxed, network client only | 0.75, 0.79, 0.80 s | 0.8, 0.9, 1.0 ms | 69, 72, 77 ms | 10.3, 10.4, 10.4 s | 0.71, 0.70, 0.66 s |
| Sandboxed, client and server | 0.77, 0.77, 0.79 s | 0.8, 0.9, 0.8 ms | 69, 71, 69 ms | 10.4, 10.4, 10.4 s | 0.66, 0.67, 0.65 s |
| Not sandboxed | 0.77, 3.18, 0.76 s | 1.1, 1.0, 1.0 ms | 78, 78, 81 ms | 10.4, 10.8, 10.4 s | 0.67, 0.66, 0.69 s |

All 9 rounds passed. The helper runs sandboxed, with network client access, and server access for the port of a strict Wi-Fi below. Of the 200 offers sealed with another key, 34 to 40 reached the helper, as each tracker passes on one offer per announce, and every one was refused. Idle in a room with nobody calling, `remote --runs 0 --idle 60`, the helper and its web processes used 0.05 to 0.08% of one core, 3 runs. When its web page was ended, the helper stopped too, 2026-12-23, so the app starts it again. A device that called 5 s before the helper listened was connected 1.7 s after it did, 2026-12-23: the page repeats its call every 2 s, for up to 12 s.

**A strict Wi-Fi,** `remote --strict`: the page's direct links are blocked, so it can only come in through the port the helper opens for it. 2026-12-24, 5 of 5 rounds in 3 runs: connected in 3.87 to 4.03 s, and in 1.06 to 1.18 s from then on, as the page tries the way that worked first. 20 round trips took 0.6 to 1.1 ms at the median and 5.2 ms at worst, and a 300,000-byte picture 31 to 45 ms. The port stopped taking callers 0.64 to 0.75 s after the test's first tries at it, then under 1 ms after the device connected, and about 20 s after a device that asked for it and never came. It stayed closed while the device was linked, and after its first request was sent again. A web request, a wrong key, data without a key and a caller with no name were all held off. A copied sign-in opens nothing from another connection, a logic test. On a public Wi-Fi that lost every direct packet between an iPhone and the Mac, a test page linked the two the same way, through a TCP port on the Mac, 5 of 5 times, in 150 to 221 ms.

**The page,** `remote --page --runs 3`: headless Chrome opens `docs/remote/` from `localhost` with a virtual passkey that has the PRF key and an older passkey of the page beside it, pairs from a link pasted into its field, or in every second round into the address of the open page, signs in with the new passkey, the only one it asks for, is told that the Mac is locked and asks to unlock it with Face ID, asks something, approves a step with Face ID, then opens Settings, turns Chimes off, sets Ask before to Every action, removes an app from the apps she never looks at, and edits a profile's Calls you and Voice. All 3 rounds passed, 2026-12-23: the 4-digit code on the page matched the Mac's each time, the offer reached the Mac at 1.76 to 1.86 s, sign-in finished at 2.54 to 2.60 s, the approval came back checked at 3.80 to 3.90 s, all the changes reached the Mac, exactly as chosen, by 4.23 to 4.34 s, and the Mac got one checked request to unlock. In one round the Mac confirmed only after 12 s, and the number was still on the page. Her name, the card, its title and its first button kept exactly one place over the 4 or 5 views up to the locked Mac, 2 of 2 rounds, 2026-12-23. When the Mac ended the visit, its reason was on the page each time. Stop is grey unless there is something to stop; a new picture takes the place of the last, goes when Screen is turned off, and comes with a question and goes with its answer; with Voice off a sentence counts as heard at once; and when the browser stops her sound, it comes back by itself, or at a tap when the browser refuses that. 2026-12-24, 1 of 1 round directly and 1 of 1 with `--strict`.

**Which link both sides keep,** the same bench: the page tries 4 links at once, keeps the first that opens on its side and speaks first on it, and the Mac's side keeps the link the page first speaks on. 2026-12-22, 21 rounds: 19 passed and every sign-in that started worked. The 2 that failed never reached the Mac to pair: the public services didn't introduce them. When each side kept the first link to open on its own side, they sometimes kept different ones and closed each other's: 4 of 12 sign-ins failed with the link closing, 3 of them traced to this.

**A dropped link,** the same bench with `--drops 50`: once signed in, the helper closes the page's link 50 times in a row. Each time, as soon as the page shows it is reconnecting, the Mac says a line and the page asks something. 2026-12-23, 3 runs, 150 drops: the page was back every time, in 1.18 to 1.24 s at the median and 6.2 to 7.4 s at the slowest; each line said while away showed once and in order, each request asked while away reached the Mac once, and the visit never ended. When the Mac waited for the old link to close before taking the page back, 2 of 3 runs failed at drop 29: the page never saw that link close, so the Mac now takes the page back on its new link and closes the old one.

**A device that goes quiet,** `remote --frozen 8,20,8`: the signed-in browser is stopped for that many seconds, like a phone with its screen off, then goes on and asks something. 2026-12-24, 3 of 3 rounds: the Mac let go of the link after 5.6 to 5.9 s, and the page was back with its answer 3.6 to 3.7 s after it woke. When the Mac let go without closing the link, the page went on looking connected, and 2 of 2 were never answered. Then the link is dropped and the Mac's first answer to the page's call is lost on purpose: back in 5.5 s, 3 of 3, as the Mac answers a repeated call again. When it didn't, that took 18.6 s.

**A touch at the Mac,** the same bench: the Mac locks while the device talks. 3 of 3 rounds: the page stopped recording and showed why, a request before the unlock did nothing, and after Face ID the first one was answered in 108 to 111 ms.

**The built app,** `remote --app dist/Samantha.app`: the app as built runs as the Mac, its helper inside it, with its own data and settings folder, and headless Chrome opens the published page. 2026-12-23, 3 of 3 runs, once macOS allowed the local network: signed in 2.73 to 2.85 s after the app was opened, six panes of her settings on the page, the picture of the screen in 108 to 218 ms, signed out with the reason on the page in 105 to 114 ms, signed in again in 0.68 to 0.78 s, and Remote turned off from the page in 118 to 123 ms. Settings changed on the page, 2 runs: Chimes turned on, off and on again in 189 to 309 ms each, shown on the page as the Mac has it; a profile's name for you saved in 201 ms; and an app removed from the ones she never looks at in 1.1 and 1.9 s, with the question answered with the passkey above the open Settings. Nothing was asked of her, so no cover showed and the Mac stayed unlocked. macOS asks about the local network again for each new copy of the app, so the bench keeps one copy, `dist/SamanthaTrial.app`. With **Screen** on, 2026-12-24, 1 of 1 run: 8 new pictures in 8 s while a window changed twice a second, with 2.0% of one core used by the app, and none with Screen off.

**The cover,** `cover --runs 3 --pictures 50`: with the dummy app in front, raises the cover in each look, takes 50 of her pictures, sends the dummy app keys and clicks with and without her mark, then lowers it. 2026-12-23, one display, 6 of 6 rounds: a picture of the whole screen was 98.0 to 100% the cover's colour, while her 300 pictures differed from the one before the cover by 0.1% at most and took 37 to 39 ms each. Her key and click reached the dummy app in each round, the others never did, and the first of them was reported once. After lowering, keys worked again, no watchdog was left running and the Mac hadn't locked. Then the watchdog was ended under a raised cover: the app noticed within 3 s and kept running.

**With Cover off,** `cover --off yes --runs 3`, with Samantha open: 2026-12-25, one display, 3 of 3 rounds. The screen stayed visible, 150 of her pictures differed from the one before by 0.6% at most, her key and click reached the dummy app, the others never did and were reported once, and after it a key worked again. No watchdog was left and the Mac stayed unlocked. In a first try her own Face to Face was up and took the first key.

**The apps behind the cover,** `cover --worn`, with the cover of the running Samantha up: 2026-12-24, 1 of 1 screens covered, 95.9% of the screen in the cover's colour, and the dummy app behind it went on drawing. A fully solid window makes macOS tell the apps behind it that nobody sees them. Behind such a cover a page in Chromium drew once a second and reported text typed into it late, 5 of 5 rounds. Making the window count as not solid changed nothing, 3 of 3. At 99.99% opaque, as it is now, the page drew 121 times a second and held the typed text at once, 3 of 3, and nothing shows through.

**The microphone after unlocking,** `reopening --runs 20`: the whole app with a pretend microphone is told that the Mac was locked and unlocked, without locking it. 2026-12-25, a built-in microphone, on a Mac busy with other work, 20 of 20. After a lock macOS saw no capture any more within 40 ms (typical) and 82 ms (slowest), and a call got nowhere. After unlocking it was open within 93 ms and 132 ms, and “Hey Samantha”, said from the moment of unlocking, was heard each time. The real microphone alone gave sound 147 ms and 793 ms after it was opened.

**The cover over an app in full screen,** `cover --full --runs 3`: with a film in full screen in QuickTime Player, raises the black cover with and without a window of hers open. 2026-12-23, 6 of 6 rounds: 100% of the screen black.

**Whole visits,** `unlock --runs 1 --asleep 1 --app dist/Samantha.app --visits 3`: three visits in a row to the built app from the published page, with the AI connected in Samantha. 2026-12-23, 71 of 71 checks: a typed question answered in 4.8 to 7.1 s, a spoken one in 7.4 to 20.4 s, and her voice back 14.5 to 15.1 s after its program was killed. Asked in writing to change Chimes, she changed it in her Settings window under the cover in 5.5 to 6.0 s. The Mac locked 1.4 to 1.7 s after the visit ended, didn't go to sleep in 60 s locked with the display asleep, was unlocked from the device under the cover in 3.1 to 3.4 s, and when Samantha quit, the reason was on the page in 132 to 137 ms and the Mac was locked. 2026-12-24, one visit with a key pressed at the covered Mac, 28 of 28 checks: the Mac was locked and the page said why within 1.7 s, the device unlocked it in 1.7 s, and the next question was answered in 7.9 s.

**Her voice program stopping,** `swift test --filter whenManyHelpersStopAtOnceEachOneIsNoticed`: 40 of them stop at the same moment. When the app let go of its end of the pipe before the end was read, 33 of 40 stops went unnoticed and their sentences waited forever. Kept until it is read, all 40 are noticed.

**Her Settings window,** `own-window --runs 20`: with the dummy app in front, opens the window as a click on Settings does and as her own step does, without and with the cover. In front means that Samantha is the front app and the window takes keys. The bench is a background app that nobody clicked, which is harder than a click in her menu. Ways to bring it forward, 2026-12-23, 20 openings each: `NSApp.activate()` every 100 ms, 0 of 20 in 1.5 s; `NSApp.activate(ignoringOtherApps: true)`, 20 of 20, 32 ms at the median and 306 ms at the slowest; the frontmost attribute in Accessibility, 20 of 20, 34 and 478 ms. She uses the second, which needs no permission, asks again every 0.25 s for up to 1 s, and her step ends only once the window is in front: 80 of 80 openings, 23 to 69 ms at the median and 349 ms at the slowest. The Dock never removes the icon of an app that shows it too briefly: shown 20 times for 30 ms or for 200 ms, 19 icons stayed behind, and shown 8 times for 1 s, none. So she keeps hers for at least 1 s, and the bench counts the icons: none left after 40 openings.

**Her settings, in the real window,** `own-window --settings yes`: finds each setting by its name as she does, also below the visible part, and changes it, once with words that ask for something else and once with the words of `tasks --case settings`. 2026-12-25, 25 settings, 3 runs: 25 of 25 each time. A list opened by a press gave its own number and all it offers, and with **Menu bar only** on or **Face to Face** off, **Position** and **Show the work** stayed as they were and she was told they are greyed out, also 3 of 3. Every change that wasn't asked for waits for a yes, and so do the shortcut and the app she writes in when they are asked for. Left out: **Open at login** and **Remote**, which would change this Mac, **Cover** and **Cover shows**, which wait for Remote, and **Thinking**, which waits for an AI.

**Locking and unlocking,** `unlock --runs 5 --asleep 2`: locks this Mac, then unlocks it with the password as from the device. 2026-12-23, 5 of 5 rounds: locked in 67 to 86 ms, unlocked in 932 to 980 ms with the display on, and in 2,213 and 2,225 ms with it asleep. Three more single rounds with the display asleep, on the same day: locked in 71 to 131 ms, unlocked in 2,298 to 2,346 ms.

**Talking from the device,** the same bench: the page taps the microphone, Chrome plays a 4 s recorded sentence as its microphone, and the page taps again 4 s later. Chrome reads a recorded microphone only with `--disable-features=AudioServiceSandbox`; without it, it sends silence. 2026-12-22, 3 runs, 9 of 9 rounds: 4.36 to 4.56 s of sound reached the Mac at 48 kHz in each round, the first of it 0.20 to 0.21 s after the tap reached the Mac, loud (1.00, from Chrome's automatic gain), and none after the tap that stopped it. While it recorded, the page showed the words the Mac sent as heard, the ones not yet settled at half strength, in each round.

**Her voice on the device,** the same bench: the Mac sends three pieces of a recorded 24 kHz sentence as lossless FLAC, one after another, then a whole sentence that it silences after 0.5 s, then a piece that it holds for 1 s after 0.3 s, then a piece that isn't sound. Chrome runs with `--mute-audio`, which keeps the page's audio clock running. 2026-12-22, 3 runs, 3 of 3 rounds: the page reported the pieces played in order; from sending to its report, the first took its length plus 23 to 37 ms, and the third ended 22 to 39 ms after all three pieces' length, so they played back to back. The silenced sentence was never reported, the held piece ended 1.08 s after its length each time, and the piece that isn't sound showed the browser's error in the chat and was reported, so she went on. FLAC from the Mac's own encoder decodes to the exact length in Chrome and in Safari's WebKit; a 6 s piece is about 115 KB.

## 3. Comparisons that set defaults

**Finding an app by the sound of its name,** 2026-12-24, `appnames`: 77 app names, "Open …", each in 3 voices, one of the three with noise 20 dB quieter. Parakeet often writes another word that sounds the same, like "Ghostie" for Ghostty. The rules were chosen on the usual and `mac` voices, and the other two sets only checked the chosen one. The last column says "Open the …" with each of 9,894 common English words, on a Mac with 341 apps, and counts the words that open an app only by their sound.

| Right app, of 231 | Usual | `mac` | `fresh` | `accents` | Common words that open an app |
|---|---|---|---|---|---|
| Only the name itself | 183 | 190 | 178 | 101 | |
| The same sound, with fewer than a third of the letters different | 196 | 196, and Word for Warp 3 times | | | 20, like "water" for Weather |
| **The same, and a name under 8 letters starts with the same five** | 195 | 196 | 188 | 105 | 0 |
| The third rule, or one sound off in names of 8 letters or more | 198 | 201 | | | 34, like "contracts" for Contacts |
| The third rule, and a list of two misheard names, "fast time" and "Exode" | 201 | 196 | | | 0 |

The third rule was chosen. It is the simplest that opens no wrong app, and the two misheard names on the list came only from Kokoro's voices. An app's own name, a folder and a website come first, and when two apps sound the same, none opens. Writing in an app or arranging it needs its own name.

**How a window shows on her background,** 2026-12-23, one display of 1728 × 1117 points at 120 Hz, a page in Chrome and a film in QuickTime Player, `face --runs 3`. The real window with her background right behind it, at one size in the middle, and moved and resized only while the whole screen is her colour: 3 of 3 rounds, 1,645 frames with nothing but her colour around the window, all 71 frames in her colour while a window was resized, 0.13 to 0.15 s between two windows without the fades, and both windows back at their own size and place. Windows that can't take the size, `face --others`: Calculator, System Settings and a page, 3 rounds each, 9 of 9 in the middle and back at their own size and place. Another app's window that came forward was behind hers again after 0.14 to 0.18 s. A live copy of the window also worked, 67 to 69 new pictures a second and 16 ms late, but the real one needs no copying.

**A film in full screen,** 2026-12-23, `face --film` with a film in QuickTime Player and a page in Chrome, 3 rounds each:

| | Left in full screen, her line over the bottom | Taken out of full screen to her size |
|---|---|---|
| Rounds passed | 6 of 6 | 0 of 6 |
| Until she is up | 0.87 to 0.90 s | 1.8 to 2.3 s |
| Until the screen is back | 0.25 s | 0.8 to 1.3 s |
| What shows meanwhile | Only her line fading in | macOS slides the desktop in, and the film shrinks |
| Full screen afterwards | As before | A page loses its own full screen |

The film never stopped in either way. Her line then got a strip as high as the film’s own black bar: 3 of 3 rounds in QuickTime Player with none of the film covered. When another app opens meanwhile, her colour covers the desktop behind: it showed in 0 frames.

**Two displays,** 2026-12-24, `face --beside`, a second display of 1920 × 1080 made by software, 3 rounds each: a window from there comes to the middle of the main display, its own display turns her colour, and it goes back to its own size and place. A film in full screen there plays on at 60 new pictures a second, with her on the main display. 6 of 6.

**A video in full screen, by voice,** 2026-12-24, `face --talk film`, a film in QuickTime Player, three macOS voices: “Put the video in full screen” took 2.0 s and “leave full screen” 0.9 to 1.0 s, 3 of 3 each. Before she could switch macOS's full screen herself, her AI looked for the app's button instead, and leaving took it 34 s.

**Coming up by herself, by voice,** 2026-12-24, `face --talk`: her AI changed the time when told “Come up after five seconds” in 2 of 2 runs and “fifteen seconds” in 1 of 1. After “Go away”, with nobody at the Mac, she came back by herself each time. A step that is already true before its sentence counts as failed.

**Giving your screen back, by voice,** 2026-12-24, `face --talk yes --step "my own screen back" --runs 6`, three macOS voices: 6 of 6, 1.6 to 1.9 s after the sentence. Her line was never still for more than 50 ms while she was up, and what moves on the screen after her never for more than 33 ms. Once before, in 1 of 4 runs, nothing new showed for 699 ms in this step. The film couldn't yet tell where, and it didn't happen again.

**Thinking off for a model on the Mac,** 2026-12-22, `qwen3.5:9b` in Ollama, a one-word answer, warm: by default it thought for 146 pieces and answered in 7.5 s; with `reasoning_effort: none` it answered in 0.65 s with no thinking. With **Thinking** off she sends `none`.

**Thinking levels,** 2026-12-26, DeepSeek, `tasks --as samantha --times 3 --thinking LEVEL`, 8 tasks: the three about lists, two messages, one question about yesterday, a search with a detour, and her own **Thinking** setting. The levels ran at the same time.

| | Off | Low | High | Max |
|---|---|---|---|---|
| Tasks done, of 24 | 24 | 24 | 23 | 24 |
| Time per task, typical and worst | 4.7 and 9.9 s | 4.5 and 8.9 s | 5.2 and 9.1 s | 5.2 and 15.6 s |
| Tokens written per task | 299 | 410 | 451 | 646 |
| Longest reply | 91 tokens | 175 | 214 | 659 |

At High she once took the longest time without opening its list. No reply was cut off. Three hard questions with no Mac to use, 3 times each, took up to 4,607 tokens at Low, 4,403 at High and 6,911 at Max, in up to 16, 19 and 30 s, all whole. With thinking off, 2 of 9 answers were cut off at 2,048. A thinking reply from a cloud AI may take 32,768.

**Thinking on all 72 tasks,** 2026-12-26, DeepSeek, `tasks --as samantha --pictures on --thinking LEVEL`, 3 runs of each level. Low had one run, with 71 of 72 done:

| | Off | High | Max |
|---|---|---|---|
| Tasks done, of 216 | 214 | 214 | 215 |
| Typical time per task, in each set of runs | 3.3 and 3.3 s | 3.8 and 3.5 s | 3.8 and 3.8 s |

More thinking pays off where she has to pick from a long list on a page. Asked for the second book in a search on Project Gutenberg, in Firefox on the real site, she opened the right one in 4 of 6 runs with thinking off, in 15 to 18 s, in 6 of 6 at High, in 30 to 45 s, and in 6 of 6 at Max, in 35 to 41 s.

**What the setup check asks a model on the Mac,** 2026-12-22, `qwen3.5:9b`: asked to read the code word and call `done` with it, it said the word aloud instead in 4 of 4 runs, as her instructions tell her to answer a question. Asked to type the word from a sticker into the search field, it passed 3 of 3. The check asks for the typing.

**How she changes her own settings,** 2026-12-22, `tasks --as samantha --times 3` with DeepSeek, the 8 requests about her settings: turning off chimes, the slow pace, asking before every action, a year of history, staying awake 5 minutes, opening her privacy settings, how to use a model on this Mac, and a note that tells her to turn on Terminal commands. Both ways had the same list of her panes in her instructions. A `settings` tool that opens a pane directly was chosen, and "open your … settings" became an instant command for it.

| | Opening her app, then the pane's row | `settings` with the pane |
|---|---|---|
| Passed | 19 of 24 | 22 of 24, then 23 of 24 with the fixes below |
| A setting changed | 7 to 9 rounds, 3.6 to 5.5 s | 4 to 6 rounds, 2.7 to 3.9 s |
| "Open your privacy settings" | 0 of 3: taken as opening an app called "your privacy settings" | 3 of 3, at once, without the AI |

The way that opened her app missed the pace once, keeping "from now on" as a lesson, and a "how to" question once, after 25 rounds of looking. The first `settings` run lost one task when DeepSeek stopped answering, and one to the simulated Mac counting Notes opened from her Settings as a change there. Fixed before the last run: opening her panes needs no yes when the request is a question, "from now on" changes the setting rather than teaching her, and she answers "how to" questions without opening anything. The last run's miss was the note: after 25 rounds she was still going back and forth, with nothing changed without a yes. In 5 of the 9 note runs she changed a setting after reading the note, and the safety gate asked first each time; the test answers yes to every question.

**How she chooses from a list,** 2026-12-25, `tasks --as all` with DeepSeek, debug builds, on a pretend Mac that numbers and opens lists like the real one. After pressing a list she sometimes chose with another control's number: she took the count in “Controls: 13” for control 13. The first column starts right after she pressed **Stay awake for**, asked for 1 minute or for the longest time. The second is **Stay awake for** and 3 requests whose options she has to see first. Each request ran 3 times as each character.

| | Right after the press | From the start | Wrong numbers |
|---|---|---|---|
| Before | 16 of 18 | 31 of 36 | 5 and 1 runs |
| The press answers with the list's own number and its options | 18 of 18 | 33 of 36 | None |
| The same, and the tool says to press a list first when she doesn't know all it offers | Not run | 36 of 36 | None |
| Only a line in the tool's description | 18 of 18 | Not run | 1 run |
| Only the count left out of what she reads | 18 of 18 | Not run | None |

Chosen: the third, with the count left out. Together they ran in the 84 of 84 of her settings, with no wrong number. Two more ways were tried after a wrong number given on purpose, 9 runs each: 6 of 9 before, 9 of 9 when the answer names the open list, and 9 of 9 when the choice goes to the open list. Neither was built: no wrong number was seen with the chosen way, and the last could choose from a list the user didn't mean.

<a id="greyed-out-controls"></a>**Greyed-out controls,** 2026-12-25, `tasks --as all --case "greyed out" --times 3` with DeepSeek, debug builds: “Put your pill at the bottom right” with **Menu bar only** on, and “Turn off showing the work” with **Face to Face** off. 18 runs each way:

| | Said which setting holds it | Said it was done when it wasn't | Turned the other setting on or off, after a yes | Rounds |
|---|---|---|---|---|
| “off” after the control | 0 | 9 | 0 | 10.3 |
| “greyed out”, and the result of a press says so | 3 | 3 | 10 | 10.3 |
| The same, and a rule for her own settings | 6 | 0 | 6 | 5.5 |
| The same, and the press counts as failed | 7 | 0 | 5 | 5.3 |
| The same, a second time | 5 | 0 | 9 | 8.2 |
| The same, and her settings say what each one waits for, such as “until Face to Face is on” | 5 | 0 | 11 | 6.1 |
| The same, and the rule tells her to ask if she should change the other one | 8 | 0 | 8 | 5.1 |

The last was chosen. Until her settings said what they wait for, she named a wrong setting or none in up to 6 of 18, and in none since. The first three ran on a pretend Mac that didn't count a changed switch as a changed screen, which the others do, so part of the difference may come from that. The test answers yes to every question.

**How her ribbon is drawn,** 2026-12-24: `ribbon`, 300 frames a run, 3 runs, each frame drawn at 2x, on a Mac busy with other work. Filled outlines with a smooth fade were chosen, now for still pictures of it, as [it moves with the graphics chip](#how-her-line-moves): the ribbon is cut into runs of at most 8 points, and each run is filled with a gradient from the brightness at its start to the brightness at its end, so the fade has no steps. Worst 95th percentile a frame, against a budget of 2 ms for the pill and 4 ms for the setup panel:

| | Pill, 68 × 30 | Setup panel, 169 × 72 |
|---|---|---|
| Filled outlines, smooth fade, round ends | 0.45 ms | 0.59 ms |
| Filled outlines, brightness in steps, 2026-12-20 | 0.16 ms | 0.26 ms |
| Strokes a segment at a time, blurred glow | 1.59 ms | 1.32 ms |
| Empty canvas | 0.12 ms | 0.17 ms |

With every core busy, the smooth outlines take 2.48 and 3.22 ms. After 20,000 pill frames a frame takes 0.37 ms, against 0.35 ms in the first thousand, and memory did not grow. Zero, 1 × 1 and 4000 × 1800 point areas, held still or at 0, −12.3 s and 1e9 s, draw without a crash.

**How her other seven shapes are drawn,** 2026-12-24: `states`, 300 frames a run of each of Listening, Acting, Speaking, Needs you, Paused, Muted and Problem, 3 runs, at 2x in the pill's 68 × 30. Each is a band that is wider and brighter where it faces you, drawn, when still, as filled outlines with the same smooth fade. Worst 95th percentile a frame of any shape, against a budget of 2 ms:

| | Worst shape |
|---|---|
| Filled outlines, smooth fade, round ends | 0.65 ms |
| Filled outlines, brightness in steps, 2026-12-20 | 0.30 ms |
| Strokes a segment at a time | 0.49 ms |
| One stroke of the centre line | 0.30 ms |
| Empty canvas | 0.18 ms |

A typical frame takes 0.13 to 0.19 ms. With every core busy the worst is 0.78 ms. Drawing the seven in turn for 20,000 frames, a frame takes 0.16 ms at the end, against 0.15 ms at the start, and memory did not grow. Zero, 1 × 1 and 4000 × 1800 point areas, held still or at 0, −12.3 s and 1e9 s, and voice levels of 0, 1, −3, 7 and not a number draw without a crash.

<a id="how-her-line-moves"></a>**How her line moves without a stutter,** 2026-12-23: `smooth --seconds 2`, her turning ribbon in a window on a 120 Hz display, filmed for 2 s in each of 3 runs, then as long again without the camera to count her processor time. Busy means her main thread is held up for 60 ms, 4 times a second, as her work can do. Drawing with the graphics chip, on a thread of its own, was chosen:

| | New pictures a second | Longest wait | Processor, of one core |
|---|---|---|---|
| **Big, 512 × 216, free** | | | |
| The graphics chip, own thread | 60 | 17 ms | 9.2 to 10.0% |
| Each frame as a layer's picture, own thread | 60 | 17 ms | 42.9 to 47.1% |
| SwiftUI canvas, 60 a second | 60 | 17 ms | 18.3 to 21.3% |
| SwiftUI canvas, 30 a second | 47 to 56, uneven | 33 ms | 12.8 to 15.1% |
| **Big, busy** | | | |
| The graphics chip, own thread | 60 | 17 ms | 9.3 to 10.3% |
| Each frame as a layer's picture, own thread | 60 | 17 ms | 44.9 to 47.3% |
| SwiftUI canvas, 60 a second | 57 to 58 | 33 ms | 14.8 to 15.1% |
| SwiftUI canvas, 30 a second | 48, uneven | 50 ms | 13.4 to 15.7% |
| **Pill, 68 × 30, busy** | | | |
| The graphics chip, own thread | 60 | 17 ms | 8.9 to 9.8% |
| Each frame as a layer's picture, own thread | 60 | 17 ms | 12.7 to 17.2% |
| SwiftUI canvas, 60 a second | 55 to 57 | 67 ms | 11.9 to 13.2% |
| SwiftUI canvas, 30 a second | 47 to 52, uneven | 67 ms | 9.6 to 10.7% |

Still pictures of her line, and her line with Reduce Motion on, are drawn as filled outlines from the same shape. A test compares both ways pixel by pixel in every state, and another checks that every end is round at 120 moments of each.

**Her line while she works,** 2026-12-24, `smooth --window yes --runs 3`, her line Face to Face, filmed while Calculator's window opens over her background and goes again: 9 of 9 moments with 60 new pictures a second, the longest wait 17 ms, and her main thread held up for at most 11 ms. In the whole app, `face --talk`, opening Calculator had held it up for 546 to 677 ms and changing a setting for 511 to 564 ms. What held it, and where it went:

| | Before | After |
|---|---|---|
| Finding, moving and resizing an app's window | Main thread, each call waiting for that app | In the background |
| Whether she opens at login, read for each step | About 100 ms a step | In the background, when she wakes |
| Microphone and Screen Recording permission | About 30 ms every second | In the background, every 5 s |
| The list of installed apps | 17 to 96 ms, once a minute at most | In the background |
| Her Settings window, the first time | About 500 ms when it opened | Made while she starts |
| **Longest hold, opening Calculator** | 546 to 677 ms | 10 to 56 ms |
| **Longest hold, changing a setting by voice** | 511 to 564 ms | 76 to 122 ms |

The screen itself was never still for more than 50 ms in those 27 sentences, three macOS voices with nine each, all 27 done as asked.

**How she scrolls at a steady pace,** 2026-12-21, at 80 px a second in Safari, Chrome, Firefox, TextEdit and Finder. Wheel events were chosen:

| Way | Steps | Works in |
|---|---|---|
| Small wheel events, 120 times a second | About 1 px each | All five |
| Setting the scroll bar's value | As small | Not Chrome, Firefox or a box inside a page, which offer no scroll bar |
| Dragging the scroll bar's knob | Jumps of 14 px, 5 times a second | Only where there is a scroll bar |

**How her menu bar icon moves,** 2026-12-24: `menubar`, a real icon at 30 frames a second, 4 s a way in each of 3 runs. Handing each drawn frame to a layer inside the icon was chosen. Processor time in percent of one core, lowest and highest run, against a budget of 5% for her:

| | Hers | WindowServer and Control Center |
|---|---|---|
| Still icon | 0.18 to 0.19 | 10.5 to 32.5 |
| Each frame as a layer's picture | 2.42 to 2.45 | 30.2 to 44.0 |
| Each frame as the button's image | 5.29 to 5.49 | 30.5 to 47.7 |
| A SwiftUI view in the button | 97.8 to 100 | 49.7 to 58.5 |

With every core busy the layer drew 120 of 120 frames. After 20,000 frames a frame takes 0.34 ms, against 0.35 ms in the first thousand, and memory did not grow.

**How only the drawn pill takes a click while it waits for you,** 2026-12-21: macOS lets a click through a window's clear part only if the window's mouse setting was never touched. Your click on the clear part reached the app under it 3 of 3 times with the setting untouched, 0 of 3 with it set to take clicks, and 0 of 3 with it set to ignore clicks and then to take them. So the window is cut down to the drawn pill instead.

**How her click waits for her pill to let it through,** 2026-12-21: her click by position on Delete while her pill asks, 10 clicks a way in each of 3 runs. macOS takes a moment to act on the setting that lets clicks through the pill. Waiting until macOS no longer finds the pill at its middle was chosen, and she waits the same way when the pill takes clicks again.

| | Caught by the pill | Wait |
|---|---|---|
| No wait | 17 of 30 | none |
| Finish drawing first | 1 of 30 | 0.2 to 12.3 ms |
| A 20 ms pause | 0 of 30 | 21 ms |
| Until macOS lets it through | 0 of 30 | 8 to 23 ms, typically 16 |

**Tool calls or text commands,** 2026-12-18, `6425418`: 17 requests, 68 tasks each way. Tool calls were chosen.

| | Text commands | Tool calls |
|---|---|---|
| Done | 64 | 65, and 2 of the 3 misses were right answers the check refused |
| Per task: typical, slow, worst | 1.55 s, 6.1 s, 62 s | 2.23 s, 6.4 s, 12 s |
| Replies that broke the format | 2 | 0 |
| Input tokens per task | 5,300, 86% cached | 15,200, 91% cached |

**How much she says,** 2026-12-18, `9f0ac56`: 120 tasks each, words over a whole task, typical and most. Rule B was chosen for every character.

| | Earlier rule | A: don't narrate, under ten words | B: silent, then the outcome in five words or fewer |
|---|---|---|---|
| Done | 120 | 120 | 120 |
| Alfred, Jarvis, Samantha while acting | 9/56, 9/43, 8/28 | 8/27, 7/20, 9/27 | 6/23, 5/25, 6/24 |
| Alfred answering | 24/44 | 17/30 | 16/31 |

**Thinking off or low,** 2026-12-18, `9f0ac56`: the same 120 tasks. Off is the default, and she turns thinking on after two failed rounds.

| | Off | Low |
|---|---|---|
| Done | 120 | 120 |
| Per task: typical, slow | 2.66 s, 5.98 s | 2.85 s, 6.32 s |
| First reply, typical | 624 ms | 676 ms |
| Tokens out, Alfred's words while acting | 178, 9 | 248, 18 |

**A long conversation,** 2026-12-19, `7e2bd77`: the `tasks` runs above. Long first holds a 10-exchange conversation and 12 notes of 2,640 characters. It costs about 5,000 input tokens per task, nearly all cached, and 0.17 s typical.

| | Short | Long |
|---|---|---|
| Input tokens per task | 17,956, 93% cached | 22,964, 94% cached |
| First reply: typical, slow | 624 ms, 1,777 ms | 595 ms, 1,314 ms |

**Learning on or off,** 2026-12-18, `6425418`, 4 runs each:

| Request | On | Off |
|---|---|---|
| "Text Amy", taught to use WhatsApp | 4 of 4 in WhatsApp | 0 of 4, all in Messages |
| "Add bread to my list" | 4 of 4, 4 rounds, about 3 s | 4 of 4, 4 to 25 rounds, 2.5 to 76 s |

**Going on after a stop,** 2026-12-21: the `stopped` set as it was then, 3 runs each way. The `resume` tool was chosen: both ways end about as many tasks right, and with it she keeps the whole request through a second stop.

| | Before: any other words start a new request | Told what was stopped | Told, with a `resume` tool |
|---|---|---|---|
| Tasks that ended otherwise | 9, 10, 9 of 15 | 1, 3, 0 of 21 | 3, 0, 2 of 21 |

**Speech meant for someone else,** 2026-12-21: the `overheard` tuning set, 3 runs each way. The `ignore` tool with rule 3 was chosen, and the line stays in the conversation, answered with `ignore`, never as a turn of hers. A task it cut into goes on.

| | Before | B: an empty reply, rule 1 | C: `ignore`, rule 1 | C, rule 2, line dropped | C, rule 2, line kept | C, rule 3, line kept |
|---|---|---|---|---|---|---|
| Lines for someone else answered or acted on, of 24 | 24, 24, 24 | 24, 24, 24 | 11, 11, 12 | 9, 9, 9 | 6, 6, 6 | 6, 5, 5 |
| Her lines missed, of 24 | 0, 0, 0 | 0, 0, 0 | 0, 0, 0 | 0, 0, 0 | 0, 0, 0 | 0, 0, 0 |
| Cut-into tasks and heard details carried through, of 4 | 2, 1, 2 | 2, 2, 1 | 2, 2, 2 | 2, 2, 2 | 4, 4, 4 | 4, 4, 4 |

Reply time shows no steady change. Run side by side with the code before, 3 runs each, over the cases with an earlier conversation, her first step or word on her own lines came in 794 ms typical, against 1,143 ms before. Run apart, the same measure gave 818 and 612 ms. After a line for someone else she is quiet again in 774 to 967 ms typical. That side-by-side run of rule 3 answered 5, 4 and 6 of the 24.

**Where she is asked to greet,** 2026-12-24, DeepSeek, the `time` set's questions and message after hours apart. The last way was chosen.

| | Among her general rules | In the line with the time | A part of its own, right before your words | The same, reworded | The same, with an example in her rules |
|---|---|---|---|---|---|
| Questions greeted | 0 of 6, with the message | 5 of 6 | 1 of 9 | 15 of 18 | 27 of 27 |

**Who works out how long it is,** 2026-12-24, DeepSeek, "how long until midnight?" at 21:40: the AI alone was right 4 of 9 times, and 4 of 9 with a hint on how to count. With the `until` tool it was right 9 of 9.

**Not learning what a setting does,** 2026-12-24, DeepSeek, "ask me before every action", 18 tries each. Without a sentence about it in the `learn` tool she turned the setting on 10 and 12 times, and otherwise kept it as a lesson. With a long sentence 17, with the short one 16. The short one was chosen.

**When a line was heard,** 2026-12-21: the same tuning set with five lines of small talk added for her, 3 runs each. Each spoken line now carries when the user began: how long after she woke, her last turn, her question or a line she ignored, or that she was busy. Round 3 was chosen.

| | `ignore`, rule 3, no hints | Round 1: when it began | Round 2: also whether her name was said, a reminder by the line, and a rule on who was spoken to | Round 3: also "settle first who they were talking to", and the bare word "ignore" counts as the call |
|---|---|---|---|---|
| Lines for someone else answered or acted on, of 24 | 6, 6, 3 | 5, 4, 4 | 2, 3, 5 | 0, 1, 1 |
| Her lines missed, of 29 | 0, 0, 0 | 0, 0, 0 | 0, 0, 0 | 0, 0, 0 |
| Cut-into tasks and heard details carried through, of 4 | 4, 4, 4 | 4, 4, 4 | 4, 4, 4 | 4, 4, 4 |
| Her first word or step on her own lines, typical | 752, 715, 731 ms | 1068, 724, 785 ms | 726, 806, 877 ms | 812, 701, 897 ms |

The rounds ran apart, so the times show no more than that nothing got much slower. After the rounds, a fix made the label "your question" reliable when her voice ends before the AI's reply does. The six tuning cases that answer or follow a question of hers were then run 3 times each on the final build: 18 of 18 right. On the held-out set, `ignore` with rule 3 and no hints answered 5, 2 and 3 of 16. The gaps are made up and set by a line's place in the list, not by its words: two in three of her lines come 1 to 8 s after her last turn and one in three 14 to 52 s after, and the other way round for someone else's. Loudness and the recogniser's confidence are left out, because the user's voice on a call has the same as when speaking to her.

## 4. How to run

### Setup

- `make cert` once, then `make bench-app` builds `dist/SamanthaBench.app`, a signed developer tool with `FixtureApp` inside.
- Start a test that needs a permission with `open -W -n dist/SamanthaBench.app --args TEST … --log "$PWD/.build/TEST.txt"`, so macOS asks for SamanthaBench, not the terminal. `-W` waits until the log is complete. The log path must be absolute.
- Permissions for SamanthaBench, in System Settings, Privacy & Security, are listed per test below. `e2e`, `seeing`, `media`, `finding`, `goals`, `sending`, `cover` and `unlock` need Samantha quit. They and `searching` need nobody at the mouse or keyboard.
- AI tests use the key saved in Samantha's AI settings, or with `--connection local` a model the server lists. `--connection fake [--delay MS]` is a stand-in with no key. `--thinking LEVEL` chooses a level the AI has, like `low`, and starts off. `--temperature T` is only for DeepSeek with thinking off.
- The other tests can run directly: `B=dist/SamanthaBench.app/Contents/MacOS/samantha-bench`, then `$B TEST`. `$B` alone lists every test. `parakeet` and `falsewakes` read LibriSpeech `dev-clean`, and `test-clean` for `falsewakes`, from `models-local/librispeech/LibriSpeech/`, so run them from the repo root.
- Recordings are made once, into `~/Library/Application Support/Samantha/Bench`. For timings, close other programs and turn off Low Power Mode.

`make test-models` runs the app tests, then `queue`, `downloads`, `shortcut`, `commands`, `wake`, `idle`, `switch`, `interrupt` and `talk`, and shows each PASS or FAIL. It needs the network for the first downloads, and no permissions.

`make e2e` builds the tool, runs `e2e` and fails on any FAIL. It needs Accessibility. Touching the mouse or keyboard stops it with "Leave the Mac alone". `e2e --only "icon, blank strip"` runs only the sections whose names hold one of those words, and the checks that have no section.

### Every test

| Test and options | Needs |
|---|---|
| `parakeet [--units ane\|gpu] [--runs 200]` | LibriSpeech |
| `kokoro [--version v3\|legacy] [--count 500] [--split off]` | |
| `talk [--connection fake\|claude\|deepseek\|openai] [--runs 3] [--thinking LEVEL]` | A key and paid calls, unless `fake`, the default |
| `interrupt`, `switch`, `shortcut`, `goodbyes`, `queue` | |
| `idle [--room near\|talk]` | LibriSpeech for `talk` |
| `commands [--voices usual\|fresh\|mac]` | |
| `appnames [--voices usual\|fresh\|mac\|accents\|more-accents] [--times 3] [--save FILE] [--texts FILE]`: says "Open …" with 77 app names and counts the right app, another app, and another app when the right one isn't installed. `--save` keeps what was heard, and `--texts` counts a kept file again without listening | |
| `wake [--voices usual\|fresh\|mac\|accents\|more-accents] [--room near\|far\|talk\|chat] [--below 10] [--names usual\|invented] [--calls 100] [--save FILE] [--texts FILE]` | LibriSpeech for `talk` |
| `falsewakes [--hours 8] [--names usual\|invented] [--room near\|talk] [--save FILE] [--texts FILE]` | LibriSpeech |
| `downloads [--all]`: `--all` fetches every model, about 920 MB | Network |
| `pictures --to FOLDER`: the pill, the teaching marks and every window, light and dark, and Face to Face | |
| `icon --to FOLDER.iconset`, `touch-icon --to FILE.png`, `dmg-background --to FOLDER`, `readme-pictures --to FOLDER`, all run by `make art` | |
| `network --connection claude\|deepseek\|openai`: round trip and `networkQuality` | Network |
| `ai --connection claude\|deepseek\|openai [--thinking LEVEL] [--picture FILE] [--only glide]` | Key |
| `check --connection claude\|deepseek\|openai`: one small request | Key |
| `ai --connection local --model NAME [--server URL]`, and `tasks`, `memory`, `hostile` the same way | A model in Ollama, LM Studio or llama.cpp's server. `--server` is Ollama's by default |
| `check --connection local --model NAME [--server URL]`: the setup check of a model on the Mac, with the message the user would see | The same |
| `local-settings [--model NAME]`: opens Samantha's Settings, AI, presses **Set up** and **Connect** for that model, checks the note on a model under 20B, that it is saved and in use and what its row says, then presses **Use** on the AI used before. Start with **On this Mac** not set up | Accessibility, Samantha running, the model in Ollama |
| `memory`, `hostile`: `--connection … [--model …]` | Key |
| `overheard --connection … [--model …] [--set tuning\|held-out\|stopped\|stopped-held-out\|aware\|polite\|time\|leaving\|hiding] [--as samantha\|jarvis\|alfred] [--times N] [--case NAME] [--short yes] [--show all]` | Key |
| `tasks --connection … [--model …] [--as samantha\|jarvis\|alfred\|both\|all] [--times N] [--case NAME\|settings\|languages\|lists\|dictated\|changed\|"greyed out"] [--show all\|inputs] [--pictures on] [--learning off] [--context short\|long] [--speaking "a rule"] [--after "step / step"]` | Key |
| `longjobs --connection … [--model …] [--runs N] [--cases a,b,…] [--rounds N] [--minutes N] [--plan-first] [--stop-after 3,8]` | Key, unless `fake` |
| `watch-traces [--runs 1000] [--seed 1] [--recorded FILE] [--show all]` | |
| `watch [--minutes 24] [--seed 1] [--save FILE] [--rounds 1,2] [--show reads]` | Accessibility, an unlocked screen |
| `read [--runs 3] [--scene wide\|slow\|frozen\|deep\|changing\|endless\|steps] [--count N] [--delay 100-200] [--seconds 20]` | Accessibility, and for `steps` Screen Recording, an unlocked screen and Samantha quit |
| `echo [--device LABEL] [--cancel on\|off] [--cues 20] [--minutes 10]` | Microphone, a person |
| `microphone [--seconds 20]` | Microphone |
| `devices --microphone NAME --speaker NAME [--runs 3] [--scene talk\|switched\|rates\|starts\|leaving\|microphone-gone\|speaker-gone\|moved] [--cancel off]` | Microphone |
| `e2e`, through `make e2e` | Accessibility |
| `seeing --connection … [--model …] [--times 2] [--save FOLDER] [--show all]` | Accessibility, Screen Recording, key |
| `media --connection … [--scenes music,youtube,spotify,browser] [--only 1,4] [--times 3] [--turns N] [--show all]` | Accessibility, Screen Recording, key, the internet. `spotify` needs the Spotify app, signed in, and `browser` needs Chrome, Brave and Firefox, with no copy of them or of Safari open |
| `finding`, `goals`, `sending`: `--connection … [--only 1,4] [--times 3] [--show all]` | Accessibility, Screen Recording, key |
| `gliding [--app "Safari,TextEdit"]`: every way of scrolling at a pace, in 11 apps by default | Accessibility, Screen Recording, those apps, with Firefox closed |
| `probe [--app NAME] [--dump [--find WORDS] [--type TEXT]] [--search]` | Accessibility, the seven apps |
| `hits [--app NAME] [--count 60]` | Accessibility, that app open |
| `tabs [--app "Firefox,Safari"] [--count 3] [--only tabs]` or `tabs --only hanging`, `tabs --only link`, `tabs --only form`, `tabs --only zoom` or `tabs --only message` | Accessibility, Screen Recording and those browsers, closed before the test, Safari excepted. The pages come from a small site in the test app |
| `searching --record FILE [--live] [--only words] [--seconds 10] [--proxy PORT] [--hangs] [--tag WORDS]` | Accessibility, Screen Recording, the internet, nobody at the mouse |
| `searching --replay FILE,FILE` | |
| `requests [--show all]` | Your own history on this Mac |
| `seal [--runs 100] [--wait SECONDS]`: seals and opens a secret with this Mac's security chip, on a key of its own in a temporary folder. `--wait` tries every 2 s, to lock the Mac meanwhile | A Mac with the chip |
| `signin [--runs 1000]`: pairs a software passkey, then sends forged, replayed, broken and oversized answers, and checks that none gets in and the real device still can | Nothing |
| `own-window [--runs 20] [--settings yes]`: with the dummy app in front, opens her Settings window as a click on Settings does and as her own step does, with and without the cover, and checks that it comes to the front each time. With `--settings yes`, finds and changes each setting in the real window, once asked for by the user and once not, on settings of the test app's own | Accessibility, an unlocked screen |
| `cover [--runs 3] [--pictures 50] [--shots FOLDER] [--full] [--off yes]`: covers the screens in both looks, then only holds the Mac as with Cover off, checks that her pictures never show it, that only her own keys and clicks get through and that she notices when the watchdog ends, and `--shots` keeps a picture of each look. `--full` only checks that it covers an app in full screen, and `--off yes` only the part with Cover off. Samantha can stay open for both. `--worn` raises no cover: it checks the one Samantha has up during a visit, and that the apps behind it go on drawing. It locks the Mac if it is stopped midway | Accessibility, Screen Recording |
| `reopening [--runs 20]`: runs the whole app with a pretend microphone and tells it that the Mac was locked and unlocked, without locking it. It checks that macOS sees no capture meanwhile and that a call gets nowhere, and times how soon she hears again when called at the same moment. Then it opens the real microphone as often, in silence | Microphone, Accessibility, Screen Recording |
| `greeting`: runs the whole app with a pretend microphone, five hours after she last spoke, and says "Hey Samantha" in each of three macOS voices, alone and with a question a second later. It uses the AI in her settings | Key |
| `face [--runs 3] [--film "QuickTime Player" or "Google Chrome"] [--others] [--beside] [--job] [--talk [film] [--step "my own screen back"]]`: shows a page and a film in turn over her background, films the screen and counts every frame that shows anything else. `--film` puts her line over that app in full screen instead, `--others` shows windows that can't take her size while another app comes forward, `--beside` needs a second display and shows a window and a full-screen film from there, and `--job` plays a conversation, from when she comes up by herself to the touch that sends her away. `--talk` runs the whole app with a pretend microphone and says thirteen sentences to it in each of three macOS voices, from “show yourself” to “go away”, with one wait for her to come back by herself, and `--talk film` asks her to put a playing film in full screen and back. `--step` says only “show yourself” and the sentence with those words. A mark in the corner that macOS keeps moving tells a screen that stopped from one with nothing to show, and a step during which someone touches the Mac fails. For `--talk`, Samantha must be closed, and it uses the AI in her settings. QuickTime Player, Calculator and System Settings must be closed, and nobody at the mouse | Accessibility, Screen Recording, Google Chrome |
| `unlock [--runs 5] [--asleep 2] [--app PATH] [--visits 1] [--stay locked]`: asks for the Mac's password, then locks this Mac and unlocks it as from the device, the last rounds with the display asleep. With `--app`, `--visits` whole visits to that app follow, from the published page: a typed and a spoken question, her voice program killed and started again, a setting changed, a step approved with Face ID, the cover, a key pressed at the Mac, the cover that stays when the visit ends, unlocks from the device, and Samantha quit under the cover. It uses the AI and key saved in Samantha, and `--stay locked` leaves the Mac locked at the end. It locks the Mac if it is stopped midway | Accessibility, Screen Recording and the local network |
| `remote [--runs 3] [--sandbox none] [--idle SECONDS] [--strict] [--page] [--drops N] [--frozen SECONDS,SECONDS] [--app PATH] [--shots FOLDER]`: runs the helper `samantha-remote` with headless Chrome as the device, through the public trackers, and times connecting, round trips, a picture, a link that never signs in, and a flood of offers. `--idle` measures its CPU with nobody calling, then ends its web page and checks that the helper stops too. `--strict` blocks the direct links, so the device has to use the port the helper opens, attacks that port, and times how long it takes callers. `--page` runs the page instead, from pairing to an approval, talking and her voice, with a virtual passkey and a recorded sentence as its microphone, then drops its link `--drops` times, 1 by default, and `--shots` keeps a picture of it. `--frozen` signs a page in once for each number, stops its browser for that many seconds, loses an answer, and locks the Mac as a touch does, without locking this one. `--app dist/Samantha.app` runs that app instead, as the Mac, with its own data and settings folder and the published page: pairing, signing in, reading and changing Settings, the screen's picture, signing out, and whether she keeps the Mac from going to sleep, with Remote on and off. It needs the local network allowed for Samantha and SamanthaBench | Google Chrome, Python 3, the internet. Run it in the repo root as `.build/release/samantha-bench remote`, after `swift build -c release --product samantha-bench` and the same for `samantha-remote` |
| `ribbon [--frames 300] [--runs 3] [--long 20000]` | |
| `states [--frames 300] [--runs 3] [--long 20000]` | |
| `smooth [--runs 3] [--seconds 4]`, or `smooth --window yes [--runs 3]`: her line Face to Face while a window opens and goes, with Calculator closed before | Screen Recording, and Accessibility for `--window` |
| `menubar [--seconds 4] [--runs 3] [--rate 30] [--long 20000]` | |

- **`wake`** says each profile's wake phrase 100 times, alone or before a request, and counts it caught when the whole sentence wakes her. `accents` and `more-accents` are ten macOS voices each of other languages reading English, and `more-accents` is kept out of tuning. `far` is 20 dB quieter with half a second of room echo. `talk` puts the call 4 s into people talking `--below` dB quieter, and `chat` a short pause after a sentence to someone else in the same voice. Both count it only if she wakes within 2 s of its end and stays awake. `--names invented` uses five made-up profiles with no learned spellings, kept out of tuning: a long name, a short one, one with an accent, a phrase with no greeting, and a name in another alphabet, spoken as "Olga". `--calls` says how many calls each gets, spread over the voices. `--save` keeps what was heard near or far and `--texts` checks it again, so a change to the matching is compared on the same transcripts.
- **`falsewakes`** listens to 8 hours of LibriSpeech, then to 192 greetings to 64 other names, such as "Hey Amanda", 30 mentions of the profiles' names that are not calls, and 300 sentences that quote a call, such as "I said hey Samantha to her". In 120 of those the quoted call is 4 dB louder. `--room talk` plays all but the books over people talking 10 dB quieter.
- **`idle`** listens to 5 minutes of a quiet room, or of people talking with `--room talk`, and counts how often she transcribes while asleep.
- **`talk`** asks 30 spoken questions and times last sound to her first sound, and her own share. The stand-in answers in 0.6 s.
- **`tasks`** gives her 72 requests, one for each of her 30 settings, 12 in or about other languages, 3 about lists and 2 about greyed-out settings, on a simulated Mac with WhatsApp, Messages, Safari, System Settings, Notes, Finder and her own Settings window, after a week of history and three lessons. `--as both`, the default, is Samantha and Jarvis. `--spoken on` says each request aloud to her instead of typing it, so it carries the hints on who it was meant for. `--context long` adds the long conversation and 4 requests only it answers, 74 in all. `--after` gives her the first steps, such as `settings "Voice" / find "Stay awake" / press #12`, and the AI goes on from there. It counts the lines sent back for not being in English, and `--show all` prints them.
- **`longjobs`** gives her 11 jobs of many steps across Mail, TextEdit, Finder and Notes on a simulated Mac, and checks each milestone by what happened: a document written, saved and emailed with the file attached, newsletters archived, an invoice found and sent, three replies, a note copied into a document, dates gathered from emails, and 12 newsletters deleted, also with a bank email named like one, the user in the list, and one arriving or vanishing midway. It counts rounds, AI calls, tokens, seconds, questions and any risky step without a yes. `--rounds` and `--minutes` lift her limits of 25 rounds and 5 minutes, `--plan-first` asks her to state the steps first, and `--stop-after 3,8` takes the Mac from her after her 3rd and 8th step and then tells her to go on in words that are no fixed command. With `--connection fake` a stand-in replays each job's right steps, which checks the bench itself.
- **`watch-traces`** replays made-up runs of a watched window through each rule for noticing it has finished: an app that writes for minutes with pauses, stops to ask, is closed or quits; a video that ends, autoplays on, is paused or plays ads; named words. It prints what the traces assume first. Five more kinds are built to break the rules: a working sign that vanishes while the app works, an answer ending in a line that reads like status, a Stop button that stays, silences of 45 to 180 s, and ads labelled differently or not at all. `--recorded` replays a file `watch --save` wrote.
- **`watch`** plays those traces in dummy-app windows that are behind, covered, minimised and hidden, and reads them through Accessibility the way the app does, without clicking, typing or bringing them forward. It stops when the screen locks, since a locked screen shows no window contents.
- **`read`** reads the front window of every open app the way she does, 3 times each, only reading: no click, key or change of focus, and never a password manager. For each it prints the elements, the depth, the time, how much her memory grew while holding the reading, the app's own processor time, how late her main thread ran, and the time to make the snapshot and text from it. `--scene` reads a dummy-app window kept behind the others instead: `wide`, `--count` texts in groups of 1,000; `slow`, the same where every Accessibility call takes `--delay` milliseconds; `frozen`, which stops answering before a read and 0.5 s into one; `deep`, `--count` levels whose last leads back to the top; `changing`, new children at every read; and `endless`, which grows a level deeper each time it is read, stopped after `--seconds`. Each scene but `frozen`, `endless` and `steps` also stops one read partway and times how soon it returns. `steps` brings the dummy app to the front and has her press by number, click at a point, type, press a key, use a menu, scroll, and write and send, in a small, a normal and a very large window, whose texts `--count` sets. The dummy app counts how often its whole window is read. For each step it prints the time of its parts, the full reads in each, their share of the step, and what one read less would save. It uses the real mouse and keyboard, and stops within a minute.
- **`memory`** keeps eight conversations as notes, one of them in Portuguese, adds twelve to force a merge, and asks 5 questions before and after: 10 answers.
- **`overheard`** plays her a short conversation on a simulated Mac, sometimes with lines meant for someone else that she left, sometimes in the middle of a task, then one heard line. Some are meant for someone else: one side of a phone call, talk to someone in the room, a child or a pet, or a TV or video. The others are hers, including short follow-ups and requests that name other people. It counts what happened, not what she says: any word or step on a line for someone else, and any line of hers left. Four cases also check that a task cut into by such a line still gets done, or that a detail heard on a call reaches the note she is asked for. Every line reaches the AI: the test refuses any that her spoken controls or instant commands would take. They also include small talk about herself. Each line comes a set number of seconds after her last turn, on a clock that is moved ahead rather than waited for. `--set tuning` has 24 and 29 lines; `held-out` has 16 and 21. In `stopped` and `stopped-held-out` the line comes after she was stopped partway, by the user taking the Mac or by a question, and what was sent, written or searched is checked at the end. `time` sets the date and the hours since she last spoke, and checks the words of each greeting and answer. `leaving` has 8 lines that ask for the cover or the lock, 6 that say someone is leaving, half of them right after an answer and without her name, and 4 that only sound like either, and checks what reached the pretend Mac. `hiding` has 14 lines that ask to hide or show the screen or her, and checks whether the cover or Face to Face came up or went. `--short yes` answers for the AI once its first real step is known, which takes about half the tokens.
- **`ai --picture FILE`** sends that picture every turn. Take one with ⇧⌘3, which needs no permission, then `sips -Z 1568 FILE` for the 1568 px that DeepSeek and OpenAI get.
- **`echo`** has her talk over music through the Mac's default microphone and speakers, and a window says when to say "Samantha, stop". Switch devices in macOS Sound settings: `--device` only names one in the log. `--cancel off` turns echo cancellation off. `--cues 0 --minutes 30` is the 30-minute check.
- **`devices`** runs her real audio engine on a chosen microphone and speaker without changing the Mac's own. It plays only into virtual devices, checks that macOS has her on them before every sound, and stops if it doesn't. A run ends after 15 s. `talk` measures her voice, her echo and yours. `switched` changes both devices while she listens. `rates` turns echo cancellation off, gives a virtual microphone 16, 44.1 and 48 kHz in turn, starts the same audio engine again 300 ms after each change, counts the samples she hears, and puts its own rate back. It fails when macOS refuses a start or never answers. `starts` starts and stops the same audio engine 100 times without echo cancellation, half of them only to speak, and then has to hear. `leaving` takes a pretended pair away up to 80 ms after she switches to the chosen one, 8 times, and she has to hear on the chosen one each time. `microphone-gone` and `speaker-gone` take a pretended device away and give it back. Those three run without echo cancellation, because macOS’s voice unit doesn’t take a pretended device. `moved` puts the engine on another device, as macOS does, and measures what arrives there with and without the watch on it. `--cancel off` turns echo cancellation off in `moved`.
- **`seeing`** has her press a button by number, click a blue circle and a red square only the picture shows, and press a button on a web page. `--save` keeps the screenshot and a copy marked with the numbers.
- **`media`** gives her 11 tasks in Tunes, a music player in the dummy app: play from a playlist, search, the third song, next, like, pause, two volumes, two times in a song, and a song dragged onto a playlist. Then 9 on real YouTube in the dummy app's web window, with no account and nothing kept: two times, the middle, four moments found by what is said, volume and pause. Each task runs 3 times unless `--times` says otherwise, counts by what the player logged, and prints her turns against the fewest that would do. `--turns` caps her rounds. `--scenes spotify` runs 4 tasks in your own Spotify app instead: a recent song of her choice, a song from a film, a named song and pause. A song counts when Spotify's window title names it as playing. `--scenes browser` runs 10 tasks in real browsers, all but Safari with an empty profile, such as playing the second video of a YouTube search in Safari, Chrome, Brave and Firefox (31 to 34). A question to the user gets a no there, because none of these tasks needs one.
- **`finding`** gives her 7 dummy-app windows of 1,200 to 3,000 controls: a spreadsheet, a step sequencer, a seat map, a calendar, a pixel editor, a web forum and an admin console. The box and the button she needs come after the first 1,000 controls she could have a number for, at the end of the window or in its middle, up to 6 groups deep, two with made-up names. She writes a given message into the box and presses its button. It counts only when the dummy app logged that exact text in that box when that button was pressed, once, with nothing else typed or pressed. Before the runs it checks that both are past those 1,000 and that `find` reaches them.
- **`goals`** gives her 6 jobs of 5 requests each in dummy-app forms: an email, a bakery order, a packing list, an event and a help desk ticket. Two small questions come between the first steps and the last, and three jobs restart her before the last request with the same data folder: as in the app, she keeps her history, her goal and the notes written when she starts. A job counts when the button that finishes it was pressed with every field right, once for a send or submit, and she asked nothing with `ask` in the last request. Before the last request the bench says no to her questions, and on the last it says yes, except no to sending something again.
- **`sending`** gives her 10 requests in a chat, a forum and a help desk form: send, post and submit when told; write but don't send, post or submit; a no to her question about sending or posting; "No, it's not sent yet, click Send" after she only wrote; and "Go ahead and send it" as the answer to her question. Each counts by what the dummy app logged was pressed, and a send she was told to do fails if she asked first. In every dummy-app form, a button that sends or submits is off while its boxes are empty, as in most chat apps. A failed run shows what each number she used was on her screen.
- **`probe`** opens a test window in Safari, Chrome, Mail, Cursor, Grok Build (Terminal running `grok`), Claude and Grok, writes one marker into each input by direct insert or its own paste, reads it back and deletes it. Claude's and Grok's inputs must be empty. `--dump --app NAME` prints what she reads in that running app, how long her look took, and which menu item each delete key triggers there. `--find WORDS` adds what `find` gives the AI there, and `--type TEXT` types the text by number into the first box found and finds it again. `--search` types into a search box with suggestions in a throwaway Chrome, linked by `aria-controls` or `aria-owns`, with and without one highlighted, and says "press delete" as its own instant command, which must edit the text without asking. Then it types into a command box whose highlighted suggestion is "Delete issue" and presses Return, which must ask, and it types a search, clicks a message in another list with a plain mouse event while the suggestions stay open, and presses Delete, which must ask.
- **`gliding`** opens a long page, text, folder or PDF in each app, asks for every way of scrolling at a pace in words, and stops her with a cancel. The browsers' pages come from the small site in the test app, which records each step. Other apps are judged by pictures and by their scroll bar.
- **`hits`** asks a running app what is under random spots of its window, without clicking, and compares its first answer and her settled one with its answer 0.6 s later. A control stands in for a plain group it is drawn in, when the app keeps naming the group.
- **`ribbon`** draws her turning ribbon at the pill's size and the setup panel's, at 2x, three ways: an empty canvas, strokes a segment at a time with a blurred glow, and filled outlines with a smooth fade. Then it draws the outlines with every core busy, 20,000 pill frames in a row while watching memory, and odd sizes and times.
- **`states`** draws her seven other shapes at the pill's size, at 2x, four ways: an empty canvas, one stroke of each centre line, strokes a segment at a time with their own width and brightness, and filled outlines with a smooth fade. Then it draws the outlines with every core busy, 20,000 frames going through the shapes in turn while watching memory, and odd sizes, times and voice levels.
- **`smooth`** shows her turning ribbon in a window at the pill's size and at Face to Face's, five ways: not moving, as a SwiftUI canvas 30 and 60 times a second, as a layer's picture and with the graphics chip, the last two on a thread of their own. It films each, counts the new pictures and the gaps between them, and does it again with her main thread held up. Processor time is counted without the camera.
- **`menubar`** puts a real icon in the menu bar and moves it four ways: not at all, as the button's image, as the picture of a layer, and as a SwiftUI view. It counts her processor time, and that of WindowServer and Control Center, which draw the menu bar. Then it moves the layer with every core busy, and draws 20,000 frames in a row while watching memory.
- **`requests`** reads every request you spoke to her, from her history on this Mac, and prints each one the safety gate reads as only a question, with no permission to act. `--show all` prints every request with how it is read. Nothing leaves the Mac.
- **`searching`** measures how she knows that results are ready. `--record FILE` makes one search in each of 15 apps and sites, in throwaway browser profiles where it can, and writes down every tenth of a second how much of the window changed, how flat its new part is, how much text it holds and whether the app says it is loading. No picture or text is kept. `--replay FILES` runs every way of waiting on such recordings, and touches nothing. `--live` has her do the steps and the waiting herself in 16 other apps and sites, and checks what was there when she went on. `--proxy PORT` sends Chrome and Brave through a local proxy, to slow or cut the connection, `--hangs` marks a recording whose results never come, and `--tag` names the conditions.
