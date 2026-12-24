import AppKit

@MainActor public enum OwnWindow {
    private static let launched: Void = {
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
    }()

    public static func launch() { launched }

    public static func open(_ view: NSView) -> NSWindow {
        launch()
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: view.frame.size), styleMask: .borderless, backing: .buffered, defer: false)
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        (window.isReleasedWhenClosed, window.animationBehavior, window.contentView) = (false, .none, view)
        window.orderFrontRegardless()
        return window
    }
}
