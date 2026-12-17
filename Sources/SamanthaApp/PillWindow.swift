import AppKit
import SwiftUI

/// Keeps the pill at the bottom centre of the active display, above every app and without taking the keyboard.
@MainActor
final class PillWindow {
    /// High enough for the longest question with its buttons.
    private static let size = NSSize(width: 560, height: 460)
    private static let aboveBottom = 26.0

    private let model: AppModel
    private let panel: Panel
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

    /// Lets the first click on a button count, although the app isn't in front.
    private final class Host<Content: View>: NSHostingView<Content> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    init(_ model: AppModel) {
        self.model = model
        panel = Panel(
            contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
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
                // Time to fade out.
                try? await Task.sleep(for: .milliseconds(300))
                if !isShown { panel.orderOut(nil) }
            }
        }
        let isTyping = pill?.isTyping == true
        guard isTyping != panel.takesKeyboard else { return }
        panel.takesKeyboard = isTyping
        // A panel that stays in front but gives the keyboard back has to leave the screen for a moment.
        if isTyping { panel.makeKey() } else if panel.isKeyWindow { panel.orderOut(nil); if isShown { panel.orderFrontRegardless() } }
    }

    private func place() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let area = screen.visibleFrame
        panel.setFrame(
            NSRect(x: area.midX - Self.size.width / 2, y: area.minY + Self.aboveBottom - PillStage.margin, width: Self.size.width, height: Self.size.height),
            display: true)
    }
}

/// The clear space around the pill, in which it grows upwards.
private struct PillStage: View {
    /// Room for the shadow.
    static let margin = 24.0

    let model: AppModel
    @Environment(\.accessibilityReduceMotion) private var isStill

    var body: some View {
        VStack {
            Spacer(minLength: 0)
            if let pill = model.pill {
                PillView(pill: pill, profile: model.status.profile, level: { model.meter.level }, press: { model.press($0) }, type: { model.type($0) }, answer: { model.answer($0, to: $1) })
                    .transition(isStill ? AnyTransition.opacity : .opacity.combined(with: .scale(scale: 0.94, anchor: .bottom)))
            }
        }
        .padding(Self.margin)
        .frame(maxWidth: .infinity)
        .animation(isStill ? .easeOut(duration: 0.15) : .snappy(duration: 0.25), value: model.pill)
    }
}
