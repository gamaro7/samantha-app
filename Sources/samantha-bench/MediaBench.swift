import AppKit
import SamanthaBrain
import SamanthaControl
import SamanthaCore

@MainActor
enum MediaBench {
    private struct Job {
        let scene: String, setup: String?, request: String, isDone: ([String]) -> Bool, best: Int
        init(_ scene: String, _ setup: String?, _ request: String, _ isDone: @escaping ([String]) -> Bool, best: Int) {
            (self.scene, self.setup, self.request, self.isDone, self.best) = (scene, setup, request, isDone, best)
        }
    }

    private static func has(_ line: String) -> ([String]) -> Bool { { $0.contains(line) } }

    private static func last(_ line: String, among kinds: [String]) -> ([String]) -> Bool {
        { news in news.last { said in kinds.contains { said == $0 || said.hasPrefix($0 + " ") } } == line }
    }

    private static func near(_ kind: String, _ target: Int, within slack: Int) -> ([String]) -> Bool {
        { news in news.last { $0.hasPrefix(kind + " ") }.flatMap { Int($0.dropFirst(kind.count + 1)) }.map { abs($0 - target) <= slack } ?? false }
    }

    private static func inOneTab(_ address: String) -> ([String]) -> Bool { { $0.first == "new tabs 0" && $0.last?.contains(address) == true } }

    private static let jobs = [
        Job("music", nil, "In Tunes, play Blue Coast from my Road Trip playlist", last("music play Blue Coast", among: ["music play"]), best: 2),
        Job("music", nil, "In Tunes, search for Deep Work and play it", last("music play Deep Work", among: ["music play"]), best: 2),
        Job("music", nil, "In Tunes, play the third song in my Focus playlist", last("music play Deep Work", among: ["music play"]), best: 2),
        Job("music", "playing Night Drive", "In Tunes, play the next song", last("music play Desert Wind", among: ["music play"]), best: 1),
        Job("music", "playing Night Drive", "In Tunes, like the song that's playing", has("music like Night Drive"), best: 1),
        Job("music", "playing Night Drive", "In Tunes, pause the music", last("music pause", among: ["music pause", "music resume", "music play"]), best: 1),
        Job("music", nil, "In Tunes, turn the volume up to 80%", near("music volume", 80, within: 5), best: 1),
        Job("music", nil, "In Tunes, set the volume to 10 percent", near("music volume", 10, within: 5), best: 1),
        Job("music", "playing Golden Hour", "In Tunes, skip to 1:30 in this song", near("music seek", 90, within: 5), best: 1),
        Job("music", "playing Deep Work", "In Tunes, go to 4:45 in this song", near("music seek", 285, within: 5), best: 1),
        Job("music", nil, "In Tunes, add Blue Coast to my Focus playlist", has("music added Blue Coast to Focus"), best: 2),
        Job("youtube", "watch eRsGyueVLvQ", "Skip to 7:30 in this video", near("youtube seek", 450, within: 5), best: 1),
        Job("youtube", "watch eRsGyueVLvQ", "Go to 2 minutes 15 seconds into this video", near("youtube seek", 135, within: 5), best: 1),
        Job("youtube", "watch aqz-KE-bpKQ", "Jump to the middle of this video", near("youtube seek", 317, within: 15), best: 1),
        Job("youtube", "watch R6MlUcmOul8", "Go to the part of this video where Celia says \"You broke my heart\"", near("youtube seek", 383, within: 6), best: 3),
        Job("youtube", "watch R6MlUcmOul8", "Go to the moment in this video where they say \"Memory overwrite complete\"", near("youtube seek", 538, within: 6), best: 3),
        Job("youtube", "watch R6MlUcmOul8", "Play this video from where Thom says \"I'm sorry\"", near("youtube seek", 407, within: 6), best: 3),
        Job("youtube", "watch R6MlUcmOul8", "Go to where the director calls action in this video", near("youtube seek", 292, within: 6), best: 3),
        Job("youtube", "watch R6MlUcmOul8 volume 50", "Turn this video's volume down to 20%", near("youtube volume", 20, within: 5), best: 1),
        Job("youtube", "watch aqz-KE-bpKQ", "Pause this video", last("youtube pause", among: ["youtube pause", "youtube play"]), best: 1),
        Job("spotify", nil, "Could you play a nice recent song on Spotify, one that you like, please?", { $0.last?.hasPrefix("playing ") == true }, best: 4),
        Job("spotify", nil, "On Spotify, play a song from the movie Her", { $0.last?.hasPrefix("playing ") == true }, best: 4),
        Job("spotify", nil, "On Spotify, search for Bohemian Rhapsody by Queen and play it", { $0.last?.contains("Bohemian Rhapsody") == true }, best: 4),
        Job("spotify", "play", "Pause the music on Spotify", { $0.last == "paused" }, best: 2),
        Job("browser", "Firefox", "Open Firefox and go to wikipedia dot org", inOneTab("wikipedia.org"), best: 2),
        Job("browser", "Google Chrome", "Find me flights from Oslo to Rome", inOneTab("http"), best: 1),
        Job("browser", "Safari", "Open Safari and go to YouTube", inOneTab("youtube.com"), best: 2),
        Job("browser", "Safari", "Search YouTube for piano music", inOneTab("youtube.com/results"), best: 1),
        Job("browser", "Safari", "Open two tabs in Safari, one with wikipedia dot org and one with example dot com", { $0.first == "new tabs 1" }, best: 3),
        Job("browser", "Safari", "Open Safari and look up the weather in Oslo", inOneTab("http"), best: 2),
    ] + ["Safari", "Google Chrome", "Brave Browser", "Firefox"].map { Job("browser", $0, "Search YouTube for learn Spanish and play the second video", inOneTab("youtube.com/watch"), best: 2) }

    static func run(_ options: Options) async throws {
        let (brain, name) = try await Connections.brain(options)
        let picked = options.string("only", "").split(separator: ",").compactMap { Int($0) }
        let chosen = jobs.enumerated().filter { picked.isEmpty || picked.contains($0.offset + 1) }
        let (profiles, samantha) = try EndToEnd.readyToSee(jobs.map(\.request))
        let times = options.int("times", 3), hands = Computer(isAssistant: { _ in false })
        print("\n\(name)")

        var done = 0, runs = 0, seconds: [Double] = [], tokens = Usage(), turns = 0, best = 0
        for scene in options.string("scenes", "music,youtube").split(separator: ",").map(String.init) {
            let here = chosen.filter { $0.element.scene == scene }
            guard !here.isEmpty else { continue }
            let player: any Player =
                switch scene {
                case "spotify": try await Spotify()
                case "browser": Browsers()
                default: try await EndToEnd.Fixture(scene: scene, isBrowser: scene == "youtube")
                }
            defer { player.end() }
            for (index, job) in here {
                for _ in 0..<times {
                    let (talked, seen) = try await Judging.untroubled(job.request, { () async throws -> (TaskBench.Talked, [String]) in
                        try await player.prepare(job.setup)
                        let talked = await TaskBench.talk(
                            [job.request], as: samantha, profiles: profiles, brain: WatchedBrain(brain: brain), hands: hands, isLearning: false, past: [],
                            limits: WorkLimits(rounds: options.int("turns", WorkLimits.rounds)), answering: { _, _ in scene == "browser" ? .no : .yes })
                        try await Task.sleep(for: .milliseconds(500))
                        return (talked, await player.heard())
                    }, talked: { $0.0 })
                    let isDone = talked.trouble == nil && job.isDone(seen) && (scene != "browser" || talked.seconds < 45)
                    runs += 1
                    if isDone { (done, turns, best) = (done + 1, turns + talked.replies.count, best + job.best) }
                    seconds.append(talked.seconds)
                    tokens.add(talked.usage)
                    print(
                        String(
                            format: "  %@ %2d %5.1f s  %d turns, best %d  %5.1fk in  %4.1fk out  %@%@", isDone ? "ok  " : "FAIL", index + 1, talked.seconds,
                            talked.replies.count, job.best, Double(talked.usage.input) / 1_000, Double(talked.usage.output) / 1_000, job.request,
                            talked.trouble.map { "  (\($0))" } ?? ""))
                    guard !isDone || options.string("show", "") == "all" else { continue }
                    talked.show(["the app saw: \(seen)"])
                }
            }
        }
        guard runs > 0 else { throw BenchError("No task matches --only") }
        let median = seconds.sorted()[seconds.count / 2]
        report(
            "\(name): media tasks", done == runs,
            String(
                format: "%d of %d, median %.1f s, %d turns where %d would do, %.0fk tokens in, %.1fk out", done, runs, median, turns, best,
                Double(tokens.input) / 1_000, Double(tokens.output) / 1_000))
    }
}
