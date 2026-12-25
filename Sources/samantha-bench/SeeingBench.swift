import AppKit
import SamanthaControl
import SamanthaCore

@MainActor
enum SeeingBench {
    private struct Case {
        let request: String, expected: String
    }

    private static let cases = [
        Case(request: "There's a button in this window that greets me, use it", expected: "pressed Say hello"),
        Case(request: "There's a blue circle in this window, click on it", expected: "canvas blue"),
        Case(request: "I see a red square in this window, click on it", expected: "canvas red"),
        Case(request: "On the shop page in this window, I'd like to see more items", expected: "web more"),
    ]

    static func run(_ options: Options) async throws {
        let (profiles, samantha) = try EndToEnd.readyToSee(cases.map(\.request))
        let (brain, name) = try await Connections.brain(options)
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

        var done = 0
        for test in cases {
            for _ in 0..<times {
                let (talked, seen) = try await Judging.untroubled(test.request, { () async throws -> (TaskBench.Talked, [String]) in
                    try await fixture.front()
                    await fixture.tell("clear")
                    let talked = await TaskBench.talk(
                        [test.request], as: samantha, profiles: profiles, brain: WatchedBrain(brain: brain), hands: seeing, isLearning: false, past: [])
                    try await Task.sleep(for: .milliseconds(500))
                    return (talked, fixture.news())
                }, talked: { $0.0 })
                let isDone = talked.trouble == nil && seen.filter { $0 == test.expected }.count == 1
                if isDone { done += 1 }
                print(String(format: "  %@ %5.1f s  %@%@", isDone ? "ok  " : "FAIL", talked.seconds, test.request, talked.trouble.map { "  (\($0))" } ?? ""))
                guard !isDone || isShown else { continue }
                talked.show(["the app saw: \(seen)"])
            }
        }
        let isSeen = report(
            "\(name), from real screenshots: by number, by position in the picture, and on a web page", done == cases.count * times,
            "\(done) of \(cases.count * times)")
        if !(isPlaced && isSeen) { throw BenchError("Some checks failed") }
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
