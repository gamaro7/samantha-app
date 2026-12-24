import Foundation
import SamanthaApp
import SamanthaSession

@MainActor
enum GreetingBench {
    static func run(_ options: Options) async throws {
        for (round, voice) in FaceTalkBench.voices.enumerated() {
            for isGoingOn in [false, true] {
                let folder = URL.temporaryDirectory.appending(path: "samantha-greeting-\(ProcessInfo.processInfo.processIdentifier)-\(round)-\(isGoingOn)", directoryHint: .isDirectory)
                let own = try TrialHome(in: folder), log = folder.appending(path: "greeting.txt"), history = History(folder: own.data.appending(path: "History", directoryHint: .isDirectory))
                defer {
                    own.forgetSettings()
                    try? FileManager.default.removeItem(at: folder)
                }
                own.use(#"{"isRemoteOn":false,"hasFace":false,"wakesByName":true}"#)
                try own.useAI()
                let opened = Date.now
                try await history.add(Moment(.reply, "Talk to you later.", by: "Samantha", at: opened.addingTimeInterval(-5 * 3_600)))
                let samantha = try await own.launch(Bundle.main.bundleURL, ["greeting", "--talking", voice, "--goes-on", "\(isGoingOn)", "--log", log.path])
                if await !TrialHome.ended(samantha, within: 260) { samantha.forceTerminate() }
                print((try? String(contentsOf: log, encoding: .utf8)) ?? "FAIL  she wrote nothing")
                let said = await history.moments(in: opened..<Date.distantFuture)
                for moment in said { print("      \(moment.kind.rawValue): \(moment.text)") }
                report("\(voice)\(isGoingOn ? ", going on" : ""): one answer", said.count { $0.kind == .reply } == 1, "\(said.count { $0.kind == .reply })")
            }
        }
    }

    static func talk(_ options: Options) -> Never {
        let microphone = PretendMicrophone(), voice = options.string("talking", ""), isGoingOn = options.string("goes-on", "") == "true"
        SamanthaApp.run(hearing: microphone.frames) { model in
            Task {
                do { try await converse(with: model, microphone, voice, isGoingOn) } catch { print("FAIL  \(error)") }
                SamanthaApp.quit()
            }
        }
    }

    private static func converse(with model: AppModel, _ microphone: PretendMicrophone, _ voice: String, _ isGoingOn: Bool) async throws {
        _ = try await waitFor("her, ready to listen", seconds: 200) { @MainActor in model.isReady ? true : nil }
        try await Task.sleep(for: .seconds(3))
        let spoken = try await Recordings.load("greeting-\(voice)", ["Hey Samantha.", "What's the tallest mountain in the world?"].map { Recordings.Item(text: $0, voice: "mac:\(voice)") })
        if isGoingOn {
            _ = await FaceTalkBench.say(spoken[0], to: microphone, seconds: 10) { model.status.state == .listening }
            try await Task.sleep(for: .seconds(1))
        }
        let after = await FaceTalkBench.say(spoken[isGoingOn ? 1 : 0], to: microphone, seconds: 20) { model.status.state == .speaking }
        report("\(voice): “Hey Samantha”\(isGoingOn ? ", a second later a question" : " and nothing more"), until she is heard", after != nil, after.map { "\($0) ms" } ?? "\(model.status.state)")
        _ = await until(seconds: 20) { model.status.state == .listening }
        try await Task.sleep(for: .seconds(4))
    }
}
