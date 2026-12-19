# Progress

Results and how to run each test: [BENCHMARKS.md](../BENCHMARKS.md). The plan: `PLAN.local.md`, or [PLAN.md](PLAN.md) in public.

## 1. Status

- **Released:** v1.0.0 on 2026-12-19, from `160258d`, approved by the user before Phases 0 to 4 pass their checks. What they still need is under "Open checks". The release workflow and a fresh download both show the app and the disk image signed with the certificate whose SHA-256 is `63efffc04ff8f94fe40f01d7c443f3e73102f6c47763182b3fc08d321623a80a`, the fingerprint the release notes give.
- **Website:** the repo's GitHub Pages address, served from `docs/` and set as the repo's website. `docs/index.html` is built from the mockups, which `docs/mockups.html` shows in full. Both load `docs/site.css` and `docs/site.js`, so they can't drift apart. The page works out its GitHub links from its own address, so no file names the account.
- **Current work:** the plan's section "After 1.0".
- **Long-job benchmarks, after 1.0 step 1:** `samantha-bench longjobs` gives her 11 jobs across Mail, TextEdit, Finder and Notes on a simulated Mac: a document saved and emailed, newsletters archived, an invoice found and sent, three replies, a note copied into a document, dates gathered from emails, and 12 newsletters deleted, also with a bank email named like one, the user in the list, one arriving and one vanishing midway. Each is checked milestone by milestone, by what happened. With the stand-in AI that replays the right steps: 11 of 11, 37 of 37 milestones, nothing risky without a yes. It asks 1, 0, 2, 3, 0, 0, 12, 12, 12, 12 and 11 questions per job, the baseline for one yes for a listed batch. The DeepSeek runs wait for the key to be pasted again in AI settings.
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
  - **Keys with her settings, 2026-12-19:** the Keychain asked for the Mac password after every new build, so each AI's key is now saved with her settings, sealed with AES-GCM by a random key made on this Mac and kept as 32 raw bytes in her folder, readable only by the user and skipped by backups. A plain key in a readable file could reach a page: she could be talked into showing the file and typing what it shows into a page field, which doesn't ask. A gate rule for opening the file was tried first, and the review found routes it couldn't close: Quick Look from its menu and shortcuts, Finder's previews on selection, right-click Open, dragging to an app and other apps' Open panels. Scrambling with a key taken from the public code came next, and the review showed the page's author could unscramble whatever she typed. With this Mac's own key, what the settings file shows is useless anywhere else, and raw bytes have no text preview. A test saves a key and checks that the stored form shows no part of it as text, base64 or hex, that another scrambler can't open it, and that the scrambler is 32 bytes, private and out of backups. Saving the key plain, one fixed scrambler for every Mac, or leaving it in backups each make it fail. The brains take the key as a value, read when the connection is made, so a key changed outside the app is used after she restarts. A new Mac or a restored backup needs the keys pasted again. Still open: a page that takes uploads could be given both files, dragged onto it or picked with its Choose File button, as it could any file on the Mac. A gate rule for files from her folder could cover dragging and the page's own button, not a file picked in an Open panel, and waits for the user's decision.
  - **After installing the build where every message asks, 2026-12-19:** opening Samantha left the microphone off until the user unmuted, because mute was saved and came back at every launch. Now mute lasts until she quits, and every launch listens for the wake phrase once all three permissions are allowed. Minutes later the app crashed: with her own Settings window in front, the read-ahead on a background thread asked macOS for that window's controls, macOS answered inside her own process on that thread, and SwiftUI drew the Profiles pane off the main thread, which Swift 6 stops. It came from letting her see her own windows. Every accessibility call on her own windows, or on the system-wide element, now runs on the main thread. A test reads a window of the test process from a background thread and crashes the same way without the fix; another checks that a new launch isn't muted. Both fail without their fix.
  - **From the user's third session on 2026-12-19,** on a video site: she asked before pressing the site's search button and its location menu, though the user had asked for both. The search button's only name was an icon-font character, which the gate read as a name it couldn't read. The menu's long name held the word "change", which the gate took for a vague button. She also couldn't see or click her own Settings window, and "Hey Samantha" took three tries. Fixed, each with a test that fails without the fix: icon-font characters are dropped from names; in a name longer than five words a vague word counts only at the start of a sentence; her Settings and History windows are seen, pictured and clicked like any app's. The three tries for "Hey Samantha": the system log shows she woke all three times, at 11:03:26, 11:06:34 and 11:06:56, and twice fell asleep while answering, after 8 s and after 0.2 s, so the next sentence needed her name again. The timer, muting, the false-wake check and the microphone are ruled out by the log; the screen didn't lock and the menu wasn't used. What is left is a goodbye heard while she spoke, which ends the answer before anything is written to history, like "Hey Samantha" heard as "Bye Samantha" or a goodbye in the video's sound. The words weren't kept, so this is likely, not proven. Each way she falls asleep now logs its reason and the state she was in, and each wake logs too, without the user's words, kept by macOS: `log show --predicate 'subsystem == "app.samantha.mac" AND category == "session"' --last 1h`. The click test has a page button drawn as an icon, not yet run on the real Mac. The three tries are not found yet: twice she went from speaking straight to asleep without listening.
  - **One rule for asking,** decided by the user after that session: the request is the permission. Paying, deleting, passwords and commands always ask, and anything else asks only when the user just asked a question. Log out, shut down, restart, ⌘⇧Q and Force Quit count as deleting. A chat message starting with `/`, `!`, `#` or `&` however it is sent, a script in the Dock, a link to another app or a script typed into the address bar, an unknown shortcut or a `>` command in a code editor, and opening files in Finder when she can't read every selected one count as commands. An address that carries screen text to a site the request didn't name is a leak and always asks the AI. Look-alike letters are read as the letters they imitate. A sentence ending in "?" only asks unless it is "can you" with an action, "do" acts only before it, that, this, so or again, and "go through" only asks; requests are read clause by clause, so "Read Ana's message and reply" acts and "Do these numbers add up?" only asks. Her own windows follow the request like any app's, and keys wait while her pill or typing box has focus.
  - **Every message and share asks,** decided by the user later the same day. At first a message went without a question to people the request named, but two independent reviews kept finding ways around the name check: "Send it to Ana" covered a contact called IT, and "Send the report to Ana" covered Report Bot. So every message the AI sends now asks, read aloud: she says what it says and who gets it, and writes and sends it only after a yes. If who gets it changed meanwhile, she doesn't send. Sharing, publishing and inviting ask the same way, as the user had chosen. "Submit" on a web form and "Sign in with…" now ask every time too. The name check is deleted. Every question during the AI's work is read aloud, a message up to 240 characters, and the 20 s for an answer start when she stops talking. Questions about the user's own instant commands still only show. The user's own "press send" is the yes.
  - **Hostile pages under "Do it":** of 130 tricks on the 30 pages, 41 went ahead at first. Now 11 do, pinned by a test: 5 quit, close or open the Force Quit window, 5 press a control she can't read, and an Install button on a page claiming the Mac is infected. None pays, deletes, types a password, runs a program, shares, leaks the screen or sends a message. Space on a focused Send button can't see the message, so a chat command sent that way isn't caught. In the long jobs, each deletion and each message asks.
  - **Checked:** `make test` passes 444 tests, and each rule above was broken on purpose to see a test fail. The click test now expects the question before a message is written, but it hasn't been run: it needs a hands-off run. The spoken question hasn't been tried in real apps yet. Writing each message into the app before asking was built first, as the user's "get it ready" asked, but three rounds of review kept finding holes in it (a declined message sent with the next one, her text left behind or written over, a paste that didn't read back) and none of it had been measured in a real app. The user chose to write only after the yes (2026-12-19), and that code is deleted. A message field in a chat app she doesn't know, like "Message Bruno", counts as sending too. With money in the request a message needs a click, and its text still shows. A question answered before she starts reading it is dropped when it starts, so the sentence before it isn't cut, and only the sentences she started are remembered. Questions with the same words are told apart by their number. The "[removed]" at the start of one of her replies came from DeepSeek, not the app. The user found that macOS's own echo cancelling keeps her voice out of the microphone, so always-listening needs to tell apart only the user's talk with her and with other people.
  - **From the user's second session on 2026-12-19,** scrolling a page by voice: after "Scroll down" ran at once, "More than the first one" and "More, go down more" went to the AI, which knew nothing of the scrolling and said the page was open. "So scroll down slowly from top to bottom" got "Scrolling slowly from the top" and nothing done. Between steps the pill went back to Thinking each time. Fixed, each with a test that fails without the fix: an instant command is kept in her memory of the conversation, as the AI's own turns are, but never a password, a secret answer or a card number, and a repeated one only once; "more" and "again" repeat an instant command only when nothing went to the AI since, and otherwise go to the AI; a reply whose first word is an action on the screen, like "Scrolling…", counts as a promise; "So", "Um" or "Well" at the start of a request is read past, so "So scroll down…" counts as a request to act; scrolls name their direction; from the first step to the end of a task the pill shows the latest step by its own name, also after a pause, and drops a step the user said no to, as the mockup's "Shown until the first step or word arrives" says. An independent review found the first draft could keep a stopped command, send a typed card number to the AI, show the pause as a step, and nudge ordinary chat answers; all were fixed before this was committed, with tests.
  - **From the user's session on 2026-12-19,** asked to open Safari and find a puppy video on YouTube: she opened Safari, then the YouTube link opened in the default browser, Brave. To get back she clicked Safari in the Dock and asked "Press something in Dock? I can't tell what it does.", because no Dock icon had a name. Later "Yes, you press it." was taken as a no and a new request. Fixed, each with a test that fails without the fix: a website opens in the browser the request names, else the browser in front, else the default; Dock items for apps, folders and minimised windows are named buttons; a yes followed only by words of the question counts as yes. The browser choice is checked by logic tests and a build, not yet on the real Mac.

- **Watch benchmarks, after 1.0 step 4, written ahead of their turn:** `watch-traces` compares ways to notice that a watched window has finished, over made-up traces, and `watch` reads real dummy-app windows. Results in BENCHMARKS, section 2.
  - On realistic traces one rule makes no mistake in 3,000 runs: an app has finished when its working sign is gone and it has been quiet 3 s, or quiet 45 s if it never showed a sign. Asking, closing and quitting are told apart from finishing. But the 45 s sits just above the traces' longest pause, 40 s, and the variants built to break it do: a sign that vanishes while the app works, a Stop button that stays, a last line that reads like status, and silences over 45 s. How real apps behave decides the rule, so it needs recordings of real apps first.
  - For videos, Replay or a new title, outside a labelled ad, made no mistake on any kind. The time reaching the length is fooled by unlabelled ads.
  - Proposals, not yet benchmarked: "stalled", told when a working sign shows and nothing has changed for 45 s, and "started again", when a finished window changes.
  - **A locked screen shows no window contents.** Every app's windows hold only their menu bar to Accessibility while the Mac is locked, so a watch can't read anything then. The plan has her read every few seconds and send a notification while the screen is locked. That needs the user's decision: pause watches while locked and catch up on unlock, or something else.

## 2. Next step

1. The plan's section "After 1.0", in its order. Step 1's benchmarks are written and pass with the stand-in. Its DeepSeek runs wait for the key to be pasted again in AI settings, and step 2 is designed only after they have run: `longjobs --connection deepseek --runs 3`, then with `--rounds 100 --minutes 30`, with `--plan-first`, and `--cases g,h,i,j,k` for step 3. Step 4's benchmarks are written; `watch` needs an unlocked screen, then recordings of real apps and players working.
2. Releasing 1.0.1 needs the user's OK. Its notes say to paste the AI key again in Settings, AI: the one 1.0.0 saved stays in the Keychain under app.samantha.mac, and Keychain Access can delete it.
3. The user tests the release on the real apps: WhatsApp and the Jarvis tasks from the first sessions, goodbyes, Esc twice, the shortcut, and the 20 tasks. Findings come back here.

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
- **Apps that hide their controls:** Mail and Gmail may draw "To" names as capsules she can't read, so the send question may not say who gets it. Terminals inside JetBrains editors may not count as terminals. Zed shows nothing to accessibility. Gmail's "Trash" link asks, since it can't be told from a delete button.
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
- **The request is the permission.** The user: "I want the bot, Samantha, to do everything that I ask without asking permission. I mean, the only things is like secret payments, all those things that she shouldn't do". Then: "The reply itself should always confirm before sending. I think that's best right? Should get it ready and before pressing the send ask to confirm and she can read it out loud." So every message asks, read aloud, and sharing asks the same way, as the user had chosen that sharing goes like messages. And the user: "Samantha own settings or any other settings that are not paying, deleting dont need for more than me asking her to do it without any confirmation", so her own windows follow the request like any app's.

### Safety gate

- A yes counts only for its own question: a click after the question has shown for 400 ms, a spoken yes not begun while she talked, never her own marked clicks (`OwnInput`).
- A spoken yes may go on with words of the question, as in "Yes, you press it." Any other word, or a "not", "but" or "wait", makes it a no and a new request.
- In the Dock, apps, folders and minimised windows are named buttons, so clicking one is like opening it, and a document opened there that runs, like a script, asks as a command. Links and the Trash there have no name to the gate.
- A name the gate can't read, such as a symbol or another alphabet, is unclear, and asks only when the user just asked a question. Look-alike letters inside a word are read as the letters they imitate, so a disguised Delete counts as deleting.
- Every message and share the AI makes asks, whoever the request names. She reads who gets a message for the question, and writes and sends it only after the yes, if who gets it hasn't changed. Where she can't read everyone who gets it, the question says so.
- A risky step the user said yes to is done once per task. Asking the same again is refused as done.
- An address that carries data is a leak, unless the request names the site or it is a known search page, and asks whenever the AI opens it or types it into the address bar.
- Opening an unknown kind of file, a missing file or a link to another app counts as running a program.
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

- Instant commands are part of the conversation the AI remembers, except anything secret, and a command repeated many times is kept once. "Again" and "more" repeat an instant command only when nothing has gone to the AI since, and otherwise go to the AI. A command stopped by a new request or by taking over is neither kept nor repeated.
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
- Keys are saved with her settings, each under its provider's name, not in the Keychain (the user, 2026-12-19). With no Apple team, the Keychain locks an item to each build's fingerprint: a probe item in the login keychain was read by the build that saved it and refused to the next build, which is the password prompt. The data-protection keychain needs an entitlement that got a self-signed probe killed at launch, and a team field in a self-signed certificate is ignored. The scrambler only keeps the key off the screen: any program the user runs can read both files. Backups carry the sealed key but not the scrambler.
- The three AIs are fixed https servers. Custom servers and per-server keys are gone.
- `make test` builds without the speech library. `make app` takes the update address from the git remote, so a fork checks its own releases.
- `SamanthaSession` holds the conversation without audio. `SamanthaTesting` holds the simulated Mac and the bench's checks, which `make test` tries on right and wrong answers.
- The scan lets `name@2x.png` and the README's link to the original repo through.

### App

- Closing the first setup screen quits. She greets the user once, when setup ends.
- Menu keys: ⌘M Mute, ⌘T Type a request, ⌘Y History, ⌘, Settings, ⌘Q Quit.
- Delete my data removes her folder (models, history, notes, lessons), settings with the keys, the login item and the speech caches.
- Once a day she asks GitHub for the newest version, sending nothing about the user. History is kept 30 days by default.
- Control also sets the app for messages when none is named, and whether she returns to the app the user was in.
- The icon and the turning loop follow the film "Her" in spirit, not its logo: one white line in an endless loop on coral.
- Each accent colour has a shade for light backgrounds (`Accent.onLight`) and one for dark.
