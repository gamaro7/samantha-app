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
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/licence-MIT-555" alt="MIT licence">
</p>

<br>

<p align="center">
  <img src="docs/images/showcase.png" width="640" alt="Samantha hears “Tell Priya I’m running ten minutes late”, asks before sending the message, then confirms it was sent">
</p>

Say **“Hey Samantha”** and ask for what you need. She answers out loud, opens apps, fills in forms and writes your messages, and she asks before anything that can't be undone. Listening and speaking happen on your Mac. For thinking, she uses the AI you choose, with your own key.

## What she does

|   |   |
|---|---|
| 🎙️ **Talk, or type** | Say “Hey Samantha” or press ⌃⌥ Space. Interrupt her whenever you like, or change what you asked halfway. |
| ⚡ **Instant commands** | “Scroll down”, “open Safari”, “new tab” and other everyday commands happen at once, with no AI and no internet. |
| 🖱️ **Any app** | She reads what is on screen, clicks, types and moves between apps, including writing into Cursor, Claude and terminal programs. |
| 🛡️ **She asks first** | Sending, deleting, paying and anything else that can't be undone waits for your yes. The riskiest need a click, not just your voice. |
| 🧠 **She remembers** | When a conversation ends she keeps a short note, so she can pick up where you left off. Ask “what did I tell Ana yesterday?” and she looks it up in your history. |
| 💡 **She learns your ways** | Say “remember that my list is the Shopping note in Notes”, and from then on that is what she does. When a task works she keeps the steps, so “text Ana” goes to the app you use with Ana. Settings shows what she has learned and what didn't work, and you can change any of it. |
| 🎭 **Three characters** | Samantha, Jarvis and Alfred, each with a voice and manner of their own, or one you make yourself. |
| 🔑 **Your choice of AI** | Claude, DeepSeek or OpenAI, with your own API key. |
| 🔒 **Speech stays on your Mac** | Listening runs on Parakeet and her voice on Kokoro, both on your Mac. |

## Things to try

> “Hey Samantha, open Safari and search for trains to Florence.”
>
> “Tell Ana I'm running ten minutes late.”
>
> “Switch to dark mode.”
>
> “Where do I click to share this note? Don't click it.”
>
> “Remember that when I say my list, I mean the Shopping note in Notes.”
>
> “Switch to Jarvis.”
>
> “Thanks, bye Samantha.”

## Install

You need a Mac with Apple silicon and macOS 15 or later.

1. Download **Samantha.dmg** from the [latest release](../../releases/latest).
2. Open it and drag Samantha to Applications.
3. Open Samantha from Applications. macOS says it can't check the app. Click **Done**.
4. Open **System Settings**, then **Privacy & Security**. Scroll down to the message about Samantha and click **Open Anyway**. Confirm with your password, then click **Open Anyway** once more.

macOS asks this once because Samantha isn't distributed through Apple. Each release is built and signed on GitHub with the project's own certificate, so the permissions you give carry over to updates. To check that your copy came from this project:

```sh
codesign -dvv /Applications/Samantha.app 2>&1 | grep Authority
```

It should say `Authority=Samantha Release Signing`. The public half of that certificate is [Support/release-certificate.pem](Support/release-certificate.pem).

## Getting started

Setup takes a few minutes and walks you through five steps:

1. **Her character.** Pick Samantha, Jarvis or Alfred, and tell her your name. You can switch any time by saying “Switch to Jarvis”.
2. **Permissions.** The microphone, to hear you. Accessibility, to click and type. Screen Recording, to look at the screen when a task needs it.
3. **Speech.** Her ears and voice download once, then work offline.
4. **Your AI.** Choose Claude, DeepSeek or OpenAI and paste its API key. You can skip this: instant commands work without one.
5. **How to talk to her.** A short guide, which is also under Help in the menu bar.

She lives in the menu bar. From there you can mute her, type a request, see your history and open Settings.

| To | Do this |
|---|---|
| Ask her something | Say “Hey Samantha …”, or press ⌃⌥ Space and speak |
| Talk while holding the key | Hold ⌃⌥ Space while you speak, and let go when you're done |
| Type instead | Press ⌃⌥ Space twice |
| Stop her | Say “Stop”, click **Stop**, or press Esc twice while she thinks, acts or speaks. She keeps those Esc presses from the app in front |
| Take over | Use the mouse or keyboard. She pauses until you click **Continue** |
| End the conversation | Say “Goodbye Samantha”, or “Thanks, bye Samantha”. She also goes back to sleep after a minute of quiet |
| See what she did | Choose **History** in the menu bar |
| Teach her | Say “Remember that …”, or add it in **Settings**, **Learned** |

The shortcut, her character, the apps she may not read, what she has learned, permissions, history and memory are all in Settings.

## Choosing an AI

| AI | Fast | Smart | Get a key |
|---|---|---|---|
| Claude | Claude Haiku 5.5 | Claude Sonnet 5.5 | [platform.claude.com](https://platform.claude.com/settings/keys) |
| DeepSeek | DeepSeek Flash | DeepSeek Flash, thinking | [platform.deepseek.com](https://platform.deepseek.com/api_keys) |
| OpenAI | GPT-6 Luna | GPT-6.1 Terra | [platform.openai.com](https://platform.openai.com/api-keys) |

Fast suits most requests. If a task fails twice, she moves to Smart on her own. You pay your AI provider directly for what you use. Settings shows the tokens used today and can stop at a daily limit. Instant commands never use the AI.

## Privacy

- Your voice is turned into text on your Mac and never leaves it.
- The AI you choose receives what you say, as text. During a task it also receives the name of the app and window in front, its buttons and text, and a picture of the screen when she needs to look.
- Password fields, password managers and apps you exclude are never read.
- History and her notes are kept on your Mac only. Her notes from past conversations go to your AI with each request, so she remembers. You can read and forget them, keep history for a week, a month or a year, or turn either off in Settings, Privacy.
- When you ask about something earlier, she looks it up in your history and sends your AI only the part she found.
- What she learned is kept on your Mac. Only what fits your request goes to your AI with it. Settings, Learned shows all of it, and you can turn learning off.
- API keys are kept in your Keychain.
- There is no telemetry. Once a day she asks GitHub whether there is a newer version.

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

Samantha began as a [voice add-on for AI coding tools](https://github.com/goncaloneves/samantha), which let you talk to Claude Code and similar tools inside an editor. This app is a fresh start in native Swift: she works on her own, in any app, and needs nothing else installed.

## Licence

[MIT](LICENSE). Samantha is built on the work of others, listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
