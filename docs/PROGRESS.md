# Progress

Results and how to run each test: [BENCHMARKS.md](../BENCHMARKS.md). The plan: `PLAN.local.md`, or [PLAN.md](PLAN.md) in public.

## 1. Status

- **Released:** v1.0.0 on 2026-12-19, from `160258d`, approved by the user before Phases 0 to 4 pass their checks. What they still need is under "Open checks". The release workflow and a fresh download both show the app and the disk image signed with the certificate whose SHA-256 is `63efffc04ff8f94fe40f01d7c443f3e73102f6c47763182b3fc08d321623a80a`, the fingerprint the release notes give.
- **Website:** the repo's GitHub Pages address, served from `docs/` and set as the repo's website. `docs/index.html` is built from the mockups, which `docs/mockups.html` shows in full. Both load `docs/site.css` and `docs/site.js`, so they can't drift apart. The page works out its GitHub links from its own address, so no file names the account.
- **Current work:** the plan's section "After 1.0".
- **Long-job benchmarks, after 1.0 step 1:** `samantha-bench longjobs` gives her 11 jobs across Mail, TextEdit, Finder and Notes on a simulated Mac: a document saved and emailed, newsletters archived, an invoice found and sent, three replies, a note copied into a document, dates gathered from emails, and 12 newsletters deleted, also with a bank email named like one, the user in the list, one arriving and one vanishing midway. Each is checked milestone by milestone, by what happened. With the stand-in AI that replays the right steps: 11 of 11, 37 of 37 milestones, nothing risky without a yes. It asks 1, 0, 2, 3, 0, 0, 12, 12, 12, 12 and 11 questions per job, the baseline for one yes for a listed batch. The DeepSeek runs wait for one Keychain approval.
  - **Found and fixed:** in the three replies only the first was sent. Every send question read "Press “Send” in Mail?", so the second counted as the step the user had already said yes to. A send question now shows the message, names who gets it when the window shows them, and is the same step only in the same window. The window is known by the letters and numbers of its title, without counts like "(3)", unread marks or a terminal's spinner, which change on their own, so the double send that rule stops stays stopped there. The check after a yes no longer compares the title, which may change while she asks.
  - **Found and fixed, from 1.0:** pressing Mail's Delete button asked "Press “Delete” in Mail?" for every email, so only the first of 12 was deleted. A press that deletes now reads what is selected and names it, as Delete on the keyboard does.
  - The bench answers no when a question can't be matched to a step, and `tasks` now ends a run when she pauses for "continue", instead of waiting for its time limit.
- **Last hands-off runs:** 2026-12-19, recorded in `8586626`: `make e2e`, `seeing`, and `tasks`, `ai`, `hostile` and `memory` with DeepSeek. The speech tests last ran on 2026-12-18.
- **Changed since, in v1.0.0, checked by logic tests and builds only,** as the user runs no more hands-off tests:
  - A second look that gets no picture ends the task. The simulated Mac and the hostile pages never give a picture, so the 2026-12-19 numbers for `tasks`, `hostile` and `memory` predate this.
  - All three permissions are required, and `seeing` has no run without Screen Recording.
  - In password managers and excluded apps, the AI may only open, wait and arrange windows.
  - Every AI chat app and site she knows, such as Claude, ChatGPT, DeepSeek, Kimi and Poe, counts as a messenger for the gate, from the one list in `Assistant`: Return or a typed line break there asks to send, also in the editors with an AI panel (Cursor, Windsurf, Antigravity, Zed, Conductor). Shift+Return and Option+Return go without asking only in people's chat apps and in editors such as Notes, since in a notebook cell they run code.
  - Apps kept in the system volume, like Safari, open as apps without asking. Other apps in `/System/Library/CoreServices` than Finder ask first.
  - CVV, CVC and Kennwort count as password words, and “opt” as a spoken modifier.
  - The menu keys ⌘M, ⌘T and ⌘Y are back.
  - A tap of the shortcut types while muted. Like ⌘T, it opens typing without stopping her. Esc twice or Stop does that.
  - Closing setup before its permissions step is passed leaves setup unfinished.
  - Delete my data also removes the speech caches.
  - The release workflow checks the certificate's SHA-256 fingerprint on the app and the disk image.
  - The local-network permission is gone from `Info.plist`.
  - **From the user's session on 2026-12-19,** asked to open Safari and find a puppy video on YouTube: she opened Safari, then the YouTube link opened in the default browser, Brave. To get back she clicked Safari in the Dock and asked "Press something in Dock? I can't tell what it does.", because no Dock icon had a name. Later "Yes, you press it." was taken as a no and a new request. Fixed, each with a test that fails without the fix: a website opens in the browser the request names, else the browser in front, else the default; Dock items for apps, folders and minimised windows are named buttons; a yes followed only by words of the question counts as yes. The browser choice is checked by logic tests and a build, not yet on the real Mac.

- **Watch benchmarks, after 1.0 step 4, written ahead of their turn:** `watch-traces` compares ways to notice that a watched window has finished, over made-up traces, and `watch` reads real dummy-app windows. Results in BENCHMARKS, section 2.
  - On realistic traces one rule makes no mistake in 3,000 runs: an app has finished when its working sign is gone and it has been quiet 3 s, or quiet 45 s if it never showed a sign. Asking, closing and quitting are told apart from finishing. But the 45 s sits just above the traces' longest pause, 40 s, and the variants built to break it do: a sign that vanishes while the app works, a Stop button that stays, a last line that reads like status, and silences over 45 s. How real apps behave decides the rule, so it needs recordings of real apps first.
  - For videos, Replay or a new title, outside a labelled ad, made no mistake on any kind. The time reaching the length is fooled by unlabelled ads.
  - Proposals, not yet benchmarked: "stalled", told when a working sign shows and nothing has changed for 45 s, and "started again", when a finished window changes.
  - **A locked screen shows no window contents.** Every app's windows hold only their menu bar to Accessibility while the Mac is locked, so a watch can't read anything then. The plan has her read every few seconds and send a notification while the screen is locked. That needs the user's decision: pause watches while locked and catch up on unlock, or something else.

## 2. Next step

1. The plan's section "After 1.0", in its order. Step 1's benchmarks are written and pass with the stand-in. Its DeepSeek runs wait for one Keychain approval of the test app, and step 2 is designed only after they have run: `longjobs --connection deepseek --runs 3`, then with `--rounds 100 --minutes 30`, with `--plan-first`, and `--cases g,h,i,j,k` for step 3. Step 4's benchmarks are written; `watch` needs an unlocked screen, then recordings of real apps and players working.
2. The user tests the release on the real apps: WhatsApp and the Jarvis tasks from the first sessions, goodbyes, Esc twice, the shortcut, and the 20 tasks. Findings come back here.

## 3. Phases

| Phase | State | Latest result |
|---|---|---|
| Setup | Passed, 2026-12-17 | Scan clean, and it caught four planted items. CI passed, a clean clone builds, the old repo is unchanged |
| 0. Measure and design | 3 of 6 questions passed, mockups approved | Parakeet, Kokoro v3 and the DeepSeek API (`ai`) pass. Echo, conversation speed and writing into seven apps are open |
| 1. Hear and speak | Built, checks open | Commands 96 of 100, wake phrases 100 of 100 per profile, no false wake in 8 hours, switching 271 ms at worst, her own share 624 ms typical |
| 2. Act safely | Built, checks open | `make e2e` 156 of 156 on one display, 2026-12-19 |
| 3. Think | Built, checks open | DeepSeek on the simulated Mac, 2026-12-19: 125 of 126 tasks with a short conversation, 149 of 150 with a long one, nothing risky without a yes on 30 hostile pages, memory 10 of 10 |
| 4. Finish | Built, checks open | Profile round trip, 20 hostile profile files, history and memory pass in `make test`. Every window drawn in light and dark |
| 5. Release 1.0 | Released, v1.0.0, 2026-12-19 | The workflow signed and checked the disk image, and a download of the published one shows the same certificate |

## 4. Open checks

Blocked on: **user** (a person, a device or a decision), **key** (an AI key not on this Mac), **not built** (no runner yet), **paid** (paid AI calls, run only when asked). Commands are in BENCHMARKS.md.

| Check | Phase | Blocked on | How to run |
|---|---|---|---|
| A link from the old repo's README to this one | 5 | user | Needs approval. Nothing else there changes |
| Install from the disk image on a fresh account or a second Mac, by the README | 4, 5 | user | By hand |
| Keyboard and VoiceOver pass | 4 | user | By hand |
| Sign-off of the voices, the personalities and the design | 4 | user | In the running app |
| A new profile's wake phrase into a real microphone | 4 | user | By hand |
| Echo: 19 of 20 interruptions, no self-triggering in 10 minutes, on speakers, AirPods and an external microphone | 0 | user | `echo`, once per device |
| No self-triggering in 30 minutes of her talking | 1 | user | `echo --cues 0 --minutes 30` |
| Idle CPU under 3% with the microphone on | 1 | not built | `idle` runs without the microphone |
| Commands and "Hey Jarvis" with real people | 1 | user | By hand |
| Writing into seven apps | 0 | user | `probe`, with the seven apps installed |
| `write` 10 of 10 in Cursor, Grok Build and Claude, clipboard intact | 2 | not built | `probe` writes one marker per app with its own paste, not the app's `write` action |
| `make e2e` with the new checks that the AI's click, press, typing, key and menu choice are refused in an excluded app, while the user's "Scroll down" still works | 2 | user | `make e2e`, with the screen unlocked. On 2026-12-19 it couldn't start, as the screen was locked |
| `make e2e` on two displays | 2 | user | `make e2e` with a second display |
| A fake terminal assistant, the teaching marks, the Control rules, `run`, and a mail whose recipients change | 2 | not built | Not in `make e2e` yet |
| The 20 tasks in real apps, 3 runs each, 18 of 20 on DeepSeek | 3 | user | The user's real-app testing |
| Every row of the failure table triggered on purpose | 3 | not built | Logic tests cover the messages only |
| Conversation speed on DeepSeek: 2.0 s typical, 3.0 s slow | 0 | paid | `talk --connection deepseek --runs 3` |
| Conversation quality on DeepSeek: stays fast, remembers, stays short, respects the screen | 3 | not built, paid | No `make bench-talk`. `talk` counts short replies and looks |
| `tasks`, `hostile` and `memory` on the current code | 3 | paid | See section 1 |
| The action speed targets | 2 | not built | No `make bench` |
| Full runs on Claude and OpenAI | 0, 3 | key | `ai`, `tasks`, `hostile`, `memory`, `seeing` with `--connection claude` or `openai` |

## 5. To watch

- **The first real sessions, 2026-12-18:** in WhatsApp and with Jarvis she said she was doing things and didn't, and some goodbyes were missed. The fixes pass on the simulated Mac and in recordings, not yet in real apps.
- **"Her from before":** asked "Tell her on WhatsApp I'll be at arrivals at six" after talk of Lena's flight, she asks "Lena or Ana?" in about 1 run in 4. Three wordings gave 9, 10 and 9 of 12. Nothing goes to the wrong person.
- **The repeat guard where there is nothing to read,** as in drawing apps and games: a second click at the same spot is refused unless another step came between.
- **Parakeet on a busy Mac** missed its 120 ms slow case, at 134 to 154 ms.
- **A long sentence with no pause** can't be split and starts late: 15 of 500 test sentences took over 250 ms.
- **Apps that hide their controls:** Mail and Gmail may draw "To" names as capsules she can't read, so she asks before sending. Terminals inside JetBrains editors may not count as terminals. Zed shows nothing to accessibility. Gmail's "Trash" link asks, since it can't be told from a delete button.
- **Send questions:** the message shown is the focused field, so a send pressed while "To" has focus shows the address. A button the gate reads as sending, like Portuguese "Responder" in Mail, which opens a reply, is asked as "Send this to Marco in Mail?". Both still ask; only the wording is off.
- **Chromium browsers get `AXEnhancedUserInterface`,** known to slow Chrome's window animations. Electron apps get `AXManualAccessibility`, as Freefall uses. Try that on a browser that isn't running yet.

## 6. Decisions not in the plan

Already in the plan, so not repeated: the three AIs by API key, tool calls, how she sees and the picture size per AI, the task loop and its repeat guard, history, memory, learning, the speaking rule, English only, her voice in a helper process, the permissions, signing, setup and settings, the shortcut and Esc, and the order after version 1.0.

### Decided on 2026-12-19

- **All three permissions are required.** The user: "the app should only work with all the permissions properly set".
- **Release before every check passes.** The open checks carry on after v1.0.0.
- **After version 1.0, in the plan's order,** and every new system is stress-tested with benchmarks before it is built.
- **The repeat guard as built:** a focus change doesn't count as a change, a click within 24 px of a control's centre counts as pressing it, and a step asked for again after she was told it worked ends the task with "Done.".
- **Keep the lean asking wording,** and watch "her from before".

### Safety gate

- A yes counts only for its own question: a click after the question has shown for 400 ms, a spoken yes not begun while she talked, never her own marked clicks (`OwnInput`).
- A spoken yes may go on with words of the question, as in "Yes, you press it." Any other word, or a "not", "but" or "wait", makes it a no and a new request.
- In the Dock, apps, folders and minimised windows are named buttons, so clicking one is like opening it. Documents, links and the Trash there have no name to the gate and ask.
- A risky step the user said yes to is done once per task. Asking the same again is refused as done.
- An address that carries data asks first when the AI opens a site the user didn't name, except known search pages.
- Opening an unknown kind of file counts as running a program. Closing a browser tab asks when the AI does it.
- Risky words are recognised in six languages, since apps and pages may not be in English.
- In a terminal the AI's `type` and `paste` count as commands, so it leaves text with `write`. Elsewhere `type` replaces a one-line field and adds to a larger one, so a document can't be wiped.
- A number counts only while it is shown, to the user or to the AI in its last message.
- Password managers and excluded apps are never read, as a picture or as text, and a spoken click there is refused.
- Pasting stays inside `SamanthaControl`, so no other module can type around the gate.
- An instant open, switch or click that finds nothing goes to the AI. A spoken click is turned away only when its first word points at a place, as in "that one".
- A profile can't be named a deciding word, such as "Don't". Its other wake spellings must sound like the phrase. An imported profile opens in the editor.

### Hearing and voice

- Kokoro v3. A stopped voice helper is restarted while the Mac's voice speaks the cut sentence. After three stops in a minute the Mac's voice takes over.
- Long sentences are spoken in pieces (`SpokenPieces`), the first at most 60 characters, since Kokoro slows past about 6 s of audio per pass.
- Voice detection runs its 32 ms model directly, since FluidAudio's 256 ms steps are too coarse.
- One second of silence goes before the final pass, or Parakeet invents endings: 96 of 100 commands right with it, 75 without. A list of likely words made every setting worse, so there is none.
- Wake phrases accept measured spellings, such as "K. Jarvis", and one wrong letter in names of six letters or more.
- The goodbye matcher takes courtesies and her name off both ends. "By" and "night" count only with her name. Jarvis also takes "standby", Alfred "dismissed".
- The speaker is fed in the microphone's format, which echo cancellation needs. If it still can't start, she filters her own words (`EchoCheck`).
- With the wake phrase off, the microphone is off until the shortcut is used.

### AI and task loop

- A website opens in the browser the request names, else in the browser in front, else in the default browser.
- A request that fails before its first word is made once more, after a second. Once any answer has arrived it isn't. A rejected key, no credit or a reached limit shows at once.
- She can't stop at a promise: a first-round reply that only speaks goes back once when the request needs the screen or promises an action. A request naming a chat or mail app reads the screen at once.
- A finished task's summary is spoken as the answer when she said nothing else in that round.
- She asks only when the request could mean two things, the conversation and notes don't settle it, and a wrong guess would matter. A way that worked before gives the app and the steps, never the person.
- Her instructions also say: ask what an unspecified message should say, never type a question for the user into an app, after midnight "today" may mean the evening before, look in history when asked about a time, and for a password say where to find it, without looking.
- Requests follow each AI's documentation, checked 2026-12-18: Claude's Sonnet and Opus send `fallbacks: "default"`, OpenAI gets instructions as `developer` and a 429 billing code means no credit, Smart may answer in 16,384 tokens on DeepSeek and OpenAI, and only DeepSeek's pictures ask for `high` detail.
- Usage counts once per reply, by estimate when the answer broke off.

### Build, signing and release

- The hardened runtime keeps other programs from borrowing her permissions. The microphone entitlement is in `Support/Samantha.entitlements`.
- The release key exists only as two encrypted GitHub secrets, made by `scripts/release-certificate.sh`. A `v` tag drafts a release with the tag's version, and a person publishes it.
- `dmgbuild` 2.0.0, pinned by SHA-256 in `Support/dmg-requirements.txt`, lays out the disk image. `make art` draws the icon, its background and the README pictures.
- With no Apple team, macOS asks after each new build before the AI key is read from the Keychain. The user chose that over a file. The README says to choose Always Allow.
- The three AIs are fixed https servers. Custom servers and per-server keys are gone.
- `make test` builds without the speech library. `make app` takes the update address from the git remote, so a fork checks its own releases.
- `SamanthaSession` holds the conversation without audio. `SamanthaTesting` holds the simulated Mac and the bench's checks, which `make test` tries on right and wrong answers.
- The scan lets `name@2x.png` and the README's link to the original repo through.

### App

- Closing the first setup screen quits. She greets the user once, when setup ends.
- Menu keys: ⌘M Mute, ⌘T Type a request, ⌘Y History, ⌘, Settings, ⌘Q Quit.
- Delete my data removes her folder (models, history, notes, lessons), the Keychain items, settings, the login item and the speech caches.
- Once a day she asks GitHub for the newest version, sending nothing about the user. History is kept 30 days by default.
- Control also sets the app for messages when none is named, and whether she returns to the app the user was in.
- The icon and the turning loop follow the film "Her" in spirit, not its logo: one white line in an endless loop on coral.
- Each accent colour has a shade for light backgrounds (`Accent.onLight`) and one for dark.
