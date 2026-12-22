import CoreGraphics
import Foundation
import SamanthaCore

enum SealBench {
    static func run(_ options: Options) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "samantha-seal-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let sealer = Sealer(folder: folder), secret = Data(repeating: 7, count: 64), clock = ContinuousClock()
        var sealed = Data()
        let made = try clock.measure { sealed = try sealer.seal(secret, for: "bench") }
        var seals: [Duration] = [], opens: [Duration] = [], failed = 0
        for _ in 0..<options.int("runs", 100) {
            var again = Data(), opened: Data?
            seals.append(try clock.measure { again = try sealer.seal(secret, for: "bench") })
            opens.append(clock.measure { opened = sealer.open(again, for: "bench") })
            if opened != secret { failed += 1 }
        }
        report("seal", failed == 0, "key made in \(ms(made)), sealed \(spread(seals)), opened \(spread(opens)), \(failed) of \(opens.count) failed to open")
        let wait = options.int("wait", 0)
        guard wait > 0 else { return }
        let end = clock.now + .seconds(wait)
        while clock.now < end {
            let locked = (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true
            print("\(Date().formatted(date: .omitted, time: .standard))  \(locked ? "locked  " : "unlocked")  \(sealer.open(sealed, for: "bench") == secret ? "opened" : "FAILED")")
            Thread.sleep(forTimeInterval: 2)
        }
    }

    private static func ms(_ time: Duration) -> String { String(format: "%.1f ms", Double(time.components.attoseconds) / 1e15 + Double(time.components.seconds) * 1000) }
    private static func spread(_ times: [Duration]) -> String { let sorted = times.sorted(); return "\(ms(sorted[sorted.count / 2])) typical, \(ms(sorted.last!)) worst" }
}
