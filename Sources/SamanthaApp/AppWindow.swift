import AppKit
import SamanthaControl
import SwiftUI

@MainActor
package final class AppWindow: NSObject, NSWindowDelegate {
    private let title: String
    private let style: NSWindow.StyleMask
    private let content: () -> AnyView
    private var window: NSWindow?
    var closed: () -> Void = {}

    package init<Content: View>(_ title: String, style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable], content: @escaping () -> Content) {
        (self.title, self.style, self.content) = (title, style, { AnyView(content()) })
    }

    var isMade: Bool { window != nil }

    package func show() {
        if window == nil {
            let new = NSWindow(contentViewController: NSHostingController(rootView: content()))
            (new.title, new.styleMask, new.isReleasedWhenClosed) = (title, style, false)
            new.delegate = self
            new.center()
            window = new
        }
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        Task {
            await FrontApp.becomesSamantha {
                if window?.isVisible == true { NSApp.activate(ignoringOtherApps: true) }
            }
        }
    }

    package func close() { window?.close() }

    package func windowWillClose(_ notification: Notification) {
        let othersOpen = NSApp.windows.contains { $0 !== window && $0.isVisible && $0.styleMask.contains(.titled) && !$0.isSheet }
        if !othersOpen { NSApp.setActivationPolicy(.accessory) }
        closed()
    }
}
