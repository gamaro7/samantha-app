import AppKit
import SwiftUI

@MainActor
@Observable
final class Cue {
    var title = ""
    var detail = ""
}

@MainActor
enum CueWindow {
    private static var window: NSWindow?

    static func open(_ work: @escaping @MainActor (Cue) async -> Void) -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let cue = Cue()
        let window = NSWindow(contentViewController: NSHostingController(rootView: CueView(cue: cue)))
        (window.title, window.styleMask) = ("Echo test", [.titled, .closable])
        window.center()
        window.makeKeyAndOrderFront(nil)
        Self.window = window
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in exit(0) }
        app.activate()
        Task { await work(cue) }
        app.run()
        exit(0)
    }
}

private struct CueView: View {
    let cue: Cue

    var body: some View {
        VStack(spacing: 12) {
            Text(cue.title).font(.system(size: 34, weight: .semibold)).multilineTextAlignment(.center)
            Text(cue.detail).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(40)
        .frame(width: 560, height: 360)
    }
}
