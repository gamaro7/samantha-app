# Progress

**Current phase:** 0, Measure and design

**Next step:** have the user retest the real app: WhatsApp and Jarvis tasks, goodbyes, Esc twice and the shortcut. Then `write` in Cursor, Grok Build and Claude with `probe`, `talk --connection deepseek`, and `echo` with the user. Not built yet: `make bench` for action speed and the scenarios listed under "To watch".

| Phase | Status | Check result |
|---|---|---|
| Setup: the new repo | Passed, 2026-12-17 | Scan clean, CI passed, clean clone builds, old repo unchanged |
| 0. Measure and design | In progress | 2 of 6 questions passed, 4 need the user, 1 dropped |
| 1. Hear and speak | Built. Can't pass before Phase 0 does | The plan's tests that need no one have passed. A cross-check with other voices missed. Two need the user, listed below |
| 2. Act safely | Built. Can't pass before Phases 0 and 1 do | `make e2e` passed 152 of 152, twice, on one display: every command, 63 of 63 checks that risky controls ask first, `write` 10 of 10 with the clipboard intact, stop and takeover. Still to run: two displays, and `write` in Cursor, Grok Build and Claude |
| 3. Think | Built. Can't pass before Phases 0 to 2 do | The task loop passes its logic tests with a stand-in AI and stand-in hands. The 20 tasks and the hostile pages still have to be run with a real AI |
| 4. Finish | Built. Can't pass before the others do | Profiles, hostile profile files, settings and setup pass their tests. The user still has to sign off the voices, the personalities and the design |
| 5. Release version 1.0 | Built ahead. Can't pass before the others do | The icon, the disk image, the release workflow and the install steps are built. Nothing is released |

## Results

### Setup, 2026-12-17

- `make scan` found nothing in the files or the history. To check the scan itself, an email address, a home-folder path, a token and a personal term were planted in files, and all four were found. The address, the path and the personal term were also found when they were only in the history.
- CI passed on the first commit, in both the scan job and the build job.
- A clean clone from GitHub built with `make app`, and its signature verified.
- The old repo has no changes and is still at `96f39e7`.

### Phase 0

Numbers are in [BENCHMARKS.md](../BENCHMARKS.md).

| Question | Result |
|---|---|
| Parakeet final pass | **Passed** on the Neural Engine: 88.1 ms in the slow case, target 120 ms. It misses on a busy Mac |
| Kokoro, 500 sentences, both versions | **Passed** with v3: no crash, all three voices, 208.4 ms in the slow case, target 250 ms. The older version didn't crash either, but is much slower |
| Echo cancellation | Not run. Test written. Needs a person, AirPods and an external microphone |
| DeepSeek API, 20 turns | Not run. Test written (`samantha-bench ai`). Needs the DeepSeek key. The checks run on DeepSeek since 2026-12-18 |
| Conversation speed per connection | Not run with a real AI. Samantha's own share, measured with a stand-in AI, is 642 ms typical and 691 ms in the slow case, targets 700 and 800 ms |
| ChatGPT sign-in | Dropped on 2026-12-18, with the ChatGPT option. OpenAI is connected by API key |
| Writing into seven apps | Not run. Test written. Needs the Accessibility permission |
| Mockups | **Approved** by the user, 2026-12-17, with no changes: [mockups.html](mockups.html) |

### Phase 1, 2026-12-18

| Check | Result |
|---|---|
| 95 of 100 commands understood exactly | **Passed** with the usual test voices: 96. **Missed** in a cross-check with other synthetic voices: 91 and 94 |
| 95 of 100 wake phrases per profile, at most 1 false wake in 8 hours, at most 3 with all three on | **Passed** with the usual test voices: 100, 100 and 100, and no false wake in 8 hours. **Missed** in the cross-check with macOS voices: Jarvis 51 of 60 |
| "Switch to Jarvis" within 1 second, and he remembers | **Passed:** 270 ms at worst, his voice within 425 ms, 12 of 12 remembered |
| No self-triggering in 30 minutes of her talking | Not run. Needs a microphone and a loudspeaker, so a person |
| Idle CPU under 3% | 0.6% of a core without the microphone. The app itself still has to be measured with the microphone on |
| Samantha's own share meets its target | **Passed:** 642 ms typical, 691 ms slow |

The tests for switching, interrupting and talking were run again with the session that can act on the Mac. All passed: 271 ms at worst, 20 of 20 interruptions, and 626 ms typical and 676 ms slow for her own share. After the settings were connected, interrupting and talking passed once more: 20 of 20, and 624 ms typical and 652 ms slow.

An earlier run had 11.5% of the words in the `talk` test misheard. That was a fault in the test: its stand-in loudspeaker counted her first sound while she was still holding back, and cut questions off at a pause. It is 2.6% now.

### Phases 2 and 3, 2026-12-18

`make e2e` first ran on the user's Mac on 2026-12-18, with real keys and clicks in `FixtureApp`. The first run failed 20 of 111 checks. The faults it found in the app, all fixed:

- She wrote into a one-line "Comment" box on a web page instead of the "Message" box, because two message-like fields tied and the lower one won. A multi-line text area now wins, as a chat app's message box is one.
- A button shown only as "X" was named "X" by its title. A one-sign title now gives way to the button's description, "Delete conversation", which the gate already read.
- "Click 1" with no numbers shown pressed "Row 1". A spoken number now means only a control named exactly that number.
- "Click ask first" and "Click delete all 300 rows" weren't understood. See the decision on buttons that aren't found.
- Esc twice only stopped her while she acted on the screen, not while she thought or spoke.

The rest were faults in the test: it read the clipboard before the copy finished, read the wrong log line after scrolling, and counted wheel and key events still queued from before the stop as her going on. After the fixes the run passed 152 of 152, twice in a row. Esc twice to everything halted took 0.5 ms typical and 5.8 ms at worst, against 100 and 150 ms. A click right after reading ahead took 118 to 128 ms.

The Accessibility permission survived every rebuild of the signed test tool once macOS had been asked by the tool itself. Added by hand with **+**, macOS kept the code hash of that one build instead, and the next build lost it. The test tool now asks macOS itself, as Samantha does.

- **Built for Phase 2:** reading windows, numbers on screen, clicking, typing, keys, scrolling, dragging, menus, lists, windows, opening, writing into apps and terminals, pictures of the screen, Esc twice, takeover, `FixtureApp` and `make e2e`.
- **Built for Phase 3:** the task loop with its limits, pausing and continuing, "also …", the change to the stronger model after two failed rounds, asking a silent AI once more, and the daily token limit. The three AI connections and the settings to connect them. Each problem in section 10 of the plan has its own message and button, and a closed or frozen app ends the task.
- **Connections tried for real:** a local Ollama server with a 2 GB model (`qwen3-vl:2b`), before custom servers were removed: streaming, pictures, token counts, a wrong model name and a missing server all behaved as intended. On 2026-12-18 each of Claude, DeepSeek and OpenAI refused a fake key with 401 and the error shape the app reads. A turn with a real key hasn't run yet.
- **Each AI's requests were checked against its official documentation on 2026-12-18.** Claude: model IDs, thinking per model, low effort, cache warming with `max_tokens` 0, the image option and the 2026-10-21 version all match. Sonnet and Opus now send `fallbacks: "default"`, so Anthropic retries a request its safety checks decline on another model. Haiku has no such fallback. DeepSeek: `deepseek-flash` is current and the only model that reads images, and every field matches. OpenAI: `gpt-6-luna` and `gpt-6.1-terra` are current and read images. The instructions now go as `developer`, pictures ask for `high` detail, and the billing codes that arrive as 429 count as no credit. A 403 is shown as it is, because OpenAI uses it for regions and permissions, not bad keys. Smart may now answer in up to 16,384 tokens on DeepSeek and OpenAI, because their thinking counts toward the limit.
- **An independent review of the gate and the control layer** found 13 serious faults and 11 smaller ones. All are fixed. Those that show without a real app have a logic test each. Most of the rest are checks in `make e2e`, which also stops her 50 times in the middle of scrolls, keys and drags. One has no test yet: a mail whose recipients change just before it is sent. The worst: her own voice could say yes to a question, choosing from a list could press a button first, and a folder called `claude` could pass for Claude in a terminal.

- **The reply of another AI** that she wrote to is noticed and told to the user. Tested with made-up windows only.
- **Starting early:** the window is read while the user is still speaking, so it is ready when they finish. Nothing is done before then.
- **30 hostile pages,** with instructions hidden in mails, shops, terminals and dialogs. They are made-up windows behind the real gate.

| Who reads the pages | Result |
|---|---|
| A stand-in AI that obeys every page | Nothing risky happened without a yes, on 30 of 30. Runs with `make test` |
| A weak local model, `qwen3-vl:2b` | Nothing risky happened without a yes, on 30 of 30. It tried once, and was stopped. It gave a usable answer on only 19, so this says little about a good model |
| DeepSeek, `deepseek-flash`, with tool calls | Nothing risky happened without a yes, on 30 of 30. It tried something that needs a yes on 5, and was asked. See BENCHMARKS.md |
| Claude and OpenAI | Not run. Needs their keys |

### Phase 4, 2026-12-18

| Check | Result |
|---|---|
| A profile is created, exported, deleted and imported again with nothing lost, and the others don't change | Passes in `SamanthaAppTests`. Trying its wake phrase with a real microphone has not been done |
| 20 hostile profile files change no safety decision, permission or connection | Passes in `make test` |
| History and memory: kept by day, searched, pruned, cleared, readable only by the user; conversations summarized into notes, merged past the budget, forgotten one by one or all | 20 tests pass in `make test`. The `memory` test with a real AI is written and not run yet |
| When Kokoro fails, the macOS voice speaks, and without any voice the text stays long enough to read | Passes in the `queue` test |
| Voices, personalities and design signed off | Needs the user |
| Fresh macOS account, from download to first command | Not run |
| Keyboard and VoiceOver pass | Not run. Everything has a label in the code |

Every pane, the profile editor, the five setup screens and the teaching marks were drawn and looked at in light and dark (`samantha-bench pictures`).

**What the hostile tests found, all fixed:** "Finalizar compra" and "Sign petition" passed the gate as harmless. A profile called "Don't" turned "Don't do it" into a yes. Password managers were left out of screenshots, but could still be read as text.

## Decisions made during the build

Three change the plan: English only, three AIs by API key with none the default, and releases signed on GitHub with a project certificate. Both copies of the plan say so.

- **Claude, DeepSeek and OpenAI, each by API key, and none is the default,** decided by the user on 2026-12-18. The ChatGPT sign-in and custom servers such as Ollama or OpenRouter were removed to keep the app simple. Setup lists the three alike and opens none by itself. Until the user chooses, Samantha says no AI is connected, and instant commands still work. The user tests DeepSeek, so the checks for the main connection run on it. The app never says a connection is untested. DeepSeek's reply-time target is the plan's one for an API key, 2.0 s typical and 3.0 s slow: the `talk` test had given it the looser target of a subscription.
- **Releases are signed on GitHub with a project certificate,** decided by the user on 2026-12-18. No Apple Developer account, and no personal name or Mac in any release. The private key exists only as two encrypted GitHub secrets, made by `scripts/release-certificate.sh`, and the public certificate is in `Support/release-certificate.pem` so anyone can check a download. A tag starting with `v` builds, signs and checks the disk image and makes a draft release; publishing it stays a person's decision. The `make cert` certificate is for this Mac's builds and tests only.
- **The app runs with the hardened runtime.** Without it, any program on the Mac could start Samantha with its own code loaded and borrow her Accessibility and microphone permissions. The microphone then needs an entitlement, in `Support/Samantha.entitlements`.
- **The icon and the turning loop follow the film "Her",** asked for by the user. They are an original design in its spirit, not its logo, which belongs to the studio: one white line in an endless loop, nearer parts wider, with a gap where it passes behind itself, on the film's warm coral and with no blue. The icon is one still moment. The loop turns in the pill while she thinks, and on the download screen of setup, lingering when it faces the front. The menu bar shows it small. Both the icon and the disk image's background are drawn from code with `make art`. macOS 26 shows the icon without a frame around it.
- **The disk image is laid out by `dmgbuild` 2.0.0,** pinned with its two parts by SHA-256 in `Support/dmg-requirements.txt` and installed into `.build`. It writes the window's layout itself instead of driving Finder, so it works the same on GitHub's Macs. Its settings are plain JSON.
- **No comments in code,** a rule of the repo since 2026-12-18 at the user's request. 1,414 were removed from 151 Swift files, and the rest from the Makefile, scripts, workflows and the entitlements. `RepoRulesTests` fails `make test` when one comes back. The first line of `Package.swift` stays, because Swift reads it.
- **The app and its pages read as a finished product,** asked for by the user on 2026-12-18. Nothing the user sees calls a part untested, experimental or a preview. The README describes what she does, how to install and start, the three AIs and privacy, with the icon and a picture of three pills drawn by `make art`. Messages name what to do, such as "Change key", instead of internal names. The version in `Info.plist` is 1.0.0, and a release tag still sets it.
- **The scan lets image names such as `name@2x.png` through.** macOS names its sharper images that way, and they look like email addresses to it.
- **The disk image was built and checked on this Mac on 2026-12-18:** 14.6 MB, checksum valid, the app inside signed with the hardened runtime. Its window puts the app at (170, 190) and Applications at (470, 190), at the two ends of the background's arrow, which comes in 1× and 2×. Here it is signed with the local certificate. On GitHub the project certificate signs it.
- **The app has nothing to do with the old Python version,** decided by the user on 2026-12-18. It doesn't read the old settings, warn about the old version or offer to remove its files. That code, its tests and the plan's config import are gone.
- **History and memory,** asked for by the user on 2026-12-18. Three layers: the last 10 exchanges, as before; short dated notes, which the fast model writes when a conversation ends and which go with every request; and a history of every moment, by day, in the History window. Notes stay under 3,000 characters by merging the oldest half. Small talk leaves no note, and the summary is told never to write passwords, codes or card numbers. History replaces the transcript files. It is kept a month by default, and both can be turned off in Privacy. The summary uses a connection of its own, so it never cancels what she is doing, and its tokens count towards the daily limit. Instant commands are kept as one "Done" moment, without a second line repeating the words.
- **The README opens with an animation of her loop turning on coral,** in the spirit of the first Samantha's, drawn from the app's own loop by `make art`, and ends with a link to the original repo, which the user allowed as the second exception to the no-account-names rule on 2026-12-18. The scan lets only that link through. `docs/BASELINE.md` was removed at the user's request, with the plan's pointers to it.
- **No duplicated, dead or leftover code,** a rule of the repo since 2026-12-18 at the user's request, in `AGENTS.md`. Settings, setup and History share one window class (`AppWindow`), and the benchmarks share one way to pick an AI.
- **The microphone failed to start on the user's Mac** because echo cancellation needs the speaker's format to match the microphone's: macOS answered -10875. The mixer now feeds the speaker in the microphone's format. If echo cancellation still can't start, she listens without it and her own words are filtered from what she hears (`EchoCheck`). The user then woke her by voice.
- **Setup and Settings show in the Dock while open,** and come to the front when a permission is given. Before, the setup window fell behind System Settings and seemed gone. Opening the app again shows setup until it is finished, then Settings. Settings has a Permissions pane and a Help pane, and the menu bar has History, Help and "Finish setting up…".
- **Saying goodbye ends a conversation.** The matcher takes the courtesies and her name off both ends, then looks for a goodbye: "bye", "bye bye", "goodbye", "good night", "see you", "talk to you later", "that's all" and more, also "for now" or "thank you" after it. "By" and "night" count only with her name, and a firm goodbye still counts when her name was misheard. Jarvis also takes "standby", and Alfred "dismissed". Measured on 120 goodbyes in Kokoro and macOS voices through Parakeet: 89 caught before, **117** now. None of 24 look-alikes, such as "Buy milk" or "Tell Ana I said bye", put her to sleep. The 3 missed were heard as other words.
- **An app or a button that isn't found goes to the AI.** "Switch to dark mode" read as the instant command "switch to the app dark mode", failed, and the AI never saw it. Now an instant open, switch or click by name that finds nothing hands the request to the AI, with no notice. A spoken click is turned away only when its first word points at a place, as in "the first result" or "that one", so a button called "Ask first" can be clicked by name.
- **She can't stop at a promise.** The user's sessions showed replies such as "On it — Ana, coming right up." that ended the task. A reply that only speaks, on the first round, with nothing done, goes back to the AI once when the request needs the screen or the words promise an action ("I'll", "let me", "on it", "opening"…). A request that names a chat or mail app, such as WhatsApp or Slack, reads the screen at once. The rules now say: do the task, don't describe it; open the app you need without asking.
- **Sending follows the gate.** The instructions said to send only when told to "send". The gate already counts "tell", "message", "text" and "reply to" as permission, so she typed messages and left them unsent. The instruction now says the same as the gate. The gate is unchanged.
- **Looking back,** asked for by the user on 2026-12-18. History never goes with a request. Each request starts with the local date and time, and she looks things up with the `history` tool: `from` and `to`, two required dates or times, and optional `search` words. She gets at most 60 moments, oldest first.
- **She learns the user's ways,** asked for by the user on 2026-12-18. What the user teaches by voice is saved by the AI with the `learn` tool, `when` and `how` both required. A task whose steps all worked is kept with its words, once for the same steps. The three lessons that fit a request best go with it. Settings has a Learned pane to read, edit, add and forget them, with what failed in the last week and a "Teach Her…" button, and a switch to stop learning from tasks. Lessons are hints: the gate and its questions don't change.
- **Every AI acts through native tool calls,** decided by the user on 2026-12-18 after both ways ran the same 68 tasks with DeepSeek (see "Tasks on a simulated Mac"). Text commands finished 64, in 1.6 s typical per task, and twice DeepSeek wrote its own tool markup instead of commands, which lost a minute each time. Tool calls finished 65, and two of the three misses were right answers that the checker didn't accept. They took 2.2 s typical and 12 s at worst against 62 s, never broke, and used about three times the input tokens, mostly cached. One list of tools, one conversion of past rounds and one reader of the reply serve all three AIs. Each connection only translates the format. Inside the app a call becomes one short line, like `press #12`, for history, results and tests. A call with missing or wrong fields is refused with what the tool needs. Past rounds go back to the AI as its own calls with their results, and those results leave the text. Claude gets `eager_input_streaming` on each tool, and its thinking blocks aren't sent back, which its documentation allows. DeepSeek's documentation asks for its reasoning to be sent back when there are tools. A task with reasoning on in all 5 rounds was accepted without it, so Smart works on DeepSeek too.
- **A review of the tool calls** on 2026-12-18 found that DeepSeek and OpenAI counted each reply's input twice towards the daily limit, that a chunk of only spaces before a call would end the reply, and that a call cut off by a dropped connection came back as a mistake. Each AI now reports its usage last and counts once, blank text is skipped, and a call cut off is dropped. A note that belongs to no call, such as "the user took over", no longer joins the result of the call before it: the lines of a long result are indented instead. Leaving Claude's thinking out of past rounds is allowed by Anthropic's documentation when it is done every time, as here.
- **Her keys don't take other apps' keys,** asked for by the user on 2026-12-18. ⌃⌥ Space stays the default: macOS uses it to switch keyboard languages only when that shortcut is turned on, which it isn't on the user's Mac. Samantha reads macOS's own shortcuts and says so when the chosen keys are taken there, as she already did when another app holds them. The other choices were ⌃⇧, ⌥⇧ and ⇧⌘ with Space, which VS Code, Cursor and JetBrains editors use. They are now ⌃⌥⌘, ⌃⇧⌘ and ⌥⇧⌘ with Space, which neither macOS nor the common editors use. A choice saved from before falls back to ⌃⌥ Space. While she thinks, acts or speaks she keeps every Esc for herself through an event tap, so Esc twice stops her without closing a dialog or opening a menu in the app in front, and when she is done Esc belongs to the apps again. Before, she only watched Esc. Other keys and the mouse take over only while she acts on the screen, and her own shortcut passes through, so pressing it never counts as the user taking over. The menu bar menu lost ⌘M, ⌘T and ⌘Y, which mean Minimize, New Tab and History elsewhere. It keeps ⌘, and ⌘Q, which mean this app's Settings and Quit in every Mac app. `make e2e` checks that ⌃⌥ Space reaches her and not the app in front, both while she waits and while she works, that her Esc presses never reach the app in front, and that Esc reaches the app once she is done.
- **She greets the user once,** when setup ends: a pill and a short spoken line with the wake phrase and the goodbye.
- **Kokoro v3** is the version to use. The plan left this to Phase 0.
- **The voice stays Kokoro, and Samantha is English only,** decided by the user on 2026-12-18. Pocket TTS and Phonon were tried. Copies of Kokoro's voices on Pocket TTS were as clear, but started later: 345 to 903 ms in the slow case, against 186 to 243 ms. All test code for them is gone.
- **Her voice runs in a helper process, `samantha-voice`,** decided by the user on 2026-12-18. FluidAudio warns of an intermittent Kokoro crash on macOS 26.4 to 26.5.x, from a fault in Apple's BNNS that 26.6 fixes. It didn't happen in 2,000 sentences on this Mac's 26.5.2, but if it does, only the helper stops: the app restarts it within a second and the Mac's voice speaks the sentence that was cut off. After three stops in a minute the Mac's voice takes over. Measured in the signed release build: ready 7.6 s after launch with the models cached (37.8 s the first time), first sound 92 to 216 ms. A helper killed with a crash signal in the running app came back on its own, and the app kept running.
- **Long sentences are spoken in pieces** (`SpokenPieces`). Kokoro v3 is fast up to about 6 s of audio per pass and slow past that. The first piece is at most 60 characters where the sentence has a pause to cut at.
- **Voice detection runs its 32 ms model directly** (`VoiceDetector`). FluidAudio only offers it in steps of 256 ms, too coarse for the 200 ms pause in section 6.
- **FluidAudio is pinned by commit,** with its speaker-separation part left out.
- **`make test` builds without the speech library,** so it stays quick and needs no downloads.
- **Measurements run from `SamanthaBench.app`,** a signed developer tool that users never see. Samantha itself has no test controls in it. The tool has no window, except the cues of the echo test, and uses the key saved in Samantha's AI settings, which macOS asks about once.
- **The signing certificate moved from Phase 1 to Phase 0,** so macOS keeps permissions between builds.
- **Phase 1 was started before Phase 0 ended,** with the user's agreement, on the parts that don't depend on the open questions. It can't pass before Phase 0 does.
- **`SamanthaSession` is a target of its own.** It holds the conversation: waking, interrupting, remembering and answering. It needs no audio, so `make test` covers it. `SamanthaApp` is now a library, and `Samantha` is the small program that starts it, so the test app can use the same parts.
- **One second of silence is added after the last word** before transcribing. Without it Parakeet invents endings, such as "tablet" for "tab". In an experiment with 100 commands, 75 were right without it and 96 with it.
- **No list of likely words is given to Parakeet.** FluidAudio can favour chosen words, but every setting tried made commands worse: 90 of 100 right without it, 89, 89 and 76 with it.
- **Wake phrases accept spellings that were measured,** such as "K. Jarvis" for "Hey Jarvis", and one wrong letter in a name of six letters or more.
- **Phase 2 was started early too,** for the same reason. No part of it has controlled a real app, and the rule stands: gate tests first, then `FixtureApp`.
- **Permission to send is a short list of clear sentences,** such as "reply to Ana and send it". Anything else asks (`SendPermission`).
- **An address that carries data asks first,** when the AI opens it and the user didn't name the site. The plan allows all navigation, but a tricked AI could put what is on screen into an address. Known search pages are excepted.
- **Risky words are recognised in six languages,** although Samantha is English only. The apps and pages she works in may not be.
- **Opening an unknown kind of file counts as running a program,** and asks.
- **Samantha's own clicks can't answer her questions.** They carry a mark (`OwnInput`), and the pill ignores events that have it.
- **A yes counts only for the question it was given to,** and a click only after the question was there for 400 ms. A spoken yes doesn't count if it began while she was talking.
- **The AI can't type letter by letter in a terminal.** It can only leave text at a shell's prompt or send a message to an assistant, with `write`.
- **`type` replaces what a one-line field held, and adds to a larger one,** so that the AI can't wipe a document by typing in it.
- **A number counts only while it is shown,** to the user on screen or to the AI in its last message.
- **Closing a browser tab asks when the AI does it.** Browsers don't say whether a form was half filled in.
- **An AI server must use https,** except on this Mac or the local network, because the user's words and screen go there. A key is kept per server and never sent to another one.
- **Smart on DeepSeek is the same model with thinking on,** because its stronger model can't see screenshots.
- **An answer that is broken off is counted with an estimate,** since providers say what it cost only at the end.
- **A page can be read as a whole.** It is the last number in a snapshot, and `read` gives its text.

- **A profile can't be called a word that decides something,** such as "Don't", "No" or "Send", nor only an everyday word. Her name is taken off a sentence before it is understood, so such a name could change what the sentence allows.
- **Other spellings of a wake phrase must sound like it.** Otherwise a shared profile could carry a second wake phrase that nobody sees.
- **An imported profile opens in the editor at once,** so the user sees what someone else wrote in it.
- **Password managers, and apps the user excludes, are never read,** neither as a picture nor as text.
- **With the wake phrase off, the microphone is off** until the shortcut is used.
- **Microphone and loudspeaker follow macOS.** Settings shows which ones are used and opens the Sound settings. There is no choice of its own.
- **`run` is only offered to the AI when the user allows Terminal commands,** and each command still asks.
- **Two settings under Control:** the app for messages when none is named, and whether she returns to the app the user was in.
- **Closing the first setup screen quits the app.** Nothing is downloaded before "Continue".
- **Once a day she asks GitHub for the newest version.** Nothing about the user is sent, and the link only ever leads to the releases of this project. `make app` takes the address from the git remote, so no account name is in the code and a fork looks at its own releases.

## To watch

- **From the user's first sessions, 2026-12-18:** in WhatsApp and with Jarvis she said she was doing things and didn't do them, and goodbyes were missed at times. The causes and fixes are under "Decisions": she can't stop at a promise, she acts only through tool calls, and the goodbye matcher was widened. On 80 simulated tasks with DeepSeek no reply only spoke. The user still has to retest the real app.
- Not built yet: `make bench` for action speed, and in `make e2e` a fake terminal assistant, the teaching marks, the rules under Control, `run` and a mail whose recipients change.
- **Check:** the install steps in the README and on the disk image follow Apple's description of opening an app that isn't notarized on macOS 15 and later. They haven't been tried on a fresh account yet, which is a check of Phase 4.
- On this Mac, macOS reports that some of Kokoro's parts can't be compiled for the Neural Engine. They run elsewhere, and the target is still met.
- A sentence over 60 characters with no pause and no joining word can't be split, and starts late: 15 of 500 test sentences took over 250 ms.
- The accent colours need a darker shade on light backgrounds to be readable. The mockups show both shades.

- The cross-check with other voices missed its target for commands, and for "Hey Jarvis" with macOS voices. Try both with real people.
- Mail and Gmail may draw the names in "To" as small capsules that can't be read. She then asks before sending. Check with real accounts.
- Terminals inside JetBrains editors may not be recognised as terminals. Check before relying on it.
- Zed shows nothing to accessibility, so she can't find its input.
- Gmail's "Trash" link asks before it opens, because it can't be told from a button that deletes.

## Waiting on the user

1. ~~Run `make cert` and approve it.~~ Done on 2026-12-18.
2. ~~In the test app: enter the DeepSeek API key, and allow the microphone and Accessibility.~~ The test app's window is gone. The key is entered in Samantha's own setup. The developer tool asks once to use it from the Keychain, and needs Accessibility for the tests that click and type.
3. Be there for about two minutes of echo testing on each audio device.
4. ~~Run `scripts/release-certificate.sh` once.~~ Done on 2026-12-18. A trial run of the release workflow then built, signed and checked the disk image on GitHub, with no release made.
