# Benchmarks

The targets are in section 14 of [docs/PLAN.md](docs/PLAN.md). "Slow case" means 95% of runs are faster.

All results so far: MacBook Pro with M1 Pro and 32 GB, macOS 26.5.2, 2026-12-17, FluidAudio 0.18.7, release build.

## Phase 0

| Test | Target | Typical | Slow case | Worst | Result |
|---|---|---|---|---|---|
| Parakeet final pass, Neural Engine, 200 clips of 2–5 s | Slow case under 120 ms | 71.8 ms | 88.1 ms | 135.8 ms | Pass |
| Parakeet final pass, GPU, same clips | Slow case under 120 ms | 104.7 ms | 116.1 ms | 121.6 ms | Pass |
| Kokoro v3, first audio, 500 sentences, long ones split | Under 250 ms | 162.3 ms | 208.4 ms | 623.5 ms | Pass |
| Samantha's own share of the wait, stand-in AI, 30 questions, 3 runs | 700 ms typical, 800 ms slow | 613.9 ms | 637.9 ms | 809.6 ms | Pass |

Parakeet misheard 2.8% of 1,887 words of LibriSpeech dev-clean. Kokoro made all 500 sentences without a crash or silent audio, in the voices `af_aoede`, `bm_lewis` and `bm_george`.

### Earlier runs that missed

Kept because they show what the numbers depend on.

| Test | Typical | Slow case | Why |
|---|---|---|---|
| Parakeet, Neural Engine | 91.2 ms | 154.0 ms | Other programs were using the whole processor (load average 150) |
| Parakeet, Neural Engine | 86.9 ms | 134.5 ms | Same, load average 10–20 |
| Parakeet, GPU | 109.4 ms | 123.9 ms | Same, load average 9–19 |
| Kokoro v3, whole sentences | 238.5 ms | 544.8 ms | Sentences past about 6 s fall onto a slower path, and the Mac was busy |
| Kokoro v3, pieces of up to 80 characters | 169.7 ms | 267.6 ms | The first piece was still too long |
| Kokoro legacy, whole sentences | 958.9 ms | 2,084.2 ms | The Mac was busy, and this version is slower |

## Run them

```sh
make bench-app
B=dist/SamanthaBench.app/Contents/MacOS/samantha-bench
$B parakeet --units ane     # needs LibriSpeech dev-clean in models-local/librispeech
$B kokoro --version v3
$B talk --connection fake
```

The tests that need a key or a permission must be started with `open`, so macOS asks for the test app and not for the terminal: `open -n dist/SamanthaBench.app --args claude --log /tmp/claude.txt`.
