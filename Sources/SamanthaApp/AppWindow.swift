import AppKit
import SamanthaControl
import SwiftUI

extension EnvironmentValues {
    @Entry package var isOnScreen = true
}

@MainActor @Observable
private final class Sight {
    var isOnScreen = false
}

private struct Seen: View {
    let content: AnyView, sight: Sight
    var body: some View { content.environment(\.isOnScreen, sight.isOnScreen) }
}

@MainActor
package final class AppWindow: NSObject, NSWindowDelegate {
    private let title: String
    private let style: NSWindow.StyleMask
    private let content: () -> AnyView
    private var window: NSWindow?
    private let sight = Sight()
    private static let dockKeepsIconsUnder = Duration.seconds(1)
    private static var inDockSince = ContinuousClock.now
    var closed: () -> Void = {}

    package init<Content: View>(_ title: String, style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable], content: @escaping () -> Content) {
        (self.title, self.style, self.content) = (title, style, { AnyView(content()) })
    }

    var isMade: Bool { window != nil }

    func make() {
        guard window == nil else { return }
        let new = NSWindow(contentViewController: NSHostingController(rootView: Seen(content: content(), sight: sight)))
        (new.title, new.styleMask, new.isReleasedWhenClosed) = (title, style, false)
        new.delegate = self
        new.center()
        new.layoutIfNeeded()
        window = new
    }

    package func show() {
        make()
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
            Self.inDockSince = .now
        }
        window?.makeKeyAndOrderFront(nil)
        Task {
            await FrontApp.becomesSamantha {
                if window?.isVisible == true { NSApp.activate(ignoringOtherApps: true) }
            }
        }
    }

    package func close() { window?.close() }

    package func windowDidChangeOcclusionState(_ notification: Notification) { sight.isOnScreen = window?.occlusionState.contains(.visible) == true }

    package func windowWillClose(_ notification: Notification) {
        closed()
        Task {
            try? await Task.sleep(until: Self.inDockSince + Self.dockKeepsIconsUnder)
            let isOneOpen = NSApp.windows.contains { $0.isVisible && $0.styleMask.contains(.titled) && !$0.isSheet }
            if !isOneOpen { NSApp.setActivationPolicy(.accessory) }
        }
    }
}
