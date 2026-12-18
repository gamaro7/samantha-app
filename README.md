# Samantha

[![CI](../../actions/workflows/ci.yml/badge.svg)](../../actions/workflows/ci.yml)

A voice agent for the Mac, in native Swift. She hears you, speaks back and operates any app. Speech runs on your Mac, with Parakeet for listening and Kokoro for the voice.

**Status: being tested before version 1.0.** Progress is in [docs/PROGRESS.md](docs/PROGRESS.md).

## What version 1 will do

- Talk or type a request, and interrupt or redirect it at any time.
- Run common commands such as "scroll down" or "open Safari" instantly, with no AI.
- Work in any app, including writing into Cursor, Claude and terminal programs.
- Ask before anything risky, such as sending, deleting or paying.
- Switch between profiles: Samantha, Jarvis, Alfred or your own.
- Connect to DeepSeek, Claude, ChatGPT or a local model.

The full design is in [docs/PLAN.md](docs/PLAN.md).

## Install

You need an Apple Silicon Mac with macOS 15 or later.

1. Download **Samantha.dmg** from the [latest release](../../releases/latest).
2. Open it and drag Samantha to Applications.
3. Open Samantha from Applications. macOS says it can't check the app. Click **Done**.
4. Open **System Settings**, then **Privacy & Security**. Scroll down to the message about Samantha and click **Open Anyway**. Confirm with your password, then click **Open Anyway** once more.
5. Setup starts. It asks for the microphone, Accessibility and Screen Recording, downloads the speech models once, and asks you to choose an AI and connect it.

macOS asks the first time because Samantha isn't signed by Apple. Each release is signed on GitHub with the project's own certificate, so permissions you give survive updates. To check that your copy came from this project:

```sh
codesign -dvv /Applications/Samantha.app 2>&1 | grep Authority
```

It should say `Authority=Samantha Release Signing`. The public half of that certificate is [Support/release-certificate.pem](Support/release-certificate.pem).

## Build it

You need Xcode 26 as well.

```sh
make cert       # a signing certificate for this Mac only, so permissions survive rebuilds
make app        # builds dist/Samantha.app
make dmg        # builds dist/Samantha.dmg
make test       # logic tests: no network, models or permissions
```

## Privacy

- Audio is turned into text on your Mac and is never uploaded.
- API keys are kept in your Keychain.
- There is no telemetry. Once a day she asks GitHub whether there is a newer version.

## Licence

[MIT](LICENSE). Samantha started as a Python project, and [docs/BASELINE.md](docs/BASELINE.md) records what came from it. Other people's work is listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
