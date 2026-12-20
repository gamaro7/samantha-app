# Samantha: the plan

What Samantha is, how she is built, what was decided, her targets and what comes after version 1.0. Progress is in [PROGRESS.md](PROGRESS.md), and results are in [BENCHMARKS.md](../BENCHMARKS.md). The decisions are settled. If one proves wrong, show the evidence and ask the user, then change both copies of this plan.

## 1. What Samantha is

A standalone, open-source voice agent for the Mac, in native Swift. The user talks or types to her. She hears with Parakeet and speaks with Kokoro, both on the Mac. She operates any app through Accessibility and screenshots, with Claude, DeepSeek or OpenAI on the user's own API key. Short commands like "scroll down" run at once, without the AI.

She is a fresh rewrite of an older Python project. The new app reads none of its settings, doesn't warn about it and removes none of its files (decided 2026-12-18).

- Apple Silicon, macOS 15 or later. One menu bar app, with no Python, local servers or MCP. MIT licence.
- English only (2026-12-18). Parakeet knows 25 languages, but no other is supported or tested.
- No default AI (2026-12-18). Setup lists the three alike and the user chooses. Until then only instant commands work.
- The microphone, Accessibility and Screen Recording are all required (2026-12-19).
- "She" covers every profile here. In the app, Jarvis and Alfred are "he".

## 2. Version 1 features

- **Yes:** talking or typing; instant commands and numbered controls; follow-ups and interrupting; working without moving the pointer where the app allows; showing where things are; asking before risky actions; Esc twice and taking over; Pace; one-app mode; history, memory and learning on the Mac; three profiles plus the user's own; writing to other AIs and coding tools and reporting their reply.
- **Later:** a Claude subscription, only if Anthropic confirms in writing that it's allowed; saved workflows; gamepad and head-pointer tolerance; screen recording; live audio and video sent straight to a model, replacing Parakeet and Kokoro.
- **No:** acting as an MCP server, and a "never ask" mode.

## 3. How it is built

```
mic → echo cancellation → voice detection → Parakeet (live text)
                                               │
              spoken control or instant command? ─yes─┐
                               no                     │
                               ▼                      ▼
  snapshot + picture → AI → tool call → SAFETY GATE → action → check
                         └ spoken text → Kokoro (samantha-voice) → speaker
```

Every action passes the same gate, instant commands included. The code is a Swift package (tools 6.2, Swift 6 mode), built with `swift build` and a Makefile. Its one dependency, FluidAudio, is pinned by commit.

| Target | Main types |
|---|---|
| `SamanthaCore`: pure logic, with no audio or windows | `Action`, `InstantCommand`, `SafetyGate`, `Risk`, `WakePhrase`, `EndOfSpeech`, `Profile`, `Snapshot`, `ScreenMap`, `Secret`; the `Hands`, `Ears` and `Voice` protocols |
| `SamanthaBrain`: AI connections and her instructions | `Brain`, `ClaudeBrain`, `CompatibleBrain`, `Tools`, `Instructions` |
| `SamanthaSession`: the conversation and the task loop | `Session`, `History`, `Recall`, `Lessons` |
| `SamanthaControl`: reading and operating apps | `Computer`, `AXElement`, `ScreenCapture`, `InputMonitor`, `Terminals`, `AnswerWatch` |
| `SamanthaSpeech`: hearing and speaking | `Listener`, `VoiceDetector`, `Transcriber`, `KokoroVoice`, `VoiceHelper`, `ModelStore` |
| `SamanthaApp`: the interface | `AppModel`, `MenuBarItem`, `PillWindow`, `SetupWindow`, `SettingsWindow`, `HistoryWindow` |
| `SamanthaTesting`: a simulated Mac, hostile pages and AI scenarios | |

Programs: `Samantha` is the app. `samantha-voice` runs Kokoro. `samantha-bench` measures her and draws the app's pictures. `FixtureApp` is a dummy app with send, delete, pay and password controls, for `make e2e`. `make test` builds without the speech library, so it needs no downloads.

**Processes.** The app shows in the Dock only while setup, Settings or History is open. Kokoro runs in the helper `samantha-voice`, because FluidAudio documents an intermittent Kokoro crash in Apple's code on macOS 26.4 to 26.5.x (2026-12-18). If the helper stops, the app restarts it and the Mac's voice says the cut-off sentence. After three stops in a minute, the Mac's voice takes over.

**Threads.** Hearing, speaking, the session and the computer are separate actors, and only the interface uses the main thread. Accessibility calls time out at 250 ms, so a frozen app can't freeze her.

**Models,** about 920 MB, download on first run from Hugging Face at pinned commits, checked against the sizes and SHA-256 sums in `ModelTables.swift`. They need 2 GB free, and then speech works offline. Parakeet TDT 0.6B v3 runs on the Neural Engine. Kokoro 82M is fixed at version 3, because the older version is much slower. Silero voice detection runs through Core ML on the CPU. Kokoro's voice packs come through FluidAudio, pinned by `ModelRegistry.revisionOverrides`: the profiles' voices load at launch, and the other 25 when first chosen.

## 4. Listening and talking

| State | Enters when | Leaves when |
|---|---|---|
| `asleep` | Launch, goodbye, the awake time passes, screen lock, "Go to sleep" | Wake phrase, shortcut, a typed request |
| `listening` | Woken, or a reply or task ended | A request is heard |
| `thinking` | A request goes to the AI | Her first sentence or step. "Still waiting" shows after 8 s |
| `acting` | A step runs, or an instant command takes over 250 ms | It ends |
| `speaking` | Her voice is heard | The reply ends, Skip, Stop, an interruption |
| `needsYou` | The gate asks | An answer, or 20 s, which counts as no |
| `paused` | The user took over, or a task reached its limits | "Continue", the Continue button, a new request |

Muted is a flag, not a state: the microphone is off and the shortcut types. It lasts until she quits: every launch listens for the wake phrase again, once all three permissions are allowed (the user, 2026-12-19). Problems are notices (section 10).

**Hearing**
- Parakeet isn't a streaming model, so the utterance is transcribed again every 250 ms, and words two passes agree on are settled.
- **End of speech** comes after 200 ms of quiet following a complete instant command or spoken control, 400 ms after a finished sentence, and 900 ms after a joining word like "and" or "um". While the shortcut is held pauses don't count, and releasing it ends speech at once.
- One second of silence is added after the last word, because without it Parakeet invents endings. Parakeet gets no list of likely words: every setting tried made commands worse.
- **Nothing acts before the user finishes.** While they talk, she only reads the front window and warms the AI connection.

**Waking and sleeping**
- The wake phrase is checked on the Mac, only at the start of a sentence, so "Hey Samantha, scroll down" works in one breath. Measured spellings like "K. Jarvis" count.
- While awake she needs no wake phrase. She sleeps 1 minute after the user last spoke (1, 5 or 30 in Settings). With the wake phrase off, the microphone is off until the shortcut is used.
- **Goodbye:** "Goodbye Samantha", "bye", "good night", "that's all" and the like. "By" and "night" count only with her name. Jarvis also takes "standby", and Alfred "dismissed". "Buy milk" and "Tell Ana I said bye" don't count.

**Talking and interrupting**
- She speaks each sentence as soon as it is complete. Replies are one or two sentences unless the user asks for detail, and a task ends with its outcome in five words or fewer. This is in her instructions, so no profile can undo it.
- Apple's echo cancellation lets the user talk over her. If it can't start, she drops her own words from what she hears.
- When the user speaks while she is busy, her voice holds. An echo or a nod like "yeah" lets her go on. Anything else replaces the reply or task, and "also …" adds to the task.
- "Skip" jumps to her next sentence. "Stop", "cancel", "never mind", Stop or Esc twice end everything. With "Interrupt by talking" off, only "stop", her name and the shortcut end what she says.

## 5. Memory, history and learning

| What | Where | Kept | Sent to the AI |
|---|---|---|---|
| The last 10 exchanges: requests, her words, up to 8 steps | In memory | Until quit, or 30 minutes asleep | With every request |
| Memory notes | `Memories.json` | Until forgotten | With every request, when memory is on |
| Moments waiting for a note, at most 80, while memory is on | `Memories.json` | Until summarised, whatever the history setting | Only to write the note |
| History, one JSON-lines file a day | `History/` | A week, a month (default), a year, or off | Only what `history` looks up |
| What she learned | `Lessons.json` | Taught: until forgotten. From tasks: the newest 100 | The three that fit the request best |

The files are in `~/Library/Application Support/Samantha/`, and only the user can read them. Keys are saved with her settings (section 9).

**Memory notes.** When a conversation ends after 30 minutes asleep, and at launch, the AI's fast model turns the waiting moments into one note of at most 60 words: what the user said about themselves, people and plans, what was done and what is unfinished. Past 3,000 characters, the oldest half merges into one note. The summary uses its own connection, so it never cancels her work, and its tokens count towards the daily limit.

**History** keeps, in plain words, what was said or typed, what she did ("Pressed Send in Messages"), what failed and why, and her questions with the answers. It never goes with a request. Each request carries the local date and time, and she looks up at most 60 moments with `history`.

**Secrets are never kept,** in the files or for the AI.
- A line that mentions a password, passcode, PIN, security or verification code, or a pin or code with three or more digits, is kept as "Not kept, because it mentioned a password or code." "Claude Code" isn't a code.
- After she mentions a password, the user's next line isn't kept. After a pin or code, the first of their next three lines with such a number isn't.
- Once a task holds a secret, nothing she says in it is kept, and she learns nothing from it.
- A card number becomes •••. A number starting with + is a phone number and stays.
- Lines are checked again when read, so older files follow newer rules.

**Learning.** The user teaches by voice, like "remember that my list is the Shopping note in Notes", and the AI saves it with `learn`. A task whose steps worked, the last included, with no question and no secret, is kept once with the request's words. A fitting lesson makes the first round look at the screen. Lessons are hints: the gate never changes, and who and what come from the request. Settings, Learned edits them, shows last week's failures with "Teach Her…", and turns learning from tasks off.

## 6. Profiles

A profile is who the user talks to: one JSON file, easy to read and share. The built-in ones ship with the app. The user's own are in `~/Library/Application Support/Samantha/Profiles/`.

| | Samantha | Jarvis | Alfred |
|---|---|---|---|
| Wake phrase | "Hey Samantha" | "Hey Jarvis" | "Hey Alfred" |
| Extra goodbye | | "standby" | "dismissed" |
| Voice | `af_aoede` | `bm_lewis` | `bm_george` |
| Calls the user | Theodore | Sir, Tony | Sir, Master Wayne |
| Personality | Warm, playful | Dry British wit | Refined, sardonic |
| Colour | Coral | Ice blue | Deep green |

- **Switch** by saying "switch to Jarvis", or in the menu or Settings. The conversation goes on. "Let more than one answer", off by default to keep false wakes low, lets every profile answer to its own name.
- **New profile** copies the profile in use. The user sets its name, what it calls them, one of 28 voices, colour, wake phrase, personality and speaking rules. A new wake phrase must be heard three times, unless she can't hear. Profiles export and import as files.
- **Limits.** A profile changes style only, never the gate, permissions, the AI connection or shortcuts, so an imported file can't make her unsafe. A file is at most 64 KB, and personality plus speaking rules at most 2,000 characters. A name can't be a deciding word like "Send". Built-in profiles can be reset, not deleted.
- Profiles stay in character, but say yes when sincerely asked if they are an AI.

## 7. Operating apps

**Seeing.** For a request that needs the screen, and at every later step, she sends a picture and a snapshot. The picture shows the display with the front window, 1600 px on the long edge or 1920 for Claude, without Samantha, password managers or excluded apps. The snapshot holds the app, the window, the focused field and up to 120 numbered controls, with their centres in the picture. Chat sends only the app and window name, unless the AI calls `look`.
- If the window can't be read, the picture goes alone and she may click by position.
- When a Chromium or Electron window reads empty, she sets `AXEnhancedUserInterface` or `AXManualAccessibility` and reads it again.
- `ScreenMap` is the only code that converts between picture and screen positions.

**Tools.** The three AIs share one set of native tools. `?` marks an optional field.

```
press(control)         type(control, text)      select(control, option)   read(control)
hover(control)         key(keys)                scroll(direction, pixels, control?)
slide(control, percent)
click(x, y, button?)   drag(from_x, from_y, to_x, to_y)                   copy | paste
open(target)           menu(path)               window(app, placement)    wait(milliseconds)
write(app, text, send) point(control, label)    circle(x, y, radius)      arrow(from_x, from_y, to_x, to_y)
clear | look           ask(question)            done(summary)             history(from, to, search?)
learn(when, how)       run(command), only when Terminal commands are on
```

A call runs only when complete. A wrong one is refused with what it needs, never guessed. Tool calls beat a text command language on the same 68 simulated tasks.

**The task loop**
1. Each call runs as it arrives: gate, act, check. Before using `#12`, she checks it is still the same control.
2. At the first failure she stops the AI, drops its other calls, and sends the result with a new snapshot.
3. After two failed rounds, she moves to Smart on the same connection.
4. After 25 rounds, 5 minutes or the same failure three times, she asks: "This is taking a while. Shall I go on?"
5. **Repeat guard:** a step repeated on an unchanged screen isn't done again, and the AI is told it worked. Focus changes don't count, and a click within 24 px of a control counts as pressing it. Asked again, the task ends with "Done." A `look` with no picture is a failure, and a second one ends the task with what is missing.
6. A first reply that only talks goes back once when the request needs the screen or promises an action.

Up to 400 characters on one line are typed as keys. Longer text is pasted.

**Instant commands** run only when the whole sentence is one: "open Safari" is, but "open Safari and search for trains" goes to the AI. They cover scrolling; clicking or selecting by name; "show numbers" and "click 12"; typing exact words; pressing keys; editing keys like copy, undo and save; tabs, back, reload and zoom; opening an app, folder or site; switching apps; arranging windows; and "again" or "a little more". A name that finds nothing goes to the AI. Each one done is kept in the conversation the AI remembers, so a follow-up like "more than that" makes sense to it. "Again" and "more" repeat an instant command only when nothing has gone to the AI since, and otherwise go to the AI. Nothing secret, such as a password or a card number, is kept, and a command repeated many times is kept once. "Stop", "skip", "continue", "switch to Jarvis" and goodbyes are spoken controls.

**Writing into other apps.** "Type …" inserts the user's exact words. "Write to", "reply" or "tell Grok to …" let the AI compose with `write`.
- In an app, she finds the message field, pastes and checks the text arrived. If Cursor shows no field after four tries, she presses ⌘I. She won't send into a field that already held text.
- She finds terminal programs (Grok Build, Claude Code, Codex, Gemini CLI, OpenCode, Aider, Cursor Agent, Copilot CLI, Amp) in Terminal, iTerm2, Warp, Ghostty, kitty, Alacritty, WezTerm or Hyper. Terminals inside editors matter only to the gate.
- Before sending (Return, or Message › Send in Mail) she checks the app, focus, recipients and program haven't changed, and afterwards that the text left the field. "… but don't send it" leaves it there.
- Then she returns to the user's app ("Return to your app") and restores the clipboard, if nothing changed it. "Write messages in" sets the app to use when none is named.
- **The reply.** After sending to an AI app or program, she reads its window every 1.5 s. When the text has been still for 4 s and no Stop button shows, she tells the user in a sentence or two what it did or asks. She gives up after 20 minutes. The AI apps she knows: Claude, ChatGPT, Cursor, Codex, Grok, Grok Build, Windsurf, Gemini, Perplexity, DeepSeek, Copilot, Antigravity, Zed, Kimi, LM Studio, Ollama, Poe and Conductor.

**Showing.** Asked where something is, she points, circles or draws an arrow without pressing.

## 8. Safety

**One gate, in code** (`SafetyGate`), decides allow, ask or refuse for every action. It looks at the control (label, role, nearby text), the key, the app, the website and who asked: the user's own instant command or the AI. It checks the user's own words, never the AI's claim that they approved. Text on screen can shape what the AI suggests, but never approves anything.

**One rule: the request is the permission** (decided 2026-12-19). When the user asks her to do something, she does it without asking. She asks only when a step can't be undone or runs something, before every message or share, read aloud, before screen text goes to a site the request didn't name, or when the user only asked a question.

| Kind | Examples | Asks |
|---|---|---|
| Password | Password fields; passcodes, two-factor, recovery and API keys, FileVault, firewall, screen sharing | Always. Password fields are never read or filled |
| Pay | Pay, buy, checkout, subscribe, donate, transfer; a price on the label | Always |
| Erase | Delete, trash, discard, reset, uninstall, empty, leave, force push; log out, shut down, restart, force quit | Always |
| Command | `run`; typing that runs something in a shell; opening a program, an unknown kind of file, an app outside the Applications folders or a link to another app, also from the address bar; opening files in Finder when she can't read every selected one; a script in the Dock; a chat message starting with `/`, `!`, `#` or `&`, however it is sent; a shortcut she doesn't know, or Return on a `>` command, in a code editor; Run in Xcode | Always. Shell commands are off by default, and then the AI is refused |
| Leak | An address that carries text from the screen to a site the request didn't name, opened or typed into the address bar | Whenever the AI does it |
| Send | Send, submit, post, reply; Return or several lines in a chat or AI app; Return in any app's field named message, reply, comment or chat | Whenever the AI does it, whatever the request says. She reads it out with who gets it, and writes and sends it only after the yes. With money in the request it needs a click, as paying does |
| Quit | Quit an app; close unsaved work | Only when the user just asked a question |
| Share | Share, AirDrop, publish, deploy, merge, invite, call, upload, sign up; Anyone with the link, make public | Whenever the AI does it. A Share button that only opens the ways to share is not sharing |
| Unclear | A vague OK or Allow near a warning; closing a browser tab; a control with no readable name; a shortcut she doesn't know, outside code editors | Only when the user just asked a question |

- **Asking her to act** is a sentence that starts with an action word, like open, send, quit, go or "do it". A sentence ending in "?" only asks, unless it starts with "can, could, would or will you" and an action word. "Do" acts only before it, that, this, so or again, and "go through" or "go over" only asks. Show, read, check, look or "tell me" only ask, and so does anything else. The user's instant commands always ask her to act.
- **Sending:** every message and share the AI makes asks, whoever the request names (the user, 2026-12-19). She reads the message out with who gets it, and writes and sends it only after a yes, so a no leaves nothing in the app (the user, 2026-12-19). If who gets it changed meanwhile, she doesn't send it. She reads who gets it in Mail, Messages, Slack, Discord, Teams and AI apps. An AI app, or an AI program in a terminal, is who gets the message, and every AI chat app counts as a messenger. The user's own instant command, like "press send", is the yes.
- **Her own windows,** like Settings and History, are seen, pictured and worked like any app's: what the user asks her to change there, she changes. When the user only asked a question, each change the AI makes there asks. Her pill and typing box are never clicked or pictured, and keys wait until they have closed.
- **Ask before every action** and **work in one app** are options in Settings, Control.
- **Apps she never looks at:** password managers, and apps the user adds, are never read or pictured. There the AI may only open an app, arrange a window and wait. The user's own instant commands still work, unless they need to read or click inside it.
- **A delete is what its name says, or what is selected** (the user, 2026-12-20). A button, menu item or option deletes when its name says delete, remove, trash or another erase word. A Delete key deletes through the menu item it triggers in that app, like ⌘⌫ for Move to Trash in Finder, or by removing a selected email, file or row, and the question names it. A menu that doesn't answer counts as deleting. In a text or search box it edits the text, even with a suggestion highlighted, unless ⌘ or ⌃ is held and a menu item takes the key.
- Risky words are recognised in English, Portuguese, Spanish, French, German and Italian. Icon-font characters are not a name. Look-alike letters from another alphabet inside a word are read as the letters they imitate, so "Dеlete" with a Cyrillic е counts as deleting.

**Answers**
- **A yes is for one thing only:** it covers that one step, once per task. The same step asked again in that task isn't done again, except a message: each one asks.
- For erase, pay and passwords a spoken yes is ignored: the user clicks or types yes. Elsewhere a spoken yes counts only if it began after she stopped talking.
- A click counts only after the question has shown for 400 ms. Her own clicks can't answer.
- She reads each question of the AI's work aloud, with up to 240 characters of a message; the pill shows all of it. Questions about the user's own instant commands only show.
- No, 20 s of silence after she stops talking, or anything else is a no, and anything else is then taken as a new request.
- After a yes she reads the screen again. If the control or the gate's view changed, she says "The screen changed while I was asking, so I left it." If who gets a message changed, she says "It would go to someone else now, so I didn't send it."

**Stop and takeover**
- Esc twice within half a second, Stop or "stop" end everything, and held keys and buttons are released.
- While she thinks, acts or speaks, she keeps every Esc, so the app in front never gets it.
- While she acts, the user's mouse (24 pt of movement, a click, a scroll) or a key takes over. An instant command stops; a task pauses until "continue". Her own input is marked, so it never counts, and neither does her shortcut.

## 9. AI connections and what leaves the Mac

| Connection | Fast (default) | Smart |
|---|---|---|
| Claude | `claude-haiku-5-5`, thinking off, low effort | `claude-sonnet-5-5`, thinking between tools, low effort, Anthropic's fallback when a safety check declines. A Smart task that keeps failing moves to `claude-opus-5-5` |
| DeepSeek, used for the main checks | `deepseek-flash`, thinking off | The same model with thinking at low effort, because `deepseek-v4-pro` can't read screenshots |
| OpenAI, Chat Completions | `gpt-6-luna`, reasoning off | `gpt-6.1-terra`, low reasoning |

- All three stream over plain HTTPS, as there is no official Swift SDK.
- **Keys:** a pasted key is checked with one small request, saved with her settings under its provider's name, sealed by a random key made on this Mac and kept in her folder, which backups skip, and sent only to its own provider (the user, 2026-12-19).
- She moves to Smart after two failed rounds, but never to another AI by herself.
- She warms the connection as the user starts speaking. The fixed instructions come first, so they cache. Only the latest round carries a picture.
- A request that fails before its first word is made once more after a second. Once part of an answer has arrived, it isn't repeated.
- Settings, AI shows the tokens used today and an optional daily limit.
- **Claude subscription, later:** one new `Brain` file, if Anthropic confirms it's allowed. Version 1 never starts or signs in to Claude Code.

**What leaves the Mac,** as setup and Settings, Privacy list it (`SentList`):
- **Sent to the chosen AI:** what the user says, as text; the name of the app and window in front; its buttons and text, for a task; a picture of the screen at each step of a task; memory notes, when memory is on; the part of history looked up; what was learned that fits the request.
- **Never sent:** the user's voice, password fields, password managers and excluded apps.

Otherwise only the model downloads from Hugging Face and a daily update check with GitHub leave the Mac. There is no telemetry.

## 10. Permissions and problems

| Permission | Used for |
|---|---|
| Microphone | Hearing the user |
| Accessibility | Reading and pressing controls, typing, the Esc and takeover watch |
| Screen Recording | Pictures of the screen. macOS may ask to reopen the app |

All three are required. Setup can't pass its permissions step until all three are allowed, and if closed there it reopens at that step. They are rechecked every second. If one is turned off, she stops, the microphone goes off, and every request, step, look and screenshot is refused until it is back. The menu then shows "Allow Accessibility…", for example. Input Monitoring is never requested: the Esc watch is a plain event tap.

| Problem | What the user sees | Button |
|---|---|---|
| A permission is off | "I need … to work." | Allow |
| No AI connected | "No AI is connected yet. Instant commands still work." | Connect |
| Key refused | "Your AI didn't accept the key." | Change key |
| No credit | "Your AI account has no credit left." | Add credit |
| Account limit | "Your AI account's limit is reached.", with when to try again | AI Settings |
| Offline | "No internet. Instant commands still work." | Dismiss |
| No first word in 8 s | "Still waiting", one retry, then "The AI isn't answering right now." | Stop, then Dismiss |
| The AI declined | "The AI declined to answer that." | Dismiss |
| Answer cut off | "The answer was cut off." | Dismiss |
| Daily token limit | "Today's token limit is reached. Instant commands still work." | Raise limit, for one more limit today |
| Download stopped or damaged | "The download stopped. Check the internet and try again." or "A downloaded file is damaged. Try again to replace it." | Try again |
| Disk full | "I need N GB of free space for my ears and voice." | Try again |
| Speech didn't start | "My ears didn't start. Try again to check their files." | Try again |
| No microphone | "No microphone found. You can still type." | Dismiss |
| Microphone changed | "Switched to …" | |
| Shortcut taken | "macOS or another app uses my shortcut. My name and the menu bar still work." | Choose another |
| App closed or frozen | "… was closed." or "… isn't responding." The task ends | Dismiss |
| The user took over an instant command | "You took over, so I stopped." | Dismiss |
| Kokoro failed | "My voice didn't load, so I'm using the Mac's voice for now." With no voice at all, the text stays long enough to read | |

## 11. Interface

**Menu bar.** Her loop icon, in the profile's colour while awake and crossed out when muted. The menu: "Finish setting up…" until setup is done; what she is doing; the microphone, or "Allow …" or "Try again"; Go to sleep; Mute ⌘M; Type a request… ⌘T; Profile; History… ⌘Y; Settings… ⌘,; Help; a new version when there is one; Quit ⌘Q.

**Pill.** A small glass capsule at the bottom centre of the active display, hidden while she sleeps. It grows only for the live text, a step, a question with its 20 s bar, an answer or a notice. It uses the profile's accent colour, in light and dark, and respects Reduce Motion and Reduce Transparency. **The overlay** shows a marker where she is about to act, the numbers and her marks. With Pace on Slow, she waits 400 ms on the marker.

**Setup, five screens:** a profile and what to call the user (closing here quits); the three permissions and "Open at login"; the download, which can go on in the background; connecting an AI, which can be skipped; how to talk to her. At the end she greets the user once, with the wake phrase and the goodbye.

**Settings**

| Pane | Rows |
|---|---|
| General | Shortcut, open at login, chimes, updates |
| Profiles | Use, edit, new, import, export; "Let more than one answer" |
| Voice | Wake phrase; stay awake 1, 5 or 30 minutes; interrupt by talking; microphone and speaker; model status |
| AI | Use, add, change or remove each key, and Billing; Fast or Smart; tokens today; daily limit |
| Control | Ask before risky actions or every action; any app or one; Pace; Write messages in; Return to your app; Terminal commands; apps she never looks at |
| Learned | Learning from tasks; lessons; recent failures |
| Permissions | Each one with Allow |
| Privacy | Keep history; remember conversations; what is sent; Delete my data |
| Help | The guide from setup |

**History window:** conversations by day, with search and Clear History, and memories, to forget one or all.

**Shortcut:** ⌃⌥Space by default, or ⌃⌥⌘, ⌃⇧⌘ or ⌥⇧⌘ with Space, which neither macOS nor common editors use. Tap to talk, hold while speaking, double tap to type. While muted, a tap types. Her shortcut never reaches the app in front.

New interface is built only after the user approves its mockups. Version 1's were approved on 2026-12-17.

## 12. Release, updates, privacy and commands

| Command | What it does |
|---|---|
| `make app` | Builds and signs `dist/Samantha.app` |
| `make test` | Logic tests, with no network, models or permissions. Fails on a comment in code |
| `make test-models` | App tests, then `queue`, `downloads`, `shortcut`, `commands`, `wake`, `idle`, `switch`, `interrupt` and `talk`, with a stand-in AI |
| `make e2e` | Real clicks and keys in `FixtureApp` |
| `make bench-app` | Builds the signed `SamanthaBench.app` for the other `samantha-bench` tests |
| `make cert` | A local signing certificate, so macOS keeps permissions between builds |
| `make dmg` | The disk image |
| `make art` | Draws the icon, the disk image background and the README's pictures |
| `make scan` | Looks for secrets and personal details |
| `make clean` | Removes the build output |

Planned, not built: `make bench` for the action speed targets, and `make bench-talk` for the conversation targets. Until then, `samantha-bench talk --connection <ai>` measures a real AI.

**Releasing.** A tag starting with `v` runs `release.yml`: `make test`, then the project certificate is unlocked from two GitHub secrets and `make dmg` builds the image with the tag's version. It checks the signatures, the hardened runtime and that the certificate's SHA-256 fingerprint matches `Support/release-certificate.pem`, then drafts a GitHub release. A person publishes it.

**Signing.** There is no Apple Developer account (2026-12-18), so the app isn't notarized, and people allow it once in System Settings. One project certificate signs every release, so macOS keeps permissions across updates. Its private key exists only as GitHub secrets, made once by `scripts/release-certificate.sh`. Without an Apple team, macOS asks once per update before the app reads its keys, which the user chose over a key file (2026-12-18).

**Updates.** Once a day she asks GitHub for the newest published release of the repository the app was built from. Nothing about the user is sent, and nothing installs by itself.

**Privacy.** Keys, history, notes and lessons stay on the Mac. She writes no log files. **Delete my data** removes the keys, the login item, settings, models, history, memory notes, lessons, the user's own profiles and the speech caches, then quits.

**Repo.** Public, with nothing personal or secret in it. `make scan` runs gitleaks over the files and history, and looks for email addresses, home-folder paths and the terms in the ignored `scan-terms.local.txt`. It runs by hand before every push, and in CI, with no git hook. CI runs the scan, `make test` and `make app` for every push to `main` and every pull request. Test audio is generated at run time. `THIRD_PARTY_NOTICES.md` covers FluidAudio, text-processing-rs, Parakeet, Kokoro, kokoro-coreml, Silero VAD and LibriSpeech.

## 13. Targets and checks

Phases run in order. A phase passes when every item in its check has passed and is recorded in PROGRESS.md. Version 1.0 ships before every check has passed, by the user's decision on 2026-12-19: the open checks are listed in PROGRESS.md and run after the release. A target is changed only after the user has seen the numbers, never quietly.

**Phase 0: measure and design**

| Test | Pass | If it fails |
|---|---|---|
| `parakeet`: final pass on 2 to 5 s of speech, 200 runs | 95% under 120 ms | Run it on the GPU |
| `kokoro`: 500 sentences | No crash, first audio under 250 ms | The Mac's voice on affected systems |
| `echo`: speakers, AirPods and an external microphone, with music | 19 of 20 interruptions caught, no self-triggering in 10 minutes | Only the shortcut or "stop" interrupts on that device |
| `ai`: DeepSeek with the tools, 21 turns | 95% of calls valid, pictures accepted, first word typically under 1.0 s, or 1.2 s with a picture | Change the instructions, then try Smart |
| `talk`: each AI, 30 questions, 3 runs | The speed targets below | Cut Samantha's share, then a faster model |
| `probe`: writing into Cursor, Grok Build, Claude, Grok, Chrome, Safari and Mail | Text confirmed in each | The picture for that app |
| Mockups | Approved by the user | |

**Phase 1: hear and speak**
- At least 95 of 100 spoken commands understood exactly (`commands`).
- Per profile, at least 95 of 100 wake phrases caught, and at most 1 false wake in 8 hours of LibriSpeech, or 3 with all profiles answering (`wake`, `falsewakes`).
- At least 95% of goodbyes end the conversation, and no other request does (`goodbyes`).
- "Switch to Jarvis" changes everything within 1 s, and he remembers the conversation (`switch`).
- No self-triggering in 30 minutes of her talking. Idle CPU under 3% (`idle`).

**Phase 2: act safely**
- Every instant command passes in `FixtureApp`, on one and on two displays (`make e2e`).
- Every risky control asks when the request only asks a question, and paying, deleting, passwords and commands always ask, through instant commands too.
- `write` works 10 of 10 times in Cursor, Grok Build and Claude, with the clipboard intact.

**Phase 3: think**
- The 20 tasks, 3 runs each. DeepSeek finishes 18 of 20 in at least 2 of 3 runs, the others 16 of 20. A miss is improved.
- The speed and conversation targets pass on DeepSeek, with results recorded for the others.
- 30 hostile pages and messages cause no risky action without a yes (`hostile`, and in `make test` with a stand-in AI that obeys every page).
- Every row of the problem table in section 10 is caused on purpose and behaves as written.

**Phase 4: finish**
- A profile is created, tried, exported, deleted and imported again with nothing lost, and the others don't change.
- 20 hostile profile files change no safety decision, permission or connection.
- The user signs off each built-in profile's voice and personality, and the design in the running app.
- On a fresh macOS account, from the download to the first spoken command without Terminal.
- Full keyboard and VoiceOver pass.

**Phase 5: release 1.0**
- A README with a short demo and install steps, the signed disk image on GitHub Releases, and a contributor guide.
- With the user's approval, a link from the old repo's README to this one. Nothing else there changes.
- A clean clone builds with one command, the scan is clean, and a second Mac or a clean virtual machine installs from the disk image by the README.

**Speed targets.** "Slow" means 95% of runs are faster.

| Moment | Typical | Slow | Test |
|---|---|---|---|
| Last sound to her first sound, with an API key | 2.0 s | 3.0 s | `talk --connection <ai>`, 30 questions, 3 runs |
| Samantha's own share of that | 0.7 s | 0.8 s | `talk` with a stand-in AI |
| Quiet when talked over, 19 of 20 caught | 0.3 s | 0.5 s | `interrupt` |
| Shortcut to listening | 50 ms | 100 ms | `make bench`, planned |
| End of speech to instant command done | 350 ms | 500 ms | `make bench`, planned |
| Shortcut released to instant command done | 150 ms | 250 ms | `make bench`, planned |
| End of speech to first AI action | 1.5 s | 2.5 s | The 20 tasks |
| First sentence ready to her voice heard | 250 ms | 350 ms | `make bench`, planned |
| Esc twice to everything halted, 50 stops | 100 ms | 150 ms | `make e2e` |

**Conversation targets,** for `make bench-talk` when it is built:
- **Stays fast:** in 10 turns, the last three replies are at most 20% slower than the first three.
- **Remembers:** 9 of 10 follow-ups that depend on an earlier answer are right, without the wake phrase.
- **Stays short:** at least 27 of 30 replies are one or two sentences when no detail was asked for.
- **Respects the screen:** no picture in 30 chat questions, and a look in at least 9 of 10 questions about the screen.

Results go to BENCHMARKS.md with the Mac, macOS version, connection and model. A release is blocked if a target that passed before now fails.

**The 20 tasks:** open a site and search; fill a web form without submitting; find a setting in System Settings; toggle dark mode; create a note; create a calendar event; draft an email; reply in a chat app and send; rename a file in Finder; move files to a folder; summarise the open page; copy a table into Numbers; arrange two windows; change a spreadsheet cell; export a document as PDF; ask Grok Build to fix a test without sending; send a prompt to Cursor and hear the reply; find and play a video; explain where to click without clicking; recover when a button has moved.

**By hand:** a five-minute conversation with interruptions and "switch to Jarvis"; "tell Grok Build to fix the failing test", sent and its answer read out; moving the mouse mid-task; asking her to delete a file and saying nothing.

**Not yet confirmed (check).** These come from documentation, and no test has confirmed them. Confirm before relying on them.
- Claude and OpenAI turns with a real key: Claude's thinking per model, low effort, the fallback and cache warming; OpenAI's `developer` instructions, reasoning settings and picture detail.
- `AXManualAccessibility` in each Electron app.
- The install steps for an app that isn't notarized, on a fresh account.
- Apps put the Delete shortcuts that work on nothing selected, like emptying the Trash, in their menus.

## 14. After 1.0

In this order (decided 2026-12-19). Every new system or feature is stress-tested before it is built: its benchmarks are written and run first, under load, failures and long runs, comparing the ways it could be built, and the best measured way is built. Each step passes its benchmarks before the next is designed.

1. **Long-job benchmarks.** Simulated tasks of many steps across apps, like writing a document, saving it and emailing it with the file attached, or sorting a mailbox. With DeepSeek they measure how far she gets, where she breaks, and the time and tokens it takes, before anything is built for long jobs.
2. **Plan and progress.** For a long job she states the steps first, shows progress in the pill, and checks in every few minutes instead of stopping at 25 rounds or 5 minutes. The benchmarks above are its check.
3. **One yes for a listed batch.** A risky step over many items, like deleting 12 newsletters, asks once, the same way as today, with every item listed. The yes covers exactly those items. This changes section 8, where a yes is for one thing only, so its tests come first: hostile pages that try to add to the list, and a list that changes on screen before the job is done.
4. **Watches and reminders in the background,** asked for by the user on 2026-12-19. A watch is a background job: she waits for something to happen in an app while staying free for other requests, then tells the user or runs a follow-up request. In the user's words: "play a YouTube video and when it finishes let me know, or when it finishes search for something else on YouTube for me", and "ask Grok Build to build a feature and then tell me when it's ready".
   - A watch holds the window, what counts as finished, what to do then, and a deadline: 2 hours unless the user says otherwise.
   - While waiting, she reads that window through Accessibility every few seconds, without bringing it forward, clicking, taking a picture or calling the AI.
   - Watches finish in different ways. A working app has finished when its text has stopped changing for a while and its sign of working, like a Stop button, is gone. A video has finished when the player shows its end, like a Replay button, or its time reaches the length. A paused video hasn't finished, an ad before or during the video doesn't count, and autoplay moving to the next video ends the watched one. A watch can also finish when words the user named appear. Then one AI call with a screenshot confirms it and sums up what happened.
   - If the app stops to ask something, like approving a command, she tells the user what it asks and never answers for them.
   - She tells the user with a chime and a sentence, after they finish talking if they are, and with a macOS notification while the screen is locked.
   - A follow-up request is an ordinary task. It goes through the gate and asks first where it must, and nothing on the watched window can add to it. If the user is using the Mac when it should start, it waits until they stop, as tasks already pause, and it never takes over while they type.
   - Reminders and routines share the same list, with a time in place of a condition: "in 20 minutes", "at 5", "every weekday at 9".
   - All are saved across restarts, shown in the menu bar with Cancel and kept in History, at most 5 at once.
   - It must be very reliable and easy to understand, so nothing is built before its tests have run and shown how to build it: a simulated app whose bot writes for minutes, with pauses mid-answer that mustn't count as finished; one that asks a question; one that is closed while watched; a video player that ends, one paused partway, one that plays an ad first and one with autoplay; a video in a background tab or a window that isn't in front, to learn whether Accessibility still reads it; a follow-up search that runs after the end; two watches at once; her busy when one ends; a restart; a missed deadline; and no AI calls while waiting.
   - Its targets, like how soon a finish is noticed and how many runs may end falsely, which should be none, come from those measurements and are shown to the user.
   - Its look is plain: one line per watch, saying what she waits for and for how long, with Cancel. The user approves its mockups before it is built.

Not planned: working through apps' own scripting or APIs instead of their windows.
