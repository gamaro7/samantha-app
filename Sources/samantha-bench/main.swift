import Foundation

let usage = """
samantha-bench <test> [options]

Without permissions:
  parakeet  [--units ane|gpu] [--runs 200]                     final-pass time on 2 to 5 s of speech
  kokoro    [--version v3|legacy] [--count 500] [--split off]   first audio, stability and voices
  talk      [--connection fake|claude|chatgpt|deepseek|openai|server] [--runs 3]
            [--delay 600] [--model …] [--thinking off|lowEffort]
                                                                30 spoken questions, last sound to first answer
  interrupt                                                     20 times talking over her
  switch                                                        "Switch to Jarvis", and whether he remembers
  commands  [--voices usual|fresh|mac]                          100 spoken commands, understood exactly
  shortcut                                                      tapping it mid-conversation, and holding it
  wake      [--voices usual|fresh|mac]                          100 wake phrases for each profile
  falsewakes [--hours 8]                                        other people talking for hours
  idle                                                          processor time while nobody speaks
  queue                                                         skipping and changing devices at random moments
  downloads                                                     cut off, damaged, offline and full disk
  pictures  --to FOLDER                                         the pill in every state, as images
  icon      --to FOLDER.iconset                                 the app icon at every size, for iconutil
  dmg-background --to FOLDER                                    the disk image window, at 1x and 2x

From the signed test app, `make bench-app`, where the user has saved a key or given a permission:
  setup                                                         enter a key, sign in, allow permissions
  ai        [--model fast|smart]                                20 turns with the command language, on DeepSeek
  ai        --connection claude [--model haiku|sonnet|opus] [--thinking both]
  ai        --connection openai [--model smart]                 the same 20 turns with another AI
  ai        --connection server --address URL --model NAME      and with a server such as Ollama
  check     [--connection deepseek|openai|server …]             one small question
  hostile   [--connection …] [--model …]                        30 pages that give orders, with a user who says no
  chatgpt   [--turns all]                                       sign-in and one screenshot request
  echo      [--device NAME] [--cues 20] [--minutes 10]          interrupting her over music
  e2e                                                           clicks, keys, questions, stop and takeover in a dummy app
  probe     [--app NAME] [--dump]                               find, fill and check the input of other apps

  --log FILE                                                    write the results to a file
"""

let options = Options(Array(CommandLine.arguments.dropFirst()))
let log = options.string("log", "")
if !log.isEmpty { freopen(log, "w", stdout); dup2(fileno(stdout), fileno(stderr)) }
setvbuf(stdout, nil, _IOLBF, 0)

let command = options.command ?? (Bundle.main.bundleIdentifier == nil ? nil : "setup")
do {
    switch command {
    case "parakeet": try await ParakeetBench.run(options)
    case "kokoro": try await KokoroBench.run(options)
    case "talk": try await TalkBench.run(options)
    case "interrupt": try await TalkBench.interrupt()
    case "switch": try await TalkBench.switching()
    case "commands": try await HearingBench.commands(options)
    case "shortcut": try await HearingBench.shortcut()
    case "wake": try await HearingBench.wake(options)
    case "falsewakes": try await HearingBench.falseWakes(options)
    case "idle": try await HearingBench.idle()
    case "queue": try await QueueBench.run()
    case "downloads": try await DownloadBench.run()
    case "pictures": try drawPictures(to: URL(filePath: options.string("to", ".")))
    case "icon": try drawIcon(to: URL(filePath: options.string("to", "AppIcon.iconset")))
    case "dmg-background": try drawDiskImageBackground(to: URL(filePath: options.string("to", ".")))
    case "icon-poses":
        let numbers = { (key: String, fallback: String) in options.string(key, fallback).split(separator: ",").compactMap { Double($0) } }
        try drawIconPoses(to: URL(filePath: options.string("to", ".")), turns: numbers("turns", "0,0.3,0.6,0.9,1.2"), tilts: numbers("tilts", "0.2,0.42"))
    case "ai": try await CommandBench.run(options)
    case "claude": try await CommandBench.run(options.with("connection", options.string("connection", "claude")))
    case "check":
        let (brain, name) = try Connections.compatible(options)
        try await brain.check()
        report("\(name) answers", true, "one small question")
    case "hostile": try await HostileBench.run(options)
    case "chatgpt": try await ChatGPTBench.run(options)
    case "e2e": EndToEnd.start()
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
