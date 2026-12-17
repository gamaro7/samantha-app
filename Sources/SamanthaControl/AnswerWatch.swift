import ApplicationServices
import Foundation
import SamanthaCore

/// Watches the window of an AI that was written to, until its answer is complete.
struct AnswerWatch: Sendable {
    /// How long the text has to stay the same, and how long to wait for it in all.
    static let quiet = Duration.seconds(4), patience = Duration.seconds(20 * 60), silence = Duration.seconds(3 * 60)

    let id = UUID()
    let name: String
    let window: AXElement
    /// The text of a terminal. Nil for an app, whose whole window is read.
    let terminal: AXElement?
    let sent: String
    /// What was on screen before.
    let before: [String]

    init(_ name: String, window: AXElement, terminal: AXElement?, sent: String) {
        (self.name, self.window, self.terminal, self.sent) = (name, window, terminal, sent)
        before = Self.read(window, terminal)?.lines ?? []
    }

    private static func read(_ window: AXElement, _ terminal: AXElement?) -> (lines: [String], isWorking: Bool)? {
        if let terminal {
            guard let text = terminal.visibleText else { return nil }
            let lines = text.split(separator: "\n").map(String.init)
            return (lines, Assistant.isWorking(lines))
        }
        guard window.answers else { return nil }
        let tree = Reading.window(window, focus: nil).tree
        let lines = tree.text(of: 0).split(separator: "\n").map(String.init)
        return (lines, tree.nodes.indices.contains { tree.role($0) == "button" && Assistant.stopButtons.contains(tree.label($0).lowercased()) } || Assistant.isWorking(lines))
    }

    /// Nil when its window is gone, or nothing new appears.
    func answer(quiet: Duration = quiet, every pause: Duration = .milliseconds(1_500)) async -> String? {
        let start = ContinuousClock.now
        var last: [String] = [], since = start, misses = 0
        while .now - start < Self.patience {
            guard (try? await Task.sleep(for: pause)) != nil else { return nil }
            guard let (lines, isWorking) = Self.read(window, terminal) else {
                misses += 1
                if misses > 5 { return nil }
                continue
            }
            misses = 0
            if isWorking || lines != last { (last, since) = (lines, .now); continue }
            guard .now - since >= quiet else { continue }
            let answer = Assistant.answer(in: lines, since: before, to: sent)
            if !answer.isEmpty { return answer }
            if .now - since >= Self.silence { return nil }
        }
        return nil
    }
}
