import AppKit
import SamanthaApp
import SamanthaControl
import SamanthaCore
import SwiftUI

@MainActor
enum OwnWindowBench {
    static func run(_ options: Options) async throws {
        try EndToEnd.needAccessibility()
        guard !ScreenLock.isLocked else { throw BenchError("Unlock this Mac first") }
        let runs = options.int("runs", 20), fixture = try await EndToEnd.Fixture(), cover = Cover()
        defer {
            cover.lower()
            fixture.end()
        }
        var failed = 0
        for isCovered in [false, true] {
            if isCovered { try cover.raise(.animation, accent: "#FF7F6B") }
            for isHerStep in [false, true] {
                let window = AppWindow("Samantha Settings") { Text("General").frame(width: 720, height: 670) }
                let computer = Computer(showSettings: { _ in await window.show() })
                var times: [Double] = [], others: Set<String> = []
                for _ in 0..<runs {
                    try await fixture.front()
                    let start = ContinuousClock.now
                    if isHerStep {
                        let outcome = await computer.perform(Action.settings(.general), for: UserRequest("Open your settings, General"))
                        if case .done = outcome, isInFront { times.append(start.millisecondsToNow) } else { others.insert("\(outcome), \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "nothing") in front") }
                    } else {
                        window.show()
                        while !isInFront, start.millisecondsToNow < 2_000 { try await Task.sleep(for: .milliseconds(5)) }
                        if isInFront { times.append(start.millisecondsToNow) }
                    }
                    window.close()
                    for _ in 0..<150 where NSApp.activationPolicy() != .accessory { try await Task.sleep(for: .milliseconds(20)) }
                }
                if times.count < runs { failed += 1 }
                report("\(isHerStep ? "her own step" : "a click on Settings")\(isCovered ? ", under the cover" : "")", times.count == runs,
                       "in front \(times.count) of \(runs) times\(times.isEmpty ? "" : ", \(Int(times.sorted()[times.count / 2])) ms in the middle, \(Int(times.max() ?? 0)) ms at the slowest")\(others.isEmpty ? "" : ". Otherwise: \(others.sorted().joined(separator: "; "))")")
            }
            cover.lower()
        }
        try await Task.sleep(for: .seconds(1))
        let left = dockIcons
        report("Dock icons", left == 0, "\(left) left after \(runs * 4) openings")
        if failed > 0 || left > 0 { exit(1) }
    }

    private static var dockIcons: Int {
        let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first.map { AXElement.app($0.processIdentifier) }
        return dock?.descendants().count { $0.label == "SamanthaBench" } ?? 0
    }

    private static var isInFront: Bool { NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid() && NSApp.keyWindow != nil }
}
