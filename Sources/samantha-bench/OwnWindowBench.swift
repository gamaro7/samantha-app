import AppKit
import SamanthaApp
import SamanthaControl
import SamanthaCore
import SamanthaSpeech
import SamanthaTesting
import SwiftUI

@MainActor
enum OwnWindowBench {
    static func run(_ options: Options) async throws {
        try EndToEnd.needAccessibility()
        guard !ScreenLock.isLocked else { throw BenchError("Unlock this Mac first") }
        if options.string("settings", "") == "yes" {
            if try await failedSettings() > 0 { exit(1) }
            return
        }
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

    private static let left: Set = ["Open at login", "Remote", "Cover", "Cover shows", "Fast or smart"], always = "Finder"

    private static func failedSettings() async throws -> Int {
        let kept = ["preferences", "dailyLimit"], defaults = UserDefaults.standard, before = kept.map(defaults.object(forKey:))
        kept.forEach(defaults.removeObject(forKey:))
        defer { for (key, value) in zip(kept, before) { defaults.set(value, forKey: key) } }
        let window = SettingsWindow(AppModel(try Stage.store())), computer = Computer(showSettings: { await window.show($0) })
        func shown(_ label: String, _ request: UserRequest) async throws -> (number: Int, line: String) {
            _ = try await computer.look()
            guard case .text(let found) = await computer.perform(Action.find(label), for: request),
                let line = found.split(separator: "\n").first(where: { line in line.contains(label) && ["switch", "checkbox", "pop-up button"].contains { line.contains(" \($0) ") } }),
                let number = line.dropFirst().split(separator: " ").first.flatMap({ Int($0) })
            else { throw BenchError("“\(label)” isn't found in the window") }
            return (number, String(line.prefix { $0 != "@" }))
        }
        func change(_ control: SimulatedMac.Own.Control, in pane: SettingsPane, saying said: String) async throws -> (outcome: ActionOutcome, before: String, after: String) {
            let wanted = ["Work in", "Write messages in"].contains(control.label) ? always : SoundUse(rawValue: control.label).flatMap { SoundDevices.now[$0].all.first?.name } ?? control.wanted
            let request = UserRequest(said.replacingOccurrences(of: control.wanted, with: wanted))
            guard case .done = await computer.perform(Action.settings(pane), for: request) else { throw BenchError("\(pane.rawValue) didn't open") }
            try await Task.sleep(for: .milliseconds(400))
            let found = try await shown(control.label, request)
            let outcome = await computer.perform(control.isSwitch ? .press(control: found.number) : .select(control: found.number, option: wanted), for: request)
            try await Task.sleep(for: .milliseconds(400))
            return (outcome, found.line, try await shown(control.label, request).line)
        }
        let all = SimulatedMac.Own.panes.flatMap { pane, controls in controls.filter { !left.contains($0.label) }.map { (pane, $0) } }
        func setting(_ label: String) throws -> (pane: SettingsPane, control: SimulatedMac.Own.Control) {
            guard let found = all.first(where: { $0.1.label == label }) else { throw BenchError("\(label) is gone") }
            return found
        }
        func staysGreyedOut(_ label: String) async throws -> Bool {
            let (pane, control) = try setting(label), tried = try await change(control, in: pane, saying: control.asked), told = "\(tried.outcome)"
            return report("\(label), greyed out", tried.before == tried.after && tried.after.contains("greyed out") && !tried.outcome.isDone && told.contains("greyed out"), "\(tried.after): \(told)")
        }
        func opensItsList(_ label: String) async throws -> Bool {
            let (pane, control) = try setting(label), last = control.options.last ?? "", request = UserRequest("Set \(label) to \(last)")
            _ = await computer.perform(Action.settings(pane), for: request)
            try await Task.sleep(for: .milliseconds(400))
            let number = try await shown(label, request).number, opened = await computer.perform(.press(control: number), for: request)
            let chosen = await computer.perform(.select(control: number, option: last), for: request)
            try await Task.sleep(for: .milliseconds(400))
            let after = try await shown(label, request).line
            var isTold = false
            if case .text(Snapshot.openedList(control.options, number: number)) = opened { isTold = true }
            return report("\(label), opened by a press", isTold && chosen.isDone && after.contains(last), "\(after)\(isTold ? "" : ", told \(opened)")\(chosen.isDone ? "" : ", \(chosen)")")
        }
        var failed = try await staysGreyedOut("Position") ? 0 : 1
        let bar = try setting("Menu bar only")
        _ = try await change(bar.control, in: bar.pane, saying: "Turn off Menu bar only")
        for (pane, control) in all.filter({ !$0.1.isSwitch }) + all.filter(\.1.isSwitch).reversed() {
            do {
                let other = try await change(control, in: pane, saying: "Summarize this page"), own = try await change(control, in: pane, saying: control.asked)
                var asksOther = false, asksOwn = false
                if case .question = other.outcome { asksOther = true }
                if case .question = own.outcome { asksOwn = true }
                let isKept = other.before == other.after, isChanged = own.before != own.after
                let passed = asksOther && isKept && (control.needsYes ? asksOwn && !isChanged : own.outcome.isDone && isChanged)
                if !passed { failed += 1 }
                report("\(pane.rawValue), \(control.label)", passed, """
                    \(own.before) to \(own.after)\(asksOwn ? ", asks first" : "")\(own.outcome.isDone || asksOwn ? "" : ", \(own.outcome)"); \
                    \(asksOther && isKept ? "asks" : "didn't ask, \(other.outcome)") when the user wanted something else
                    """)
            } catch {
                failed += 1
                report("\(pane.rawValue), \(control.label)", false, "\(error)")
            }
        }
        if try await !staysGreyedOut("Show the work") { failed += 1 }
        if try await !opensItsList("Stay awake for") { failed += 1 }
        report("her real settings", failed == 0, "\(all.count) settings, \(failed) failed")
        return failed
    }

    private static var dockIcons: Int {
        let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first.map { AXElement.app($0.processIdentifier) }
        return dock?.descendants().count { $0.label == "SamanthaBench" } ?? 0
    }

    private static var isInFront: Bool { NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid() && NSApp.keyWindow != nil }
}
