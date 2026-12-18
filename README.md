<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="">
</p>

<h1 align="center">Samantha</h1>

<p align="center">A voice assistant for your Mac. She hears you, talks back and uses your apps for you.</p>

<p align="center">
  <a href="../../releases/latest"><strong>Download for Mac</strong></a>
</p>

<p align="center">
  <img src="docs/images/showcase.png" width="640" alt="Samantha hears “Tell Priya I’m running ten minutes late”, asks before sending the message, then confirms it was sent">
</p>

## What she does

- **Talk, or type.** Say “Hey Samantha” or press ⌃⌥ Space, and ask. Interrupt her whenever you like, or change what you asked.
- **Instant commands.** “Scroll down”, “open Safari” and other everyday commands happen at once, with no AI and no internet.
- **Any app.** She reads what is on screen, clicks, types and moves between apps, including writing into Cursor, Claude and terminal programs.
- **She asks first.** Sending, deleting, paying and anything else that can't be undone waits for your yes. The riskiest need a click, not just your voice.
- **She remembers.** When a conversation ends she keeps a short note of it, so she can pick up where you left off. History shows each day's conversations and everything she did.
- **Three characters.** Samantha, Jarvis and Alfred, each with a voice and manner of their own, or one you make yourself.
- **Your choice of AI.** Claude, DeepSeek or OpenAI, with your own API key.
- **Speech stays on your Mac.** Listening runs on Parakeet and her voice on Kokoro, both on your Mac.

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

Setup walks you through five steps:

1. **Her character.** Pick Samantha, Jarvis or Alfred. You can switch at any time by saying “Switch to Jarvis”.
2. **Permissions.** The microphone, to hear you. Accessibility, to click and type. Screen Recording, to look at the screen when a task needs it.
3. **Speech.** Her ears and voice download once, then work offline.
4. **Your AI.** Choose Claude, DeepSeek or OpenAI and paste its API key. You can skip this: instant commands work without one.
5. **How to talk to her.** A short guide, also in Help in the menu bar.

You can check the permissions again at any time in Settings, Permissions.

Then:

| To | Do this |
|---|---|
| Ask her something | Say “Hey Samantha …”, or press ⌃⌥ Space and speak |
| Talk while holding the key | Hold ⌃⌥ Space while you speak, and let go when you're done |
| Type instead | Press ⌃⌥ Space twice |
| Stop her | Say “Stop”, press Esc twice, or click **Stop** |
| Take over | Use the mouse or keyboard. She pauses until you click **Continue** |
| End the conversation | Say “Goodbye Samantha”, or “Thanks, bye Samantha”. She also goes back to sleep after a minute of quiet |
| See what she did | Choose **History** in the menu bar |

The shortcut, her character, the apps she may not read, history and memory are in Settings. She lives in the menu bar, where you can also mute her or type a request.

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

[CONTRIBUTING.md](CONTRIBUTING.md) explains how to work on Samantha, and [SECURITY.md](SECURITY.md) how to report a security problem.

## Licence

[MIT](LICENSE). Other people's work is listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
