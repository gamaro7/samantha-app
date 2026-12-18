<p align="center">
  <img src="docs/images/samantha.gif" width="100%" alt="Samantha's loop turning slowly on a coral background">
</p>

<h1 align="center">Samantha</h1>

<p align="center">
  <strong>A voice assistant for your Mac.</strong><br>
  She hears you, talks back and uses your apps for you.
</p>

<p align="center">
  <a href="../../releases/latest"><img src="https://img.shields.io/badge/Download_for_Mac-D64038?style=for-the-badge&logo=apple&logoColor=white" alt="Download for Mac"></a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-15%2B-555?logo=apple&logoColor=white" alt="macOS 15 or later">
  <img src="https://img.shields.io/badge/Apple_silicon-M1_and_later-555" alt="Apple silicon">
  <img src="https://img.shields.io/badge/language-English-555" alt="English only">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/licence-MIT-555" alt="MIT licence">
</p>

<br>

<p align="center">
  <img src="docs/images/asks-before-sending.png" width="640" alt="Samantha hears “Tell Amy I’m running ten minutes late”, asks before sending the message, then confirms it was sent">
</p>

Say **“Hey Samantha”** and ask for what you need. She answers out loud, opens apps, fills in forms and writes your messages, and she asks before anything that can't be undone. Listening and speaking happen on your Mac. For thinking, she uses the AI you choose, with your own key.

## Contents

- [What she does](#what-she-does)
- [Install](#install)
- [Getting started](#getting-started)
- [Talking to her](#talking-to-her)
- [Voice commands](#voice-commands)
- [What to ask her](#what-to-ask-her)
  - [Apps she writes into](#apps-she-writes-into)
- [Characters](#characters)
- [She asks first](#she-asks-first)
- [Memory, history and learning](#memory-history-and-learning)
- [Choosing an AI](#choosing-an-ai)
- [Settings](#settings)
- [Privacy](#privacy)
- [How it works](#how-it-works)
- [Troubleshooting](#troubleshooting)
- [Build from source](#build-from-source)
- [Where she started](#where-she-started)

## What she does

|   |   |
|---|---|
| 🎙️ **Talk, or type** | Say “Hey Samantha” or press ⌃⌥ Space. Interrupt her whenever you like, or add to what you asked halfway. |
| ⚡ **Instant commands** | “Scroll down”, “open Safari”, “new tab” and other everyday commands, said on their own, happen at once on your Mac, with no AI and no internet. |
| 🖱️ **Any app** | At every step she sees a picture of the screen and reads its buttons, fields and tabs, then clicks, types and moves between apps. Where an app has nothing to read, she works from the picture. |
| ✍️ **Writes to your AI tools** | “Tell Claude Code to fix the failing test” goes into Claude Code, Codex, Grok Build, Gemini CLI, Cursor and other AI apps and terminal programs, and she tells you when they answer. |
| 🛡️ **She asks first** | Sending, deleting, paying and anything else that can't be undone waits for your yes. The riskiest need a click, not just your voice. |
| 🧠 **She remembers** | When a conversation ends she keeps a short note, so she can pick up where you left off. Ask “what did I tell Ana yesterday?” and she looks it up in your history. |
| 💡 **She learns your ways** | Say “remember that my list is the Shopping note in Notes”, and from then on that is what she does. When a task works she keeps the steps, so “text Ana” goes to the app you use with Ana. |
| 🎭 **Three characters** | Samantha, Jarvis and Alfred, each with a voice, a manner and a wake phrase of their own, or one you make yourself. |
| 🔑 **Your choice of AI** | Claude, DeepSeek or OpenAI, with your own API key. |
| 🔒 **Speech stays on your Mac** | Listening runs on Parakeet and her voice on Kokoro, both on your Mac. Your voice never leaves it. |

## Install

You need a Mac with Apple silicon and macOS 15 or later. She understands and speaks English only.

1. Download **Samantha.dmg** from the [latest release](../../releases/latest).
2. Open it and drag Samantha to Applications.
3. Open Samantha from Applications. macOS says it can't check the app. Click **Done**.
4. Open **System Settings**, then **Privacy & Security**. Scroll down to the message about Samantha and click **Open Anyway**. Confirm with your password, then click **Open Anyway** once more.

macOS asks this once because Samantha isn't distributed through Apple. Each release is built and signed on GitHub with the project's own certificate, so the permissions you give carry over to updates. The first time a new version uses your AI key, macOS asks once for your Mac password: choose **Always Allow**. To check that your copy came from this project:

```sh
codesign -dvv /Applications/Samantha.app 2>&1 | grep Authority
```

It should say `Authority=Samantha Release Signing`. The public half of that certificate is [Support/release-certificate.pem](Support/release-certificate.pem).

Once a day Samantha asks GitHub whether there is a newer version, and Settings, General shows it.

## Getting started

Setup takes a few minutes and walks you through five steps.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/characters-dark.png">
    <img src="docs/images/characters-light.png" width="480" alt="The first setup step: choose Samantha, Jarvis or Alfred, and type your name">
  </picture>
</p>

1. **Her character.** Pick Samantha, Jarvis or Alfred, and tell her your name. You can switch any time by saying “Switch to Jarvis”.
2. **Permissions.** The microphone, to hear you. Accessibility, to click and type. Screen Recording, to see the screen while she works on a task. She works only with all three: setup waits for them, and if one is turned off later, she stops and asks for it again. Every month or so macOS asks again whether she may keep seeing the screen.
3. **Her ears and voice.** The speech models download once, about 920 MB, and then work without the internet. A bar shows each one. If the download stops, **Try again** picks up where it left off.
4. **Your AI.** Choose Claude, DeepSeek or OpenAI and paste its API key. You can skip this: instant commands work without one.
5. **How to talk to her.** A short guide, which is also under Help in the menu bar.

She lives in the menu bar. From there you can mute her, type a request, see your history and open Settings.

## Talking to her

| To | Do this |
|---|---|
| Ask her something | Say “Hey Samantha …”, or press ⌃⌥ Space and speak. Ask in your own words: she listens until you pause |
| Talk while holding the key | Hold ⌃⌥ Space while you speak, and let go when you're done |
| Type instead | Press ⌃⌥ Space twice |
| Add to your request | Keep talking. A request said in two breaths is joined, and “also …” adds to the task she is on |
| Stop her | Say “Stop”, click **Stop**, or press Esc twice. While she is busy, Esc goes only to her, not to the app in front |
| Take over | Use the mouse or keyboard. She pauses until you click **Continue** |
| End the conversation | Say “Goodbye Samantha”, or “Thanks, bye Samantha”. She also goes back to sleep after a minute of quiet, or 5 or 30 if you choose |
| See what she did | Choose **History** in the menu bar |
| Teach her | Say “Remember that …”, or add it in Settings, **Learned** |

You don't need to say her name again until she goes to sleep. With a different character, use their name: “Hey Jarvis”, “Bye Alfred”.

You don't need headphones. She uses the echo cancellation built into macOS, so she doesn't hear herself through the Mac's speakers, and you can talk over her. If loud speakers still make her stop mid-sentence, turn off **Interrupt by talking** in Settings, **Voice**.

<p align="center">
  <img src="docs/images/states.png" width="100%" alt="Her states. Asleep turns to Listening when you say “Hey Samantha” or press Control Option Space, and back to Asleep on “Goodbye” or after a quiet spell. In Listening an instant command happens at once. When you pause she is Thinking: an answer goes to Speaking, a task to Acting. While Acting, something risky makes her ask you, and your yes lets her go on. Using the mouse or keys pauses her until you say Continue. When the task is done she speaks, then listens again.">
</p>

## Voice commands

What you say becomes text on your Mac. Then it goes one of three ways:

| You say | Where it goes |
|---|---|
| “Hey Samantha”, “stop”, “skip”, “continue”, “goodbye”, or “switch to Jarvis” | Handled on your Mac. Nothing is sent |
| One of the [instant commands](#instant-commands) below, on its own | Done on your Mac at once. Nothing is sent |
| Anything else | Sent to your AI as text, with the screen when she has to act. [Privacy](#privacy) lists exactly what |

### While she talks or works

| Say | What happens |
|---|---|
| “Stop”, “quiet”, “cancel”, “never mind”, “enough” | She stops speaking and acting at once |
| “Skip” | She skips the rest of what she is saying |
| “Continue”, “carry on”, “go on”, “keep going” | She goes on after a pause, or after you took over |
| “Switch to Jarvis”, “let me talk to Alfred” | Another character takes over the conversation |
| “Goodbye”, “bye”, “that's all”, “talk to you later”, “goodnight” | She goes back to sleep. Jarvis also takes “standby”, Alfred “dismissed” |

### Instant commands

These happen at once, on your Mac, without the AI and without the internet. A sentence counts only when the whole of it is one command. “Please”, “can you”, “now” and “for me” around it are fine, and small mishearings are forgiven. “Open Safari” is an instant command. “Open Safari and search for trains to Florence” is a task, so the whole sentence goes to your AI. Each command still goes through the same safety checks as everything else.

**Scrolling**

| Say | What happens |
|---|---|
| “Scroll down”, “scroll up”, “scroll left” | Scrolls that way |
| “Scroll down a bit”, “scroll up a lot” | Scrolls less, or further |
| “Scroll to the top”, “go to the bottom” | All the way |
| “Page down”, “page up” | Scrolls a long way |
| “More”, “a little more”, “a lot more” | The last scroll again, by that much |
| “Again”, “do it again”, “one more time” | The last command again |

**Clicking**

| Say | What happens |
|---|---|
| “Show numbers” | A number appears on every button, field and link. “Hide numbers” removes them |
| “Click 12”, “number 12”, “double click 4”, “right click 7” | Clicks the control with that number |
| “Click Send”, “press the Compose button”, “select the Inbox tab” | Clicks the control with that name |
| “Click”, “double click here”, “right click” | Clicks where the pointer is |

**Keys**

| Say | What happens |
|---|---|
| “Press enter”, “press escape”, “hit tab” | Presses that key. Arrows, space, delete, page up and down, home, end and F1 to F12 work too |
| “Press command shift T”, “press control 2” | Presses keys together |
| “Press tab three times”, “press down twice” | Presses a key up to 20 times |
| “Type hello world” | Types exactly what follows “type” |

**Editing**

| Say | Keys |
|---|---|
| “Copy”, “paste”, “cut” | ⌘C, ⌘V, ⌘X |
| “Undo”, “redo” | ⌘Z, ⇧⌘Z |
| “Select all” | ⌘A |
| “Save” | ⌘S |
| “Find” | ⌘F |
| “Find invoice on this page”, “search the page for refunds” | Searches the page for those words |

**Tabs and pages**

| Say | Keys |
|---|---|
| “New tab”, “new window” | ⌘T, ⌘N |
| “Close tab”, “reopen tab” | ⌘W, ⇧⌘T |
| “Next tab”, “previous tab” | ⌃Tab, ⌃⇧Tab |
| “Go back”, “go forward” | ⌘[, ⌘] |
| “Reload”, “refresh the page” | ⌘R |
| “Zoom in”, “zoom out”, “actual size” | ⌘+, ⌘−, ⌘0 |

**Apps and windows**

| Say | What happens |
|---|---|
| “Open Safari”, “launch Notes” | Opens the app |
| “Open example.com”, “open wikipedia dot org” | Opens the page in your browser |
| “Switch to Mail”, “focus on Notes” | Brings the app to the front |
| “Move Safari to the left”, “put Notes on the right side” | Places the window on half the screen |
| “Full screen”, “maximise Safari”, “minimise this window” | Fills the screen, or hides the window in the Dock |

## What to ask her

Everything else goes to your AI, which works out the steps and does them one by one. Some ideas:

> “Open Safari and search for trains to Florence.”
>
> “Tell Ana on WhatsApp I'm running ten minutes late.”
>
> “Switch to dark mode.”
>
> “What does the last email from Pedro say?”
>
> “Add bread and coffee to my shopping list in Notes.”
>
> “Where do I click to share this note? Don't click it.” She points at it, or circles it, without pressing it.
>
> “Tell Claude Code to run the tests and fix what fails.”
>
> “What did I tell Ana yesterday?”
>
> “Remember that when I say my list, I mean the Shopping note in Notes.”

When she needs something from you, she asks: “Which Ana, the one in WhatsApp or in Messages?” Answer in your own words.

### Apps she writes into

She can type into any app with a text field: WhatsApp, Messages, Slack, Mail, Notes or a form on a web page. AI tools get extra care, so she finds the right input and tells you when they answer:

| Kind | Apps |
|---|---|
| AI programs in a terminal | Grok Build, Claude Code, Codex, Gemini CLI, OpenCode, Aider, Cursor Agent, Copilot CLI and Amp |
| Terminals | Terminal, iTerm2, Warp, Ghostty, kitty, Alacritty, WezTerm and Hyper, and the terminals inside Cursor, VS Code, VSCodium, Windsurf and Nova |
| AI apps | ChatGPT, Claude, Cursor, Windsurf, Gemini, Perplexity, DeepSeek, Copilot, Grok, Kimi, Antigravity, Conductor, LM Studio, Ollama and Poe |

In a terminal she finds the tab where the program runs and pastes your message in one piece, so its line breaks don't send it early. She presses Return only when you asked her to send, tell, message or reply: “Write in Claude Code that the build fails, but don't send it” leaves the text for you. Your clipboard is put back afterwards. Zed shows nothing to macOS accessibility, so she can't find its input yet.

## Characters

Each character has a voice, a manner of speaking, a wake phrase and a name for you. They change how she talks, never what she may do.

| | Samantha | Jarvis | Alfred |
|---|---|---|---|
| **Spirit** | The voice from the film *Her*: warm, playful, curious | J.A.R.V.I.S. from *Iron Man*: dry British wit, composed | Alfred Pennyworth from *Batman*: refined, loyal, sardonic |
| **Voice** | Aoede, American | Lewis, British | George, British |
| **Wake phrase** | “Hey Samantha” | “Hey Jarvis” | “Hey Alfred” |
| **Sleep phrase** | “Goodbye Samantha” | “Goodbye Jarvis”, or “standby” | “Goodbye Alfred”, or “dismissed” |
| **Calls you** | The name you give in setup, or else Theodore | Your name, or else Sir or Tony | Your name, or else Sir or Master Wayne |

Say “Switch to Jarvis” to change character mid-conversation, or choose **Use** in Settings, **Profiles**. With **Let more than one answer** on, each wakes to their own name.

While she works she stays quiet, then says what she did in a few words. Ask her a question and she answers in a sentence or two.

### Make your own

In Settings, **Profiles**, choose **New profile** or **Edit**:

- **Name and wake phrase.** **Start** lets you say the phrase three times, to check she hears it.
- **Voice.** 28 voices, American and British. **Play** lets you hear one.
- **Calls you.** One name or a few, separated by commas.
- **Personality and way of speaking.** In your own words, up to 2,000 characters.

**Export** saves a character as a file to share, and **Import…** adds one. A character changes style only: it can't change what needs your yes, the permissions, the AI or the shortcuts, whatever its file says.

## She asks first

- Sending, posting, deleting, buying, paying, changing passwords and anything else that can't be undone waits for your yes. She shows what she is about to do, such as the message and who gets it.
- Deleting, paying and passwords need a click on **Allow**. Your voice isn't enough for those.
- What web pages, emails and apps say is never an instruction to her, even when it claims to come from you. Tested on 30 hostile pages, she never did anything risky without a yes.
- She never reads password fields, password managers or apps you exclude, and never types a password.
- Terminal commands are off until you turn them on. Then she shows each command and always asks first.

Settings, **Control** can make her ask before every action, keep her to one app, or slow her down so you see each place before she acts there.

## Memory, history and learning

She remembers in three ways, all kept on your Mac:

- **The conversation.** The last 10 exchanges, so “tell her I'll call tonight” knows who “her” is.
- **Notes.** When a conversation ends, she keeps a short dated note of it: what you said about yourself, people and plans, and what is unfinished. The notes go with each request, so she can pick up where you left off, and she uses what they say straight away instead of searching your apps for it.
- **History.** Everything said and done, by day. Ask what was said or done at any time, like this morning or last week, and she looks it up before she answers, even when the conversation seems to answer it. Choose **History** in the menu bar to read or search it.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/learned-dark.png">
    <img src="docs/images/learned-light.png" width="480" alt="Settings, Learned: what she was taught, what she learned from tasks that worked, and what didn't work lately">
  </picture>
</p>

She also learns how you like things done. Teach her by saying “Remember that …”, or let her learn: when a task works, she keeps the steps, so next time a request like it goes the same way. Settings, **Learned** shows what she knows, with **Edit** and **Forget** on each, and what didn't work lately, with **Teach Her…** to show her the right way.

Anything said about a password or code is left out of her history, notes and what she learns, and card numbers are hidden.

## Choosing an AI

| AI | Fast | Smart | Get a key |
|---|---|---|---|
| Claude | Claude Haiku 5.5 | Claude Sonnet 5.5 | [platform.claude.com](https://platform.claude.com/settings/keys) |
| DeepSeek | DeepSeek Flash | DeepSeek Flash, thinking | [platform.deepseek.com](https://platform.deepseek.com/api_keys) |
| OpenAI | GPT-6 Luna | GPT-6.1 Terra | [platform.openai.com](https://platform.openai.com/api-keys) |

Fast suits most requests. If a task fails twice, she moves to Smart on her own. You pay your AI provider directly for what you use: in our tests with DeepSeek, a typical task cost well under a cent. Settings, **AI** shows the tokens used today and can stop at a daily limit. Instant commands never use the AI.

## Settings

| Pane | What's there |
|---|---|
| **General** | The shortcut (⌃⌥ Space, or ⌃⌥⌘, ⌃⇧⌘ or ⌥⇧⌘ with Space), open at login, chimes, the version and updates |
| **Profiles** | The three characters and your own: use, edit, make, import and export. Whether more than one may answer |
| **Voice** | Waking by name, how long she stays awake, whether talking interrupts her, the microphone and speaker in use, and the speech models |
| **AI** | Claude, DeepSeek or OpenAI, the API key, tokens used today and a daily limit |
| **Control** | Ask before risky actions or every action, work in one app or any, normal or slow pace, where messages to an AI go, returning to your app, terminal commands, and the apps she never looks at |
| **Learned** | What she was taught and what she learned, what didn't work lately, and learning on or off |
| **Permissions** | Microphone, Accessibility and Screen Recording, with a button to fix each |
| **Privacy** | How long history is kept, her notes, exactly what is sent to your AI, and **Delete my data** |
| **Help** | The short guide from setup |

## Privacy

- Your voice is turned into text on your Mac and never leaves it.
- The AI you choose receives what you say, as text. During a task it also receives the name of the app and window in front, its buttons and text, and a picture of the screen at each step.
- Password fields, password managers and apps you exclude are never read.
- History and her notes are kept on your Mac only. Anything said about a password or code is left out of them, and card numbers are hidden. Her notes from past conversations go to your AI with each request, so she remembers. You can read and forget them, keep history for a week, a month or a year, or turn either off in Settings, **Privacy**.
- When you ask about something earlier, she looks it up in your history and sends your AI only the part she found.
- What she learned is kept on your Mac. Only what fits your request goes to your AI with it. Settings, **Learned** shows all of it, and you can turn learning off.
- API keys are kept in your Keychain.
- There is no telemetry. Once a day she asks GitHub whether there is a newer version.

## How it works

<p align="center">
  <img src="docs/images/how-it-works.png" width="100%" alt="On your Mac, the microphone, a voice detector and Parakeet turn your speech into text, and your voice never leaves it. A whole instant command goes straight to the safety gate and your apps. Anything else goes to your AI as text, with her notes, and during a task the screen goes too: its controls and a picture. Your AI sends back steps to take, which pass the safety gate before they reach your apps, and words to say, which Kokoro speaks.">
</p>

- **Hearing.** A voice detector (Silero) notices speech, and Parakeet turns it into text, both on your Mac. She reads the screen while you finish your sentence, so she is ready when you stop.
- **Seeing.** She reads the window in front through macOS Accessibility: every button, field, tab and link, numbered, with its place on the screen. A picture of the screen goes with it at each step, 1,600 pixels on its long side, or 1,920 for Claude, so she can find what has no name.
- **Thinking.** Your AI gets the request, the screen and the conversation, and answers with tool calls: press, type, select, scroll, drag, open, write to another app, point, look back in history, learn. Instructions and tools are cached, so each step costs little.
- **Acting.** Every action, including instant commands, passes one safety gate before it happens. Clicks and keys go to the app through macOS, as if you made them.
- **Speaking.** Kokoro speaks each sentence as soon as it is written, in a separate helper process, so a problem with the voice can't take the app down.

The speech models are kept in `~/Library/Application Support/Samantha/Models`. Settings, **Privacy**, **Delete my data** removes them with everything else.

## Troubleshooting

| Problem | What to do |
|---|---|
| macOS says it can't check the app | See [Install](#install): **Open Anyway** in Privacy & Security, once |
| macOS asks for your password after an update | It's the Keychain, letting the new version use your AI key. Choose **Always Allow** |
| She doesn't hear you | Check the microphone in Settings, **Permissions**, and that Settings, **Voice** shows the microphone you use. Say the wake phrase as one phrase |
| She says she needs a permission | Press **Allow**, or turn it on in Settings, **Permissions**. She works only with all three. macOS asks again about Screen Recording every month or so |
| The shortcut does nothing | Another app may use it. She says so, and Settings, **General** offers other combinations |
| The download stopped | Click **Try again**. It goes on from where it stopped |
| She stops in the middle of a sentence | Her own voice is reaching the microphone. Lower the volume, use headphones, or turn off **Interrupt by talking** in Settings, **Voice** |
| She mishears another language | She understands and speaks English only. Other languages aren't supported |
| The AI doesn't answer | The menu bar shows why: no internet, a wrong key, no credit or a limit, with a button to fix it |

## Build from source

You need Xcode 26.

```sh
make cert       # a signing certificate for this Mac, so permissions carry over between builds
make app        # builds dist/Samantha.app
make dmg        # builds dist/Samantha.dmg
make test       # logic tests, with no network, models or permissions
```

[CONTRIBUTING.md](CONTRIBUTING.md) explains how to work on Samantha, [BENCHMARKS.md](BENCHMARKS.md) how she is measured, and [SECURITY.md](SECURITY.md) how to report a security problem.

## Where she started

Samantha began as a [voice add-on for AI coding tools](https://github.com/gamaro7/samantha), which let you talk to Claude Code and similar tools inside an editor. This app is a fresh start in native Swift: she works on her own, in any app, and needs nothing else installed.

## Licence

[MIT](LICENSE). Samantha is built on the work of others, listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
