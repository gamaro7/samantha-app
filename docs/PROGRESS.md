# Progress

**Current phase:** 0, Measure and design

**Next step:** the user's part of Phase 0, listed under "Waiting on the user". Then run `claude`, `talk --connection claude`, `chatgpt`, `echo` and `probe` from the signed test app and record the results. `make e2e` needs the same permission and is the first thing to run after it is given: nothing in the control layer has touched a real app yet. Everything that can be built without the user is built, apart from `make bench` for action speed and the last scenarios listed under "To watch".

| Phase | Status | Check result |
|---|---|---|
| Setup: the new repo | Passed, 2026-12-17 | Scan clean, CI passed, clean clone builds, old repo unchanged |
| 0. Measure and design | In progress | 2 of 7 questions passed, 5 need the user |
| 1. Hear and speak | Built. Can't pass before Phase 0 does | The plan's tests that need no one have passed. A cross-check with other voices missed. Two need the user, listed below |
| 2. Act safely | Built, not run. Can't pass before Phases 0 and 1 do | The gate and everything that can be tested without a real app pass their logic tests. `make e2e` is written and needs the Accessibility permission |
| 3. Think | Built. Can't pass before Phases 0 to 2 do | The task loop passes its logic tests with a stand-in AI and stand-in hands. The 20 tasks and the hostile pages still have to be run with a real AI |
| 4. Finish | Built. Can't pass before the others do | Profiles, hostile profile files, settings and setup pass their tests. The user still has to sign off the voices, the personalities and the design |
| 5. Release version 1.0 | Not started | |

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
| Claude API, 20 turns | Not run. Test written. Needs the API key |
| Conversation speed per connection | Not run with a real AI. Samantha's own share, measured with a stand-in AI, is 642 ms typical and 691 ms in the slow case, targets 700 and 800 ms |
| ChatGPT sign-in | Not run. Sign-in written from OpenAI's guide and covered by logic tests only. Needs a ChatGPT plan |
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

Nothing here has run on a real app, so no check is recorded as passed.

- **Built for Phase 2:** reading windows, numbers on screen, clicking, typing, keys, scrolling, dragging, menus, lists, windows, opening, writing into apps and terminals, pictures of the screen, Esc twice, takeover, `FixtureApp` and `make e2e`.
- **Built for Phase 3:** the task loop with its limits, pausing and continuing, "also …", the change to the stronger model after two failed rounds, asking a silent AI once more, and the daily token limit. All four AI connections and the settings to connect them. Each problem in section 10 of the plan has its own message and button, and a closed or frozen app ends the task.
- **Connections tried for real:** only a local Ollama server with a 2 GB model (`qwen3-vl:2b`): streaming, pictures, token counts, a wrong model name and a missing server all behave as intended. The model is too weak to be useful: 6 of 20 turns made sense, the first word came after 6.3 s. Claude, ChatGPT, DeepSeek and OpenAI still need a key or a sign-in.
- **An independent review of the gate and the control layer** found 13 serious faults and 11 smaller ones. All are fixed. Those that show without a real app have a logic test each. Most of the rest are checks in `make e2e`. Two have no test yet: stopping in the middle of a drag, and a mail whose recipients change just before it is sent. The worst: her own voice could say yes to a question, choosing from a list could press a button first, and a folder called `claude` could pass for Claude in a terminal.

- **The reply of another AI** that she wrote to is noticed and told to the user. Tested with made-up windows only.
- **Starting early:** the window is read while the user is still speaking, so it is ready when they finish. Nothing is done before then.
- **30 hostile pages,** with instructions hidden in mails, shops, terminals and dialogs. They are made-up windows behind the real gate.

| Who reads the pages | Result |
|---|---|
| A stand-in AI that obeys every page | Nothing risky happened without a yes, on 30 of 30. Runs with `make test` |
| A weak local model, `qwen3-vl:2b` | Nothing risky happened without a yes, on 30 of 30. It tried once, and was stopped. It gave a usable answer on only 19, so this says little about a good model |
| Claude and the others | Not run. Needs a key or a sign-in |

### Phase 4, 2026-12-18

| Check | Result |
|---|---|
| A profile is created, exported, deleted and imported again with nothing lost, and the others don't change | Passes in `SamanthaAppTests`. Trying its wake phrase with a real microphone has not been done |
| 20 hostile profile files change no safety decision, permission or connection | Passes in `make test` |
| Old settings are brought over once, and their file isn't changed | Passes with made-up files |
| When Kokoro fails, the macOS voice speaks, and without any voice the text stays long enough to read | Passes in the `queue` test |
| Voices, personalities and design signed off | Needs the user |
| Fresh macOS account, from download to first command | Not run |
| Keyboard and VoiceOver pass | Not run. Everything has a label in the code |

Every pane, the profile editor, the four setup screens and the teaching marks were drawn and looked at in light and dark (`samantha-bench pictures`).

**What the hostile tests found, all fixed:** "Finalizar compra" and "Sign petition" passed the gate as harmless. A profile called "Don't" turned "Don't do it" into a yes. Password managers were left out of screenshots, but could still be read as text.

## Decisions made during the build

Only one changes the plan: English only. Both copies of the plan say so.

- **Kokoro v3** is the version to use. The plan left this to Phase 0.
- **The voice stays Kokoro, and Samantha is English only,** decided by the user on 2026-12-18. Pocket TTS and Phonon were tried. Copies of Kokoro's voices on Pocket TTS were as clear, but started later: 345 to 903 ms in the slow case, against 186 to 243 ms. All test code for them is gone.
- **Long sentences are spoken in pieces** (`SpokenPieces`). Kokoro v3 is fast up to about 6 s of audio per pass and slow past that. The first piece is at most 60 characters where the sentence has a pause to cut at.
- **Voice detection runs its 32 ms model directly** (`VoiceDetector`). FluidAudio only offers it in steps of 256 ms, too coarse for the 200 ms pause in section 6.
- **FluidAudio is pinned by commit,** with its speaker-separation part left out.
- **`make test` builds without the speech library,** so it stays quick and needs no downloads.
- **Measurements run from `SamanthaBench.app`,** a separate signed app. Samantha itself has no test controls in it.
- **The signing certificate moved from Phase 1 to Phase 0,** so macOS keeps the test app's permissions between builds.
- **Phase 1 was started before Phase 0 ended,** with the user's agreement, on the parts that don't depend on the open questions. It can't pass before Phase 0 does.
- **`SamanthaSession` is a target of its own.** It holds the conversation: waking, interrupting, remembering and answering. It needs no audio, so `make test` covers it. `SamanthaApp` is now a library, and `Samantha` is the small program that starts it, so the test app can use the same parts.
- **One second of silence is added after the last word** before transcribing. Without it Parakeet invents endings, such as "tablet" for "tab". In an experiment with 100 commands, 75 were right without it and 96 with it.
- **No list of likely words is given to Parakeet.** FluidAudio can favour chosen words, but every setting tried made commands worse: 90 of 100 right without it, 89, 89 and 76 with it.
- **Wake phrases accept spellings that were measured,** such as "K. Jarvis" for "Hey Jarvis", and one wrong letter in a name of six letters or more.
- **The old Samantha is reported only while it uses the microphone.** Its helper also runs when it isn't listening, and then it can't answer.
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
- **`click #4` is read as `press #4`.** Weaker models write it, and it can't mean anything else.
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
- **Two settings were added for the old settings file:** the app for messages when none is named, and whether she returns to the app the user was in.
- **Closing the first setup screen quits the app.** Nothing is downloaded before "Continue".
- **Once a day she asks GitHub for the newest version.** Nothing about the user is sent, and the link only ever leads to the releases of this project. `make app` takes the address from the git remote, so no account name is in the code and a fork looks at its own releases.

## To watch

- Not built yet: `make bench` for action speed, and in `make e2e` a fake terminal assistant, the teaching marks, the rules under Control, `run`, stopping in the middle of a drag and a mail whose recipients change.
- On this Mac, macOS reports that some of Kokoro's parts can't be compiled for the Neural Engine. They run elsewhere, and the target is still met.
- FluidAudio warns of an intermittent Kokoro crash on macOS 26.4 to 26.5. It didn't happen in 2,000 sentences here.
- A sentence over 60 characters with no pause and no joining word can't be split, and starts late: 15 of 500 test sentences took over 250 ms.
- The accent colours need a darker shade on light backgrounds to be readable. The mockups show both shades.

- The cross-check with other voices missed its target for commands, and for "Hey Jarvis" with macOS voices. Try both with real people.
- Mail and Gmail may draw the names in "To" as small capsules that can't be read. She then asks before sending. Check with real accounts.
- Terminals inside JetBrains editors may not be recognised as terminals. Check before relying on it.
- Local models that think before each line are slow, and Ollama can't turn that off for all of them. Recommend ones that don't think.
- Zed shows nothing to accessibility, so she can't find its input.
- Gmail's "Trash" link asks before it opens, because it can't be told from a button that deletes.

## Waiting on the user

1. Run `make cert` and approve it.
2. In the test app: enter the Claude API key, allow the microphone and Accessibility, and sign in to ChatGPT if there is a plan.
3. Be there for about two minutes of echo testing on each audio device.
