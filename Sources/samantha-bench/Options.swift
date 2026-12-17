import Foundation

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

/// Prints a result against its target. Returns whether it passed.
@discardableResult
func report(_ name: String, _ passed: Bool, _ detail: String) -> Bool {
    print("\(passed ? "PASS" : "FAIL")  \(name): \(detail)")
    return passed
}
