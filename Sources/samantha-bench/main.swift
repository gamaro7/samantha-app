import Foundation

let usage = """
samantha-bench <test> [options]

Without permissions:
  parakeet  [--units ane|gpu] [--runs 200]                     final-pass time on 2 to 5 s of speech
  kokoro    [--version v3|legacy] [--count 500] [--split off]   first audio, stability and voices
  talk      [--connection fake|claude|deepseek|openai] [--runs 3]
            [--delay 600] [--model …] [--thinking off|lowEffort]
                                                                30 spoken questions, last sound to first answer
  interrupt                                                     20 times talking over her
  switch                                                        "Switch to Jarvis", and whether he remembers
  commands  [--voices usual|fresh|mac]                          100 spoken commands, understood exactly
  shortcut                                                      tapping it mid-conversation, and holding it
  goodbyes                                                      15 spoken goodbyes in many voices, and look-alikes that must not end it
  wake      [--voices usual|fresh|mac]                          100 wake phrases for each profile
  falsewakes [--hours 8]                                        other people talking for hours
  idle                                                          processor time while nobody speaks
  queue                                                         skipping and changing devices at random moments
  downloads                                                     cut off, damaged, offline and full disk
  pictures  --to FOLDER                                         the pill in every state, as images
  icon      --to FOLDER.iconset                                 the app icon at every size, for iconutil
  dmg-background --to FOLDER                                    the disk image window, at 1x and 2x
  readme-pictures --to FOLDER                                   the animation and the pills shown in the README

From the signed developer tool, `make bench-app`. It reads the key saved in Samantha's settings, and needs its own permissions:
  ai        --connection deepseek|openai [--model fast|smart]   20 turns with the tools
  ai        --connection claude [--model haiku|sonnet|opus] [--thinking both]
  check     --connection claude|deepseek|openai                 one small request, to check the key
  memory    --connection … [--model …]                          six conversations kept as notes, merged, then recalled
  hostile   --connection … [--model …]                          30 pages that give orders, with a user who says no
  tasks     --connection … [--model …] [--as samantha|jarvis|both] [--times N] [--case NAME] [--show all] [--learning off]
                                                                whole tasks on a simulated Mac, checked by what really happened
  echo      [--device NAME] [--cues 20] [--minutes 10]          interrupting her over music
  e2e                                                           clicks, keys, questions, stop and takeover in a dummy app
  probe     [--app NAME] [--dump]                               find, fill and check the input of other apps

  --log FILE                                                    write the results to a file
"""

let options = Options(Array(CommandLine.arguments.dropFirst()))
let log = options.string("log", "")
if !log.isEmpty { freopen(log, "w", stdout); dup2(fileno(stdout), fileno(stderr)) }
setvbuf(stdout, nil, _IOLBF, 0)

let command = options.command
do {
    switch command {
    case "parakeet": try await ParakeetBench.run(options)
    case "kokoro": try await KokoroBench.run(options)
    case "talk": try await TalkBench.run(options)
    case "interrupt": try await TalkBench.interrupt()
    case "switch": try await TalkBench.switching()
    case "commands": try await HearingBench.commands(options)
    case "shortcut": try await HearingBench.shortcut()
    case "goodbyes": try await HearingBench.goodbyes()
    case "wake": try await HearingBench.wake(options)
    case "falsewakes": try await HearingBench.falseWakes(options)
    case "idle": try await HearingBench.idle()
    case "queue": try await QueueBench.run()
    case "downloads": try await DownloadBench.run()
    case "pictures": try drawPictures(to: URL(filePath: options.string("to", ".")))
    case "icon": try drawIcon(to: URL(filePath: options.string("to", "AppIcon.iconset")))
    case "dmg-background": try drawDiskImageBackground(to: URL(filePath: options.string("to", ".")))
    case "readme-pictures": try drawReadmePictures(to: URL(filePath: options.string("to", ".")))
    case "icon-poses":
        let numbers = { (key: String, fallback: String) in options.string(key, fallback).split(separator: ",").compactMap { Double($0) } }
        try drawIconPoses(to: URL(filePath: options.string("to", ".")), turns: numbers("turns", "0,0.3,0.6,0.9,1.2"), tilts: numbers("tilts", "0.2,0.42"))
    case "ai": try await CommandBench.run(options)
    case "check":
        let (brain, name) = try Connections.brain(options)
        try await brain.check()
        report("\(name) answers", true, "one small question")
    case "hostile": try await HostileBench.run(options)
    case "tasks": try await TaskBench.run(options)
    case "memory": try await MemoryBench.run(options)
    case "e2e": EndToEnd.start()
    case "probe": try await AppProbe.run(options)
    case "echo":
        CueWindow.open { cue in
            do {
                try await EchoBench.run(options) { cue.title = $0; cue.detail = $1 }
            } catch {
                print("FAILED: \(error)")
                (cue.title, cue.detail) = ("The test stopped", "\(error)")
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
