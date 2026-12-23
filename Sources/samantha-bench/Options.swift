import Foundation
import SamanthaCore

struct Options {
    let command: String?
    private var values: [String: String] = [:]

    init(_ arguments: [String]) {
        command = arguments.first
        var rest = arguments.dropFirst()
        while let key = rest.popFirst() {
            guard key.hasPrefix("--") else { continue }
            if let next = rest.first, !next.hasPrefix("--") {
                values[String(key.dropFirst(2))] = next
                rest = rest.dropFirst()
            } else {
                values[String(key.dropFirst(2))] = "true"
            }
        }
    }

    func with(_ key: String, _ value: String) -> Options {
        var copy = self
        copy.values[key] = value
        return copy
    }

    func string(_ key: String, _ fallback: String) -> String { values[key] ?? fallback }
    func int(_ key: String, _ fallback: Int) -> Int { values[key].flatMap(Int.init) ?? fallback }
}

struct BenchError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

@discardableResult
func report(_ name: String, _ passed: Bool, _ detail: String) -> Bool {
    print("\(passed ? "PASS" : "FAIL")  \(name): \(detail)")
    return passed
}

func waitFor<T>(_ what: String, seconds: Int, _ find: () async -> T?) async throws -> T {
    let deadline = ContinuousClock.now + .seconds(seconds)
    while ContinuousClock.now < deadline {
        if let found = await find() { return found }
        try await Task.sleep(for: .milliseconds(250))
    }
    throw BenchError("couldn't find \(what)")
}

@MainActor
func until(seconds: Double = 3, every pause: Duration = .milliseconds(10), _ isSo: () async -> Bool) async -> Bool {
    let end = ContinuousClock.now + .seconds(seconds)
    while ContinuousClock.now < end {
        if await isSo() { return true }
        try? await Task.sleep(for: pause)
    }
    return await isSo()
}

func ms(_ time: Duration) -> String { String(format: "%.2f ms", time.milliseconds) }

func spread(_ times: [Duration]) -> String { let sorted = times.sorted(); return "\(ms(sorted[sorted.count / 2])) typical, \(ms(sorted.last!)) worst" }
