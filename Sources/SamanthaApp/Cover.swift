import AppKit
import SamanthaControl
import SamanthaCore
import SwiftUI

@MainActor
package final class Cover: Covering {
    package enum Look: String, Codable, CaseIterable { case animation = "Her animation", black = "Black" }

    enum Failure: LocalizedError {
        case noGuard(String), notHeld, notAllowed, locking

        var errorDescription: String? {
            switch self {
            case .noGuard(let why): "The program that locks this Mac if Samantha stops couldn’t start: \(why)."
            case .notHeld: "Samantha couldn’t hold this Mac’s keyboard and trackpad."
            case .notAllowed: "Samantha needs Accessibility on this Mac before she can work for you."
            case .locking: "This Mac is locking."
            }
        }
    }

    static let keepsAppsDrawing = 0.9999, words = "This Mac is covered"

    private(set) var windows: [NSWindow] = []
    private var watchdog: Process?, toWatchdog: FileHandle?, beat: Task<Void, Never>?
    private let awake = KeepAwake("This Mac is covered")

    private(set) var isUp = false
    private var look: Look?, accent = ""
    var hidesScreens: Bool { !windows.isEmpty }
    var problem: String? { didSet { if problem != oldValue { dress() } } }
    package var guardEnded: () -> Void = {}

    package init() {}

    package func raise(_ look: Look?, accent: String) throws {
        guard !isUp else { return }
        try startGuard()
        isUp = true
        awake.isOn = true
        fit(look, accent: accent)
    }

    func fit(_ look: Look?, accent: String) {
        (self.look, self.accent) = (look, accent)
        let before = windows
        windows = look.map { look in NSScreen.screens.map { Self.window(over: $0, look, accent: accent, problem: problem) } } ?? []
        windows.forEach { $0.orderFrontRegardless() }
        before.forEach { $0.close() }
    }

    func wear(_ look: Look?, accent: String) {
        guard isUp else { return }
        guard look != nil, hidesScreens else { return fit(look, accent: accent) }
        (self.look, self.accent) = (look, accent)
        dress()
    }

    private func dress() {
        guard let look else { return }
        windows.forEach { Self.dress($0, look, accent: accent, problem: problem) }
    }

    static func window(over screen: NSScreen, _ look: Look, accent: String, problem: String? = nil) -> NSWindow {
        let window = NSPanel(over: screen, .black)
        window.alphaValue = keepsAppsDrawing
        dress(window, look, accent: accent, problem: problem)
        return window
    }

    private static func dress(_ window: NSWindow, _ look: Look, accent: String, problem: String?) {
        window.contentView = NSHostingView(rootView: CoverView(look: look, ground: Color(nsColor: Backdrop.color(accent)), problem: problem))
    }

    package func lower() {
        windows.forEach { $0.close() }
        (windows, isUp, problem) = ([], false, nil)
        awake.isOn = false
        beat?.cancel()
        watchdog?.terminationHandler = nil
        toWatchdog.map(LockGuard.dismiss)
        (watchdog, toWatchdog, beat) = (nil, nil, nil)
    }

    private func startGuard() throws {
        guard let executable = Bundle.main.url(forAuxiliaryExecutable: "samantha-guard") else { throw Failure.noGuard("it isn’t part of this copy of Samantha") }
        signal(SIGPIPE, SIG_IGN)
        let process = Process(), pipe = Pipe()
        (process.executableURL, process.standardInput) = (executable, pipe)
        process.terminationHandler = { [weak self] ended in Task { @MainActor in if self?.watchdog === ended { self?.guardEnded() } } }
        do { try process.run() } catch { throw Failure.noGuard(error.explained) }
        let writing = pipe.fileHandleForWriting
        (watchdog, toWatchdog) = (process, writing)
        beat = Task { @MainActor in
            while !Task.isCancelled {
                LockGuard.beat(to: writing)
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

private struct CoverView: View {
    let look: Cover.Look
    let ground: Color
    let problem: String?

    var body: some View {
        ZStack {
            look == .black ? Color.black : ground
            VStack(spacing: 32) {
                if look == .animation { HerAtRest(size: CGSize(width: 480, height: 216)) }
                if let words = problem ?? (look == .animation ? Cover.words : nil) {
                    Text(words).font(.system(size: 28, weight: .medium)).foregroundStyle(.white).multilineTextAlignment(.center).frame(maxWidth: 720)
                }
            }
        }
        .ignoresSafeArea()
    }
}
