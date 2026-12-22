import AppKit
import SamanthaControl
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
            case .notHeld: "Samantha couldn’t hold this Mac’s keyboard and trackpad under the cover."
            case .notAllowed: "Samantha needs Accessibility on this Mac before she can work for your phone."
            }
        }
    }

    private var windows: [NSWindow] = [], screens: [String] = []
    private var watchdog: Process?, toWatchdog: FileHandle?, beat: Task<Void, Never>?, awake: (any NSObjectProtocol)?

    private(set) var isUp = false
    package var guardEnded: () -> Void = {}

    package init() {}

    package static func ground(_ accent: String) -> [Double] {
        let shade = Accent(accent)
        return [shade.red, shade.green, shade.blue].map { $0 * 0.55 }
    }

    var hasNewScreens: Bool { isUp && Self.layout != screens }

    private static var layout: [String] { NSScreen.screens.map { "\($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] ?? 0) \($0.frame)" } }

    package func raise(_ look: Look, accent: String) throws {
        guard !isUp else { return }
        try startGuard()
        isUp = true
        awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleDisplaySleepDisabled], reason: "A phone uses this Mac")
        fit(look, accent: accent)
    }

    func fit(_ look: Look, accent: String) {
        let before = windows
        screens = Self.layout
        windows = NSScreen.screens.map { screen in
            let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            (window.isOpaque, window.hasShadow, window.ignoresMouseEvents, window.backgroundColor) = (true, false, true, .black)
            window.setFrame(screen.frame, display: true)
            return window
        }
        wear(look, accent: accent)
        windows.forEach { $0.orderFrontRegardless() }
        before.forEach { $0.close() }
    }

    func wear(_ look: Look, accent: String) {
        let ground = Self.ground(accent)
        for window in windows { window.contentView = NSHostingView(rootView: CoverView(look: look, ground: Color(.sRGB, red: ground[0], green: ground[1], blue: ground[2]))) }
    }

    package func lower() {
        windows.forEach { $0.close() }
        (windows, isUp) = ([], false)
        awake.map(ProcessInfo.processInfo.endActivity)
        awake = nil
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
    private static let ribbon = Ribbon.Look(thin: 3.1, thick: 10.4, glow: 160.0 / 185)

    var body: some View {
        ZStack {
            look == .black ? Color.black : ground
            if look == .animation {
                VStack(spacing: 32) {
                    RibbonView(pace: 0.5, look: Self.ribbon, ink: .white, ground: ground).frame(width: 480 + 2 * Ribbon.reach(Self.ribbon), height: 216)
                    Text("Working from your phone").font(.system(size: 28, weight: .medium)).foregroundStyle(.white)
                }
            }
        }
        .ignoresSafeArea()
    }
}
