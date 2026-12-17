# Samantha

[![CI](../../actions/workflows/ci.yml/badge.svg)](../../actions/workflows/ci.yml)

A voice agent for the Mac, in native Swift. She hears you, speaks back and operates any app. Speech runs on your Mac, with Parakeet for listening and Kokoro for the voice.

**Status: early build.** There is nothing to use yet. Progress is in [docs/PROGRESS.md](docs/PROGRESS.md).

## What version 1 will do

- Talk or type a request, and interrupt or redirect it at any time.
- Run common commands such as "scroll down" or "open Safari" instantly, with no AI.
- Work in any app, including writing into Cursor, Claude and terminal programs.
- Ask before anything risky, such as sending, deleting or paying.
- Switch between profiles: Samantha, Jarvis, Alfred or your own.
- Connect to Claude, ChatGPT, DeepSeek or a local model.

The full design is in [docs/PLAN.md](docs/PLAN.md).

## Build it

You need an Apple Silicon Mac with macOS 15 or later, and Xcode 26.

```sh
make app        # builds dist/Samantha.app
make test       # logic tests: no network, models or permissions
```

## Privacy

- Audio is turned into text on your Mac and is never uploaded.
- API keys are kept in your Keychain.
- There is no telemetry. Once a day she asks GitHub whether there is a newer version.

## Licence

[MIT](LICENSE). Samantha started as a Python project, and [docs/BASELINE.md](docs/BASELINE.md) records what came from it. Other people's work is listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
