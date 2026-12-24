# Samantha

A standalone, open-source voice agent for the Mac, in native Swift. It listens with Parakeet, speaks with Kokoro, and can operate any app. It is a fresh rewrite of an older Python project.

## Rules

- **No comments in code.** Names and structure must explain the code. `make test` fails when a comment is found in Swift, the Makefile, scripts, workflows or property lists. The first line of `Package.swift` is the one exception, because Swift reads it.
- **No duplicated, dead or leftover code.** Share one piece instead of copying it. When a change makes code, a file, a test, a setting or a doc line unused or outdated, delete it in the same change.
- **Stress-test before building.** Every new system or feature gets benchmarks first, under load, failures and long runs, comparing the ways it could be built. Build the best measured way, and only after its benchmarks have run.
- **Report real results.** Never record a check as passed unless it was run. Never change a target quietly: show the user the numbers first.
- **Three runs before a decision.** A decision that rests on a benchmark needs each task run at least 3 times, because one run of a task can flip either way.
- **An experiment gets a set number of rounds.** Before trying a new way, say how many measured rounds it gets. When they're used and it still trails the current way, stop and show the user the numbers.
- **This repo is public.** Nothing personal or secret goes in a file tracked by git: no names, email addresses, home-folder paths, account names, keys or personal settings. `LICENSE` names the GitHub account. The README's link to the original Samantha repo is the only other exception.
- **Public docs state the current design only.** Not what a security rule used to be, why it changed, or what is still weak.
- **Scan before every push** for secrets and personal details. Keep personal search terms in the ignored `scan-terms.local.txt`, never in the scan script itself.
- **The old repo is read only.** Use it as a reference and change nothing in it.
- **Every action goes through `SafetyGate`,** including instant commands. Don't add a way around it.
- **The safety gate tests come first.** A new kind of action, or a change to what the AI may do, gets its gate tests before the code, and is tried in `FixtureApp` before any real app.
- **Never test writing into the window that is building this app.** Open a separate one.
- **Run tests that need Accessibility or Screen Recording from the signed app,** so those permissions aren't given to the terminal.
- **The icon comes first.** People see her menu bar icon from the start, and the pill only when they turn it on. Design a new state or message for the icon, decide whether it drops out of it, then draw it for the pill, and show both in `docs/mockups.html`.
- **Characters change style only.** They can't affect safety, permissions, the AI connection or shortcuts.
- **A new version only when the app's code changes.** Tests, benchmarks, docs and the website never bump the version or make a release.
- **One change per commit.** Each commit holds one feature or one fix, with its tests and docs, so it can be reviewed and undone alone.
- **Commits and pull requests** have no AI attribution lines.

## Stop and ask the user for

- Approval of the mockups in `docs/mockups.html`, before building any new interface
- The DeepSeek API key, or any other AI key. The user pastes it into Samantha's AI settings themselves. Never ask for it in chat.
- The Keychain approval for the signing certificate, and macOS permissions
- Any target that is missed or needs to change
- Any change to the built-in characters or the design
- Publishing a release
- Removing leftovers of the old version
- Any change to the old repo

## Commands

| Command | Purpose |
|---|---|
| `make app` | Build the app into `dist/` |
| `make test` | Logic tests, with no network, models or permissions |
| `make test-models` | Speech, voice and conversation tests on a real Mac, with recorded audio and a stand-in AI |
| `make cert` | Create a local signing certificate, so macOS keeps permissions between builds |
| `make e2e` | Scripted tasks in `FixtureApp`, with real clicks and keys. Needs the Accessibility permission for the test app |
| `make bench-app` | Build the signed test app. [BENCHMARKS.md](BENCHMARKS.md) shows how to run each test |
| `make scan` | Look for secrets and personal details. Run it before every push |
| `make dmg` | Build the disk image into `dist/` |
| `make release V=1.2.3` | Tag a release. Refuses unless the app's code changed, `main` is pushed, and `make e2e` passed on this commit with nothing uncommitted. Runs the tests and the scan first |
| `make art` | Draw the icon, the disk image background and the pictures of the README and the website |
| `make clean` | Remove the build output |
