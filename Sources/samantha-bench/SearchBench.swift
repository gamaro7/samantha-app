import CoreGraphics
import Foundation
import ImageIO
import SamanthaControl
import SamanthaCore

@MainActor
enum SearchBench {
    enum Way: String, CaseIterable {
        case none, fixed, treeStill, treeChange, pictureStill, pictureChange, fromBefore
    }

    struct Search {
        let name: String, scene: String, setup: [String], field: (Snapshot.Control) -> Bool, query: String, submits: Bool, result: String
    }

    static let still = Duration.milliseconds(400), limit = Duration.seconds(4)

    static func run(_ options: Options) async throws {
        try EndToEnd.needAccessibility()
        try EndToEnd.needScreenRecording()
        let times = options.int("times", 3), named = options.string("ways", "").split(separator: ",").map(String.init)
        let ways = named.isEmpty ? Way.allCases : Way.allCases.filter { named.contains($0.rawValue) }
        let tunes = { (delay: Int) in
            Search(
                name: "Tunes, results after \(delay) ms", scene: "music", setup: ["slow \(delay)"], field: { $0.label == "Search" }, query: "Deep Work",
                submits: false, result: "music results Deep Work")
        }
        let searches = [0, 800, 2_000, 4_000].map(tunes) + [
            Search(
                name: "YouTube search from the address bar", scene: "youtube", setup: ["watch aqz-KE-bpKQ"], field: { $0.label == "Address" },
                query: "blender open movie", submits: true, result: "youtube results")
        ]
        for search in searches {
            let fixture = try await EndToEnd.Fixture(scene: search.scene, isBrowser: search.scene == "youtube")
            defer { fixture.end() }
            print("\n\(search.name)")
            for way in ways {
                var found = 0, waited: [Duration] = []
                for _ in 0..<times {
                    try await fixture.front()
                    await fixture.tell("clear")
                    for order in search.setup { guard await fixture.tell(order, within: .seconds(90)) else { throw BenchError("The page wasn't ready: \(order)") } }
                    let computer = Computer(), request = UserRequest("Search for \(search.query)")
                    let seen = try await computer.look()
                    guard let field = seen.controls.first(where: search.field) else { throw BenchError("No search box in \(search.name)") }
                    let before = try await Shade(computer.photograph(longEdge: 320).jpeg)
                    let steps: [Action] = [.type(control: field.number, text: search.query)] + (search.submits ? [.key(KeyCombo([], "return"))] : [])
                    guard case .done = await computer.perform(steps, for: request) else { throw BenchError("The search wasn't typed in \(search.name)") }
                    let start = ContinuousClock.now
                    try await settle(way, computer, before: before, isTold: options.string("tell", "") == "true")
                    waited.append(.now - start)
                    if await fixture.saw(search.result, within: .zero) { found += 1 }
                    _ = await fixture.saw(search.result, within: .seconds(8))
                }
                let median = waited.sorted()[waited.count / 2]
                print(String(format: "  %-14@ %d of %d found, waited %5.2f s median, %5.2f s longest", way.rawValue, found, times, median.milliseconds / 1_000, waited.max()!.milliseconds / 1_000))
            }
        }
    }

    static func settle(_ way: Way, _ computer: Computer, before: Shade, isTold: Bool) async throws {
        switch way {
        case .none: return
        case .fixed: try await Task.sleep(for: .milliseconds(1_500))
        case .treeStill: try await quiet(afterChange: false) { try await computer.look().text }
        case .treeChange: try await quiet(afterChange: true) { try await computer.look().text }
        case .pictureStill: try await quiet(afterChange: false) { try await computer.photograph(longEdge: 320).jpeg }
        case .pictureChange: try await quiet(afterChange: true) { try await computer.photograph(longEdge: 320).jpeg }
        case .fromBefore:
            let end = ContinuousClock.now + limit, start = ContinuousClock.now
            var last = before, since = ContinuousClock.now
            while .now < end {
                let now = try await Shade(computer.photograph(longEdge: 320).jpeg)
                let (fromBefore, fromLast) = (now.change(from: before), now.change(from: last))
                if isTold { print(String(format: "    %4.0f ms: %.4f from before, %.4f from last", (ContinuousClock.now - start).milliseconds, fromBefore, fromLast)) }
                if fromLast > Shade.still || fromBefore < Shade.moved { since = .now }
                if .now - since >= Shade.settled { return }
                last = now
                try await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    struct Shade {
        static let moved = 0.015, still = 0.002, settled = Duration.milliseconds(300)
        let pixels: [UInt8]

        init(_ jpeg: Data) throws {
            guard let source = CGImageSourceCreateWithData(jpeg as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw BenchError("The picture can't be read") }
            var pixels = [UInt8](repeating: 0, count: image.width * image.height)
            let drawn = pixels.withUnsafeMutableBytes { room in
                CGContext(data: room.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
                    .map { $0.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height)); return true } ?? false
            }
            guard drawn else { throw BenchError("The picture can't be read") }
            self.pixels = pixels
        }

        func change(from other: Shade) -> Double {
            guard other.pixels.count == pixels.count, !pixels.isEmpty else { return 1 }
            return Double(zip(pixels, other.pixels).count { abs(Int($0) - Int($1)) > 8 }) / Double(pixels.count)
        }
    }

    private static func quiet<Seen: Equatable>(afterChange: Bool, _ read: () async throws -> Seen) async throws {
        let end = ContinuousClock.now + limit
        var last = try await read(), since = ContinuousClock.now, hasChanged = !afterChange
        while .now < end {
            try await Task.sleep(for: .milliseconds(100))
            let seen = try await read()
            if seen != last {
                (last, since, hasChanged) = (seen, .now, true)
            } else if hasChanged, .now - since >= still {
                return
            }
        }
    }
}
