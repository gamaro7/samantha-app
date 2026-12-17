import Foundation

let usage = """
samantha-bench <test> [options]

Without permissions:
  parakeet  [--units ane|gpu] [--runs 200]                     final-pass time on 2 to 5 s of speech
  kokoro    [--version v3|legacy] [--count 500] [--split off]   first audio, stability and voices
  talk      [--connection fake|claude|chatgpt] [--runs 3]       30 spoken questions, last sound to first answer
            [--delay 600] [--model …] [--thinking off|lowEffort]

From the signed test app, `make bench-app`, where the user has saved a key or given a permission:
  setup                                                         enter a key, sign in, allow permissions
  claude    [--model haiku|sonnet|opus] [--thinking both]       20 turns with the command language
  chatgpt   [--turns all]                                       sign-in and one screenshot request
  echo      [--device NAME] [--cues 20] [--minutes 10]          interrupting her over music
  probe     [--app NAME] [--dump]                               find, fill and check the input of other apps

  --log FILE                                                    write the results to a file
"""

let options = Options(Array(CommandLine.arguments.dropFirst()))
let log = options.string("log", "")
if !log.isEmpty { freopen(log, "w", stdout); dup2(fileno(stdout), fileno(stderr)) }
setvbuf(stdout, nil, _IOLBF, 0)

/// Opened from Finder there is no command, so show the setup window.
let command = options.command ?? (Bundle.main.bundleIdentifier == nil ? nil : "setup")
do {
    switch command {
    case "parakeet": try await ParakeetBench.run(options)
    case "kokoro": try await KokoroBench.run(options)
    case "talk": try await TalkBench.run(options)
    case "claude": try await CommandBench.run(options)
    case "chatgpt": try await ChatGPTBench.run(options)
    case "probe": try await AppProbe.run(options)
    case "setup": BenchWindow.open()
    case "echo":
        BenchWindow.open { state in
            do {
                try await EchoBench.run(options) { state.title = $0; state.detail = $1 }
            } catch {
                print("FAILED: \(error)")
                (state.title, state.detail) = ("Something went wrong", "\(error)")
            }
        }
    default:
        print(usage)
        exit(command == nil ? 0 : 2)
    }
} catch {
    print("FAILED: \(error)")
    exit(1)
}
