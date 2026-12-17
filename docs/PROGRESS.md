# Progress

**Current phase:** 0, Measure and design

**Next step:** the user's part of Phase 0, listed under "Waiting on the user". Then run `claude`, `talk --connection claude`, `chatgpt`, `echo` and `probe` from the signed test app and record the results.

| Phase | Status | Check result |
|---|---|---|
| Setup: the new repo | Passed, 2026-12-17 | Scan clean, CI passed, clean clone builds, old repo unchanged |
| 0. Measure and design | In progress | 2 of 7 questions passed, 5 need the user |
| 1. Hear and speak | Not started | |
| 2. Act safely | Not started | |
| 3. Think | Not started | |
| 4. Finish | Not started | |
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
| Conversation speed per connection | Not run with a real AI. Samantha's own share, measured with a stand-in AI, is 614 ms typical and 638 ms in the slow case, targets 700 and 800 ms |
| ChatGPT sign-in | Not run. Sign-in written from OpenAI's guide and covered by logic tests only. Needs a ChatGPT plan |
| Writing into seven apps | Not run. Test written. Needs the Accessibility permission |
| Mockups | Made: [mockups.html](mockups.html). Not approved yet |

## Decisions made during the build

None of these changes a decision in the plan.

- **Kokoro v3** is the version to use. The plan left this to Phase 0.
- **Long sentences are spoken in pieces** (`SpokenPieces`). Kokoro v3 is fast up to about 6 s of audio per pass and slow past that. The first piece is at most 60 characters where the sentence has a pause to cut at.
- **Voice detection runs its 32 ms model directly** (`VoiceDetector`). FluidAudio only offers it in steps of 256 ms, too coarse for the 200 ms pause in section 6.
- **FluidAudio is pinned by commit,** with its speaker-separation part left out.
- **`make test` builds without the speech library,** so it stays quick and needs no downloads.
- **Measurements run from `SamanthaBench.app`,** a separate signed app. Samantha itself has no test controls in it.
- **The signing certificate moved from Phase 1 to Phase 0,** so macOS keeps the test app's permissions between builds.

## To watch

- On this Mac, macOS reports that some of Kokoro's parts can't be compiled for the Neural Engine. They run elsewhere, and the target is still met.
- FluidAudio warns of an intermittent Kokoro crash on macOS 26.4 to 26.5. It didn't happen in 2,000 sentences here.
- A sentence over 60 characters with no pause and no joining word can't be split, and starts late: 15 of 500 test sentences took over 250 ms.
- The accent colours need a darker shade on light backgrounds to be readable. The mockups show both shades.

## Waiting on the user

1. Approve the mockups, or say what to change.
2. Run `make cert` and approve it.
3. In the test app: enter the Claude API key, allow the microphone and Accessibility, and sign in to ChatGPT if there is a plan.
4. Be there for about two minutes of echo testing on each audio device.
