import AppKit
import SamanthaCore
import SwiftUI

@MainActor
package final class Cover {
    package enum Look: String, Codable, CaseIterable { case animation = "Her animation", black = "Black" }

    enum Failure: LocalizedError {
        case noGuard(String), notHeld, notAllowed

        var errorDescription: String? {
            switch self {
            case .noGuard(let why): "The program that locks this Mac if Samantha stops couldn’t start: \(why)."
            case .notHeld: "Samantha couldn’t hold this Mac’s keyboard and trackpad."
            case .notAllowed: "Samantha needs Accessibility on this Mac before she can work for you."
            }
        }
    }

    static let keepsAppsDrawing = 0.9999

    private(set) var windows: [NSWindow] = []
    private var watchdog: Process?, toWatchdog: FileHandle?, beat: Task<Void, Never>?
    private let awake = KeepAwake("A device uses this Mac")

    private(set) var isUp = false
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
        let before = windows
        windows = look.map { look in NSScreen.screens.map { Self.window(over: $0, look, accent: accent) } } ?? []
        windows.forEach { $0.orderFrontRegardless() }
        before.forEach { $0.close() }
    }

    func wear(_ look: Look?, accent: String) {
        guard isUp else { return }
        guard let look, !windows.isEmpty else { return fit(look, accent: accent) }
        windows.forEach { Self.dress($0, look, accent: accent) }
    }

    static func window(over screen: NSScreen, _ look: Look, accent: String) -> NSWindow {
        let window = NSPanel(over: screen, .black)
        window.alphaValue = keepsAppsDrawing
        dress(window, look, accent: accent)
        return window
    }

    private static func dress(_ window: NSWindow, _ look: Look, accent: String) {
        window.contentView = NSHostingView(rootView: CoverView(look: look, ground: Color(nsColor: Backdrop.color(accent))))
    }

    package func lower() {
        windows.forEach { $0.close() }
        (windows, isUp) = ([], false)
        awake.isOn = false
        beat?.cancel()
        watchdog?.terminationHandler = nil
        try? toWatchdog?.write(contentsOf: Data("d".utf8))
        try? toWatchdog?.close()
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
                try? writing.write(contentsOf: Data("b".utf8))
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

private struct CoverView: View {
    let look: Cover.Look
    let ground: Color

    var body: some View {
        ZStack {
            look == .black ? Color.black : ground
            if look == .animation {
                VStack(spacing: 32) {
                    HerAtRest(size: CGSize(width: 480, height: 216))
                    Text("Working from another device").font(.system(size: 28, weight: .medium)).foregroundStyle(.white)
                }
            }
        }
        .ignoresSafeArea()
    }
}
