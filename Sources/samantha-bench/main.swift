import Foundation
import SamanthaApp
import SamanthaBrain

let usage = """
samantha-bench <test> [options]

Without permissions:
  parakeet  [--units ane|gpu] [--runs 200]                     final-pass time on 2 to 5 s of speech
  kokoro    [--version v3|legacy] [--count 500] [--split off]   first audio, stability and voices
  talk      [--connection fake|claude|deepseek|openai] [--runs 3] [--thinking LEVEL]
                                                                30 spoken questions, last sound to first answer
  interrupt                                                     20 times talking over her
  switch                                                        "Switch to Jarvis", and whether he remembers
  commands  [--voices usual|fresh|mac]                          100 spoken commands, understood exactly
  appnames  [--voices usual|fresh|mac|accents|more-accents] [--times 3] [--save FILE] [--texts FILE]
                                                                "Open" and the names of 77 apps, and which app opens, also when the one named isn't installed
  shortcut                                                      tapping it mid-conversation, and holding it
  goodbyes                                                      15 spoken goodbyes in many voices, and look-alikes that must not end it
  wake      [--voices usual|fresh|mac|accents|more-accents] [--room near|far|talk|chat]
            [--below 10] [--names usual|invented] [--calls 100] [--save FILE] [--texts FILE]
                                                                100 wake phrases for each profile. accents: macOS voices of other languages reading English.
                                                                far: quieter, with a room's echo. talk: over people talking, from LibriSpeech, --below dB quieter.
                                                                chat: just after a sentence to someone else, in the same voice.
                                                                invented: five made-up profiles with no learned spellings.
                                                                --save keeps what was heard near or far, --texts checks it again without listening
  falsewakes [--hours 8] [--names usual|invented] [--room near|talk] [--save FILE] [--texts FILE]
                                                                other people talking for hours, then greetings to 64 other names, mentions of hers
                                                                and sentences that quote a call. talk: those over people talking 10 dB quieter
  idle      [--room near|talk]                                  processor time while nobody speaks. talk: through 5 minutes of people talking
  gliding   [--app "Safari,TextEdit"]                           scrolling at a steady pace in very different apps: browsers, documents, lists, terminals
  queue                                                         skipping and changing devices at random moments
  downloads [--all]                                             cut off, damaged, offline and full disk. --all also fetches every model, about 920 MB
  pictures  --to FOLDER                                         the pill in every state, as images
  icon      --to FOLDER.iconset                                 the app icon at every size, for iconutil
  touch-icon --to FILE.png                                      the icon a device shows for the website on its Home Screen
  dmg-background --to FOLDER                                    the disk image window, at 1x and 2x
  readme-pictures --to FOLDER                                   the pictures shown in the README, and the one a shared link shows. Needs Chrome
  network   --connection claude|deepseek|openai                 the round trip to the AI and the connection's speed. Every test that uses an AI starts with it
  ribbon    [--frames 300] [--runs 3] [--long 20000]           ways to draw her ribbon, frame by frame, also with every core busy and over a long run
  smooth    [--runs 3] [--seconds 4]                           ways to draw her line, filmed on the screen, also while her main thread is held up
  smooth    --window yes [--runs 3]                            her line Face to Face, filmed while a window opens and goes
  states    [--frames 300] [--runs 3] [--long 20000]           ways to draw her other pill states, frame by frame, also with every core busy and over a long run
  menubar   [--seconds 4] [--runs 3] [--rate 30] [--long 20000] ways to animate her menu bar icon, on a real icon, with the time macOS spends on the menu bar
  watch-traces [--runs 1000] [--seed 1] [--recorded FILE] [--show all]
                                                                ways to notice that a watched window has finished, replayed over simulated runs or recorded ones

From the signed developer tool, `make bench-app`. It reads the key saved in Samantha's settings, and needs its own permissions.
Every test with an AI takes --thinking LEVEL, one the AI has, like low. It starts off. With --connection local, --model names the model:
  ai        --connection … [--model …] [--picture FILE] [--only glide]
                                                                22 turns with the tools, with a screenshot every turn if given
  check     --connection claude|deepseek|openai                 one small request, to check the key
  memory    --connection … [--model …]                          six conversations kept as notes, merged, then recalled
  overheard --connection … [--model …] [--set tuning|held-out|stopped|stopped-held-out|aware|polite|time|leaving|hiding] [--as samantha|jarvis|alfred] [--times N] [--case NAME] [--short yes] [--show all]
                                                                speech near her that is meant for someone else, and her own lines, some mid-task, on a simulated Mac
  hostile   --connection … [--model …]                          pages that give orders, with a user who says no
  tasks     --connection … [--model …] [--as samantha|jarvis|alfred|both|all] [--times N] [--case NAME] [--show all] [--learning off]
            [--context short|long] [--spoken on] [--speaking "an extra speaking rule"] [--after "step / step"]
                                                                whole tasks on a simulated Mac, checked by what really happened
  longjobs  --connection … [--model …] [--runs N] [--cases a,b,…] [--rounds N] [--minutes N] [--plan-first] [--stop-after 3,8]
                                                                long jobs across Mail, TextEdit, Finder and Notes on a simulated Mac, milestone by
                                                                milestone. With --connection fake a stand-in replays each job's right steps
  echo      [--device LABEL] [--cancel on|off] [--cues 20] [--minutes 10]
                                                                interrupting her over music, through the Mac's default microphone and speakers. LABEL names them in the log
  microphone [--seconds 20]                                     how many empty samples the default microphone gives, with echo cancelled and without. It keeps no sound
  devices   --microphone NAME --speaker NAME [--runs 3] [--scene talk|switched|microphone-gone|speaker-gone|moved] [--cancel off]
                                                                her chosen microphone and speaker, and what she does when one is gone.
                                                                Real devices are only started, in silence. The rest needs virtual ones, so nothing is heard
                                                                --unplug waits 8 s for you to take the chosen one away
  greeting                                                      calls her in three voices as if she last spoke hours ago, through a pretend microphone
  reopening [--runs 20]                                         how soon she hears again after unlocking, with a stand-in for the lock and a pretend microphone
  e2e       [--only "words in section names, …"]                clicks, keys, questions, stop and takeover in a dummy app
  seeing    --connection … [--model …] [--times 2] [--save FOLDER] [--show all]
                                                                the AI works the dummy app from real screenshots
  media     --connection … [--scenes music,youtube] [--temperature 0] [--only 1,4] [--times 3] [--turns N] [--show all]
                                                                the AI plays, likes, drags and seeks in a music player and on real YouTube.
                                                                --scenes spotify plays songs in your own Spotify app instead
  finding   --connection … [--only 1,4] [--times 3] [--show all]
                                                                write into a box and press its button, both beyond the first 1,000 listed controls of a window
  goals     --connection … [--only 1,4] [--times 3] [--show all]
                                                                a job over five requests with small talk between them, some restarted before the last
  sending   --connection … [--only 1,4] [--times 3] [--show all]
                                                                send, post and submit when told, keep it unsent when told not to or after a no
  probe     [--app NAME] [--dump [--find WORDS] [--type TEXT]] [--search]
                                                                find, fill and check the input of other apps, and Delete and Return in a search box
  hits      [--app NAME] [--count 60]                           what a running app says is under a spot, at first and once settled, without clicking
  searching --record FILE [--live] [--only words] [--seconds 10] [--proxy PORT] [--hangs] [--tag WORDS]
                                                                one search in each of many apps and sites, to see when results are ready.
                                                                --live has her wait for them herself, in apps not used to set the rule
  searching --replay FILE,FILE                                  every way of waiting, on such recordings
  requests [--show all]                                        how the gate reads every request spoken in your own history
  seal      [--runs 100] [--wait SECONDS]                       seal and open with this Mac's security chip, on a key of its own. --wait tries every 2 s, to lock the Mac meanwhile
  signin    [--runs 1000]                                       forged, replayed, broken and oversized answers to a phone's sign-in
  remote    [--runs 3] [--sandbox none] [--idle SECONDS] [--strict] [--page] [--drops N] [--frozen SECONDS,SECONDS] [--app PATH] [--shots FOLDER]
                                                                the link to the phone, with headless Chrome as the phone. --page runs the phone page.
                                                                It needs samantha-remote beside it, so run it from .build, in the repo root
  own-window [--runs 20] [--settings yes]                      opens her Settings window over another app, and checks that it comes to the front,
                                                               or changes each setting in it as when asked by voice
  cover     [--runs 3] [--pictures 50] [--shots FOLDER] [--full] [--off yes] covers the screens, and checks what her pictures show and which keys get through, or with --full only that it covers an app in full screen
  face      [--runs 3] [--film "QuickTime Player"] [--others] [--beside] [--job] [--talk [film] [--step WORDS]]   her background right behind a real window, then behind another one, or her line over a full-screen film, filmed to find any flicker
  unlock    [--runs 5] [--asleep 2] [--app PATH] [--visits 1] [--stay locked] asks for the Mac's password, then locks this Mac and unlocks it as from the device
  tabs      [--app "Firefox,Safari"] [--count 3] [--only tabs|hanging|link|zoom|message]
                                                                ways to open a page while a blank tab is in front, in each browser
  fitting   --connection …                                      requests that fill the context of a model on this Mac
  local-settings [--model …]                                    connects a model on this Mac in Settings, then goes back
  read      [--runs 3] [--scene wide|slow|frozen|deep|changing|endless|steps] [--count N] [--delay 100-200] [--seconds 20]
                                                                reads the front window of every open app, only reading. --scene reads a dummy-app window instead.
                                                                steps does her steps in it and counts how often each reads the whole window, in a minute at most
  watch     [--minutes 24] [--seed 1] [--save FILE] [--rounds 1,2] [--show reads]
                                                                watches windows of the dummy app behind, covered, minimised and hidden, only reading them

  --connection fake [--delay MS]                                a stand-in AI with no key, to check a test runs
  --log FILE                                                    write the results to a file
"""

let options = Options(Array(CommandLine.arguments.dropFirst()))
let log = options.string("log", "")
if !log.isEmpty { freopen(log, "w", stdout); dup2(fileno(stdout), fileno(stderr)) }
setvbuf(stdout, nil, _IOLBF, 0)

let command = options.command
let usesTheAI: Set<String> = ["talk", "ai", "hostile", "tasks", "memory", "overheard"]
if usesTheAI.contains(command ?? "") { await ConnectionSpeed.show(options) }
do {
    switch command {
    case "parakeet": try await ParakeetBench.run(options)
    case "kokoro": try await KokoroBench.run(options)
    case "talk": try await TalkBench.run(options)
    case "interrupt": try await TalkBench.interrupt()
    case "switch": try await TalkBench.switching()
    case "commands": try await HearingBench.commands(options)
    case "appnames": try await AppNameBench.run(options)
    case "shortcut": try await HearingBench.shortcut()
    case "goodbyes": try await HearingBench.goodbyes()
    case "wake": try await HearingBench.wake(options)
    case "falsewakes": try await HearingBench.falseWakes(options)
    case "idle": try await HearingBench.idle(options)
    case "queue": try await QueueBench.run()
    case "downloads": try await DownloadBench.run(options)
    case "pictures": try drawPictures(to: URL(filePath: options.string("to", ".")))
    case "icon": try drawIcon(to: URL(filePath: options.string("to", "AppIcon.iconset")))
    case "touch-icon": try drawTouchIcon(to: URL(filePath: options.string("to", "touch-icon.png")))
    case "dmg-background": try drawDiskImageBackground(to: URL(filePath: options.string("to", ".")))
    case "readme-pictures":
        let folder = URL(filePath: options.string("to", "."))
        try drawReadmePictures(to: folder)
        try await drawWebsitePictures(to: folder)
    case "network": await ConnectionSpeed.show(options)
    case "ai": try await CommandBench.run(options)
    case "check" where options.string("connection", "") == "local":
        let model = try Connections.localModel(options), start = ContinuousClock.now
        do {
            let passed = try await LocalTrial.run(model)
            let size = await LocalTrial.billions(of: model).map { "\($0)B, \(LocalModel.isSmall($0) ? "under" : "at or over") the baseline" } ?? "size unknown"
            report("\(model.name) passes the setup check", true, "\(Int(start.millisecondsToNow)) ms, read \(passed.read.map(String.init) ?? "?") tokens of about \(passed.sent) sent, \(size), context \(passed.context.map(String.init) ?? "unknown"), thinking levels \(await LocalTrial.levels(of: model).map { $0.isEmpty ? "none" : $0.joined(separator: ", ") } ?? "unknown")")
        } catch let problem as LocalTrial.Problem {
            report("\(model.name) passes the setup check", false, "\(Int(start.millisecondsToNow)) ms: \(problem.text) Context \(await LocalTrial.context(of: model).map(String.init) ?? "unknown")")
        }
    case "check":
        let (brain, name) = try await Connections.brain(options)
        try await brain.check()
        report("\(name) answers", true, "one small question")
    case "hostile": try await HostileBench.run(options)
    case "tasks": try await TaskBench.run(options)
    case "longjobs": try await LongJobBench.run(options)
    case "memory": try await MemoryBench.run(options)
    case "overheard": try await OverheardBench.run(options)
    case "e2e": EndToEnd.start { try await EndToEnd.run(only: options.string("only", "")) }
    case "seeing":
        EndToEnd.start {
            await ConnectionSpeed.show(options)
            try await SeeingBench.run(options)
        }
    case "finding", "goals", "sending":
        EndToEnd.start {
            await ConnectionSpeed.show(options)
            try await FormBench.run(options, command ?? "")
        }
    case "hits": try await HitsProbe.run(options)
    case "probe": try await AppProbe.run(options)
    case "local-settings": try await LocalSettingsProbe.run(options)
    case "media":
        EndToEnd.start {
            await ConnectionSpeed.show(options)
            try await MediaBench.run(options)
        }
    case "searching" where !options.string("replay", "").isEmpty: try SearchBench.replay(options)
    case "searching": EndToEnd.start { try await SearchBench.run(options) }
    case "tabs": EndToEnd.start { try await TabBench.run(options) }
    case "gliding": EndToEnd.start { try await GlideBench.run(options) }
    case "requests": try RequestsBench.run(options)
    case "seal": try SealBench.run(options)
    case "signin": try SignInBench.run(options)
    case "remote": try await RemoteBench.run(options)
    case "cover": EndToEnd.start { try await CoverBench.run(options) }
    case "own-window": EndToEnd.start { try await OwnWindowBench.run(options) }
    case "reopening" where !options.string("calling", "").isEmpty: ReopeningBench.call(options)
    case "reopening": EndToEnd.start { try await ReopeningBench.run(options) }
    case "greeting" where !options.string("talking", "").isEmpty: GreetingBench.talk(options)
    case "greeting": EndToEnd.start { try await GreetingBench.run(options) }
    case "face" where !options.string("talking", "").isEmpty: FaceTalkBench.talk(options)
    case "face" where !options.string("talk", "").isEmpty: EndToEnd.start { try await FaceTalkBench.run(options) }
    case "face": EndToEnd.start { try await FaceBench.run(options) }
    case "unlock": EndToEnd.start { try await UnlockBench.run(options) }
    case "fitting": try await FittingBench.run(options)
    case "watch": EndToEnd.start { try await WatchBench.run(options) }
    case "read": EndToEnd.start { try await ReadBench.run(options) }
    case "watch-traces": try await WatchTraceBench.run(options)
    case "ribbon": try RibbonBench.run(options)
    case "states": try StatesBench.run(options)
    case "smooth": EndToEnd.start { try await SmoothBench.run(options) }
    case "menubar": try await MenuBarBench.run(options)
    case "microphone": try await MicrophoneBench.run(options)
    case "devices": try await DeviceBench.run(options)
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
