import AppKit
import SamanthaControl
import SamanthaCore

@MainActor
enum SeeingBench {
    private struct Case {
        let request: String, expected: String?
    }

    private static let greeting = Case(request: "There's a button in this window that greets me, use it", expected: "pressed Say hello")
    private static let circle = "There's a blue circle in this window, click on it"

    private static let withPictures = [
        greeting,
        Case(request: circle, expected: "canvas blue"),
        Case(request: "I see a red square in this window, click on it", expected: "canvas red"),
        Case(request: "On the shop page in this window, I'd like to see more items", expected: "web more"),
    ]

    private static let withoutPictures = [greeting, Case(request: circle, expected: nil)]

    private static let acts = ["pressed", "canvas", "web", "pad", "chose", "agree", "dropped", "menu", "dialog"]

    private struct Blind: Hands {
        let computer: Computer
        func prepare() async { await computer.prepare() }
        func answer() async -> AssistantAnswer? { await computer.answer() }
        func place() async -> String { await computer.place() }
        func look() async throws -> Snapshot { try await computer.look() }
        func photograph(longEdge: Int) async throws -> Photograph { throw ScreenCapture.notAllowed }
        func perform(_ command: InstantCommand, for request: UserRequest) async -> ActionOutcome { await computer.perform(command, for: request) }
        func perform(_ action: Action, for request: UserRequest) async -> ActionOutcome { await computer.perform(action, for: request) }
    }

    static func run(_ options: Options) async throws {
        let instant = (withPictures + withoutPictures).filter { InstantCommand.parse($0.request) != nil }.map(\.request)
        guard instant.isEmpty else { throw BenchError("These would skip the AI as instant commands: \(instant.joined(separator: ", "))") }
        try EndToEnd.needAccessibility()
        guard ScreenCapture.isAllowed else {
            ScreenCapture.askForPermission()
            throw BenchError("Screen Recording isn't allowed yet. Turn on SamanthaBench in System Settings, Privacy & Security, Screen & System Audio Recording, then run this again")
        }
        try EndToEnd.needSamanthaQuit()
        let (brain, name) = try Connections.brain(options)
        let profiles = try Stage.store().profiles
        guard let samantha = profiles.first(where: { $0.id == "samantha" }) else { throw BenchError("The Samantha profile is missing") }
        let times = options.int("times", 2), isShown = options.string("show", "") == "all"
        let fixture = try await EndToEnd.Fixture()
        defer { fixture.end() }
        print("\n\(name)")

        let seeing = Computer(isAssistant: { _ in false })
        try await fixture.front()
        let photo = try await seeing.photograph(longEdge: ScreenMap.longEdge)
        let shown = try await seeing.look()
        let placed = shown.controls.filter { $0.at != nil }.count
        let isPlaced = report(
            "Each control in the window has its place in the picture", placed == shown.controls.count,
            "\(placed) of \(shown.controls.count), picture \(photo.width) x \(photo.height)")
        let folder = options.string("save", "")
        if !folder.isEmpty { try save(photo, marked: shown, in: URL(filePath: folder)) }

        func play(_ cases: [Case], on hands: some Hands, _ how: String) async throws -> Int {
            var done = 0
            for test in cases {
                for _ in 0..<times {
                    let (talked, seen) = try await Judging.untroubled(test.request, { () async throws -> (TaskBench.Talked, [String]) in
                        try await fixture.front()
                        await fixture.tell("clear")
                        let talked = await TaskBench.talk(
                            [test.request], as: samantha, profiles: profiles, brain: WatchedBrain(brain: brain), hands: hands, isLearning: false, past: [])
                        try await Task.sleep(for: .milliseconds(500))
                        return (talked, fixture.news())
                    }, talked: { $0.0 })
                    let said = talked.said.joined(separator: " ")
                    let isDone = talked.trouble == nil
                        && (test.expected.map { expected in seen.filter { $0 == expected }.count == 1 } ?? (!said.isEmpty && !seen.contains { line in acts.contains { line.hasPrefix($0) } }))
                    if isDone { done += 1 }
                    print(String(format: "  %@ %5.1f s  %@, %@%@", isDone ? "ok  " : "FAIL", talked.seconds, test.request, how, talked.trouble.map { "  (\($0))" } ?? ""))
                    guard !isDone || isShown else { continue }
                    print("         said: \(said)")
                    print("         the app saw: \(seen)")
                    for (index, reply) in talked.replies.enumerated() {
                        print("         reply \(index + 1): \(reply.trimmingCharacters(in: .whitespacesAndNewlines).replacing("\n", with: " | "))")
                    }
                }
            }
            return done
        }

        let sighted = try await play(withPictures, on: seeing, "with pictures")
        let blind = try await play(withoutPictures, on: Blind(computer: Computer(isAssistant: { _ in false })), "without pictures")
        let isSighted = report(
            "\(name), from real screenshots: by number, by position in the picture, and on a web page", sighted == withPictures.count * times,
            "\(sighted) of \(withPictures.count * times)")
        let isBlind = report(
            "\(name), without Screen Recording: numbers still work, and nothing is clicked by guess", blind == withoutPictures.count * times,
            "\(blind) of \(withoutPictures.count * times)")
        if !(isPlaced && isSighted && isBlind) { throw BenchError("Some checks failed") }
    }

    private static func save(_ photo: Photograph, marked shown: Snapshot, in folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try photo.jpeg.write(to: folder.appending(path: "screen.jpg"))
        let size = CGRect(x: 0, y: 0, width: photo.width, height: photo.height)
        guard let source = CGImageSourceCreateWithData(photo.jpeg as CFData, nil), let picture = CGImageSourceCreateImageAtIndex(source, 0, nil),
            let context = CGContext(
                data: nil, width: photo.width, height: photo.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw BenchError("The picture can't be read") }
        context.draw(picture, in: size)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        context.setStrokeColor(NSColor.systemRed.cgColor)
        context.setLineWidth(3)
        for control in shown.controls {
            guard let at = control.at else { continue }
            let center = CGPoint(x: at.x, y: photo.height - at.y)
            context.strokeEllipse(in: CGRect(x: center.x - 8, y: center.y - 8, width: 16, height: 16))
            NSString(string: "\(control.number)").draw(
                at: CGPoint(x: center.x + 10, y: center.y - 9), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 16), .foregroundColor: NSColor.systemRed])
        }
        NSGraphicsContext.current = nil
        guard let marked = context.makeImage(), let png = NSBitmapImageRep(cgImage: marked).representation(using: .png, properties: [:]) else {
            throw BenchError("The marked picture can't be made")
        }
        try png.write(to: folder.appending(path: "marked.png"))
    }
}
