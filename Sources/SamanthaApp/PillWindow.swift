import AppKit
import SwiftUI

@MainActor
final class PillWindow {
    private static let size = NSSize(width: 560, height: 460)
    static let belowMenuBar = 26.0
    static let margin = 24.0

    private let panel = Panel(floating: PillWindow.size)
    private var isShown = false

    private final class Panel: NSPanel {
        var takesKeyboard = false
        var lostKeyboard: () -> Void = {}
        override var canBecomeKey: Bool { takesKeyboard }
        override func resignKey() {
            super.resignKey()
            lostKeyboard()
        }
    }

    private final class Host<Content: View>: NSHostingView<Content> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    init(_ model: AppModel) {
        panel.animationBehavior = .none
        panel.title = "Samantha"
        let host = Host(rootView: PillStage(model: model))
        host.sizingOptions = []
        panel.contentView = host
        panel.lostKeyboard = { [model] in if model.isTyping { model.type(nil) } }

        follow { [weak self] in self?.update(model.pill) }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }
    }

    private func update(_ pill: Pill?) {
        let wasShown = isShown
        isShown = pill != nil
        if isShown, !wasShown {
            place()
            panel.orderFrontRegardless()
        } else if !isShown, wasShown {
            Task {
                try? await Task.sleep(for: .milliseconds(300))
                if !isShown { panel.orderOut(nil) }
            }
        }
        let isTyping = pill?.isTyping == true
        guard isTyping != panel.takesKeyboard else { return }
        panel.takesKeyboard = isTyping
        if isTyping { panel.makeKey() } else if panel.isKeyWindow { panel.orderOut(nil); if isShown { panel.orderFrontRegardless() } }
    }

    private func place() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        panel.setFrame(Self.frame(in: screen.visibleFrame, below: screen.frame.maxY - screen.safeAreaInsets.top), display: true)
    }

    static func frame(in usable: NSRect, below notch: CGFloat) -> NSRect {
        let top = min(usable.maxY, notch) - belowMenuBar + margin
        return NSRect(x: usable.midX - size.width / 2, y: top - size.height, width: size.width, height: size.height)
    }
}

extension NSPanel {
    convenience init(floating size: NSSize) {
        self.init(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        (isOpaque, backgroundColor, hasShadow) = (false, .clear, false)
        (hidesOnDeactivate, isReleasedWhenClosed) = (false, false)
    }
}

private struct PillStage: View {
    let model: AppModel
    @Environment(\.accessibilityReduceMotion) private var isStill

    var body: some View {
        VStack {
            if let pill = model.pill {
                PillView(pill: pill, profile: model.status.profile, level: { model.meter.level }, press: { model.press($0) }, type: { model.type($0) }, answer: { model.answer($0, to: $1) })
                    .transition(isStill ? AnyTransition.opacity : .opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
            }
            Spacer(minLength: 0)
        }
        .padding(PillWindow.margin)
        .frame(maxWidth: .infinity)
        .animation(isStill ? .easeOut(duration: 0.15) : .snappy(duration: 0.25), value: model.pill)
    }
}
