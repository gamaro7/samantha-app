import AppKit
import SamanthaApp
import SamanthaBrain
import SamanthaControl
import SamanthaCore

enum LocalSettingsProbe {
    static func run(_ options: Options) async throws {
        let model = options.string("model", "qwen3.5:9b")
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: Samantha.identifier).first, let place = app.bundleURL else {
            throw BenchError("Start Samantha first")
        }
        let samantha = AXElement.app(app.processIdentifier), before = saved()
        _ = try await NSWorkspace.shared.openApplication(at: place, configuration: NSWorkspace.OpenConfiguration())
        let window = try await waitFor("the Settings window", seconds: 10) {
            samantha.elements(kAXWindowsAttribute).first { $0.firstDescendant { $0.role == kAXRowRole } != nil }
        }
        let pane = try await waitFor("AI in the sidebar", seconds: 5) {
            window.firstDescendant { $0.role == kAXRowRole && $0.firstDescendant { $0.text == "AI" || $0.label == "AI" } != nil }
        }
        _ = pane.set(kAXSelectedAttribute, kCFBooleanTrue)
        try await press("Set up", in: window)
        _ = try await waitFor("\(model) in the model list", seconds: 20) {
            window.firstDescendant { $0.role == kAXPopUpButtonRole && ($0.text == model || $0.label == model) }
        }
        let note = LocalModel.note(await LocalTrial.billions(of: LocalModel(name: model)))
        let noted = try? await waitFor("the note on \(model)", seconds: 10) { texts(in: window).first { $0.contains("Longer tasks go best") } }
        report("Settings notes a smaller model while it is chosen", noted == note, noted ?? "no note")
        let shown = texts(in: window), start = ContinuousClock.now
        try await press("Connect", in: window)
        let outcome = try await waitFor("the end of the check", seconds: 240) { () -> String? in
            if button("Connect", in: window) == nil { return "connected" }
            guard button("Connect", in: window)?.bool(kAXEnabledAttribute) == true else { return nil }
            return texts(in: window).subtracting(shown).sorted().joined(separator: " | ")
        }
        let now = saved()
        report("Connect in Settings, AI saves \(model)", outcome == "connected" && now?.provider == .local && now?.local?.name == model,
               "\(Int(start.millisecondsToNow)) ms, \(outcome), in use: \(now.map { $0.local?.name ?? $0.provider.rawValue } ?? "none")")
        let line = try? await waitFor("the line under On this Mac", seconds: 5) { texts(in: window).first { $0.hasPrefix(model) } }
        report("The row says what a smaller model does best", line == (note == nil ? model : "\(model), \(LocalModel.strengths)"), line ?? "none")
        guard let before, before.provider != .local else { return }
        let use = try await waitFor("Use for \(before.provider.name)", seconds: 5) { button("Use", in: window, beside: before.provider.name) }
        _ = use.perform(kAXPressAction)
        let back = try? await waitFor("\(before.provider.name) in use again", seconds: 5) { saved().flatMap { $0.provider == before.provider ? $0 : nil } }
        report("Use switches back to \(before.provider.name)", back != nil, back.map { "in use: \($0.provider.rawValue)" } ?? "still \(saved()?.provider.rawValue ?? "none")")
    }

    private static func saved() -> Connection? {
        UserDefaults(suiteName: Samantha.identifier)?.data(forKey: "connection").flatMap { try? JSONDecoder().decode(Connection.self, from: $0) }
    }

    private static func texts(in window: AXElement) -> Set<String> {
        Set(window.descendants().filter { $0.role == kAXStaticTextRole }.compactMap(\.text))
    }

    private static func button(_ title: String, in window: AXElement, beside name: String? = nil) -> AXElement? {
        window.firstDescendant { element in
            guard element.role == kAXButtonRole, element.label == title else { return false }
            guard let name else { return true }
            var holder = element.element(kAXParentAttribute)
            for _ in 0..<3 {
                if holder?.firstDescendant(where: { $0.text == name || $0.label == name }) != nil { return true }
                holder = holder?.element(kAXParentAttribute)
            }
            return false
        }
    }

    private static func press(_ title: String, in window: AXElement) async throws {
        let found = try await waitFor(title, seconds: 10) { button(title, in: window) }
        _ = found.perform(kAXPressAction)
    }
}
