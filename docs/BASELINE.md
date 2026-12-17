# What came from the old project

Samantha began as a Python MCP server that worked inside an AI coding tool. This app is written fresh in Swift. The old code, at commit `96f39e7`, is a reference only.

## Reused

| From the old project | Here | What changed |
|---|---|---|
| `config/profiles.py`: voices, names, personalities, rules | `Profiles/*.json` | See below |
| `audio/playback.py:205`: which system sound marks each event | Chimes | Same sounds: Funk (awake), Bottle (asleep), Blow (skip), Pop (stopped), Submarine (timed out) |
| `audio/processing.py`: `is_echo` | Second check behind echo cancellation | Rewritten |
| `injection/inject.py`: shortcuts that focus the AI input | `AppWriter` | Cmd+Esc for Cursor and VS Code, Shift+Cmd+/ for Zed. Focus is checked first, because Cmd+Esc is a toggle |
| `config/constants.py:79`: which programs count as a coding AI | `TerminalTarget` | `grok` is added |
| `~/.samantha/config.json` | Imported once, never modified | Section 15 of the plan lists each setting |

## Changes to the profiles

- The ban on saying "stop" or "quiet" is gone. Echo cancellation makes it unnecessary.
- "Never mention being an AI" is gone from the profiles. The app's own instructions keep the character but don't deny being an AI to someone who sincerely asks, and no profile can change that.
- Replies are one or two sentences by default. They were two or three.
- The wake phrase is "Hey" plus the name. Short forms such as "hey Sam" and "hey Al" are dropped.
- Misspellings of the wake words were written for Whisper. They start empty and are added from Parakeet's measured mistakes in Phase 1.
- "Samantha pause" no longer puts her to sleep, because paused is now a separate state.

## Behaviour that must not come back

| Old behaviour | New behaviour |
|---|---|
| "Hey Samantha, scroll down" loses the sentence that woke her, or keeps the name in the command | `scroll down` |
| Text after "send it" is cut | "Tell Grok to send it to staging and then run the tests" is kept whole |
| Any mention of "Sam" wakes her | "I spoke to Sam yesterday" is ignored |
| 1.0 s of silence before a request ends, then 0.9 s of fixed sleeps while pasting | Section 14 of the plan sets the targets |
| Interruptions ignored for the first 2 s of a reply | She can be interrupted at any moment |
