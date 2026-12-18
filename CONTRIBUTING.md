# Contributing

Read [AGENTS.md](AGENTS.md) and [docs/PLAN.md](docs/PLAN.md) first. They hold the rules and the design, for people and AI agents alike.

1. Create a branch and make your change.
2. Run `make test`.
3. List your own name, email and account names in `scan-terms.local.txt`, one per line. Git ignores the file.
4. Run `make scan`, then open a pull request.

Commit with your GitHub noreply address. The scan refuses any other.

Write no comments in code. Choose names and structure that explain it, and put the reasons in the pull request. `make test` fails on a comment.

Never commit recordings of a real person, API keys or signing files. Every action must pass through `SafetyGate`; changes that add a way around it won't be merged.
