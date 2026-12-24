import AppKit
import SwiftUI

@MainActor
package final class PillWindow {
    fileprivate static let size = NSSize(width: 560, height: 460)
    static let gap = 10.0
    static let margin = 24.0

    let panel = Panel(floating: PillWindow.size)
    var stay = Duration.seconds(8)
    private let shown: Shown
    private let model: AppModel
    private let host: NSView
    private var whole = NSRect(origin: .zero, size: PillWindow.size)
    private var isShown = false, waits = false, showing: Pill?
    private var drawn: CGRect?, leaving: CGRect?
    private var settling: Task<Void, Never>?, leavingItself: Task<Void, Never>?, focusing: Task<Void, Never>?

    final class Panel: NSPanel {
        var takesKeyboard = false { didSet { early = [] } }
        private var early: [NSEvent] = []
        var takesClicks = false { didSet { ignoresMouseEvents = !takesClicks } }
        var lostKeyboard: () -> Void = {}
        override var canBecomeKey: Bool { takesKeyboard }
        override var ignoresMouseEvents: Bool {
            get { super.ignoresMouseEvents }
            set { super.ignoresMouseEvents = newValue || !takesClicks }
        }
        override func keyDown(with event: NSEvent) {
            if takesKeyboard { early.append(event) } else { super.keyDown(with: event) }
        }
        func focus(_ box: NSTextField) {
            guard makeFirstResponder(box) else { return }
            let typed = early
            early = []
            typed.forEach(sendEvent)
        }
        override func resignKey() {
            super.resignKey()
            lostKeyboard()
        }
    }

    private final class Host<Content: View>: NSHostingView<Content> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    package init(_ model: AppModel) {
        let shown = Shown()
        let host = Host(rootView: PillStage(model: model, shown: shown))
        (self.shown, self.host, self.model) = (shown, host, model)
        panel.animationBehavior = .none
        panel.title = "Samantha"
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: Self.size)
        panel.contentView = NSView()
        panel.contentView?.addSubview(host)
        panel.lostKeyboard = { [model] in if model.isTyping { model.type(nil) } }
        shown.drew = { [weak self] in self?.drew($0) }

        Task { [weak self] in
            await self?.iconIsPlaced()
            var last: Pill?
            follow {
                let now = model.floating
                guard now != last else { return }
                last = now
                self?.update(now)
            }
        }
        follow { model.forgetWhatIsOver() }
        follow { [weak self] in self?.place() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }
    }

    private func iconIsPlaced() async {
        guard model.preferences.values.isMenuBarOnly, let icon = model.iconFromRight else { return }
        for _ in 0..<40 where icon() == nil { try? await Task.sleep(for: .milliseconds(50)) }
    }

    package func update(_ pill: Pill?) {
        if pill != showing { leaveSoon(pill) }
        showing = pill
        shown.pill = pill
        waits = pill?.waitsForYou == true
        let wasShown = isShown
        isShown = pill != nil
        if isShown, !wasShown {
            place()
            panel.orderFrontRegardless()
        } else {
            fit()
        }
        if !isShown, wasShown {
            Task {
                try? await Task.sleep(for: .seconds(PillView.changeSeconds + 0.05))
                if !isShown { panel.orderOut(nil) }
            }
        }
        let isTyping = pill?.isTyping == true
        guard isTyping != panel.takesKeyboard else { return }
        panel.takesKeyboard = isTyping
        focusing?.cancel()
        if isTyping {
            panel.makeKey()
            focusing = Task { await focusTheBox() }
        } else if panel.isKeyWindow { panel.orderOut(nil); if isShown { panel.orderFrontRegardless() } }
    }

    private func focusTheBox() async {
        for _ in 0..<40 where !Task.isCancelled && panel.takesKeyboard {
            if panel.firstResponder is NSText { return }
            if let box = host.firstEditable { panel.focus(box) }
            try? await Task.sleep(for: .milliseconds(25))
        }
    }

    private func leaveSoon(_ pill: Pill?) {
        leavingItself?.cancel()
        guard model.preferences.values.isMenuBarOnly, let pill, pill.leavesByItself else { return }
        leavingItself = Task {
            try? await Task.sleep(for: stay)
            while !Task.isCancelled, panel.frame.contains(NSEvent.mouseLocation) { try? await Task.sleep(for: .seconds(1)) }
            if !Task.isCancelled { model.putAway(pill) }
        }
    }

    private func drew(_ rect: CGRect) {
        (leaving, drawn) = (drawn, rect)
        fit()
        settling?.cancel()
        settling = Task {
            try? await Task.sleep(for: .seconds(PillView.changeSeconds + 0.05))
            guard !Task.isCancelled else { return }
            leaving = nil
            fit()
        }
    }

    private func fit() {
        let area = waits ? [drawn, leaving].compactMap { $0 }.reduce(CGRect.null) { $0.union($1) } : .null
        let frame = area.isNull ? whole : NSRect(x: whole.minX + area.minX, y: whole.maxY - area.maxY, width: area.width, height: area.height)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        host.setFrameOrigin(NSPoint(x: whole.minX - panel.frame.minX, y: whole.minY - panel.frame.minY))
        panel.takesClicks = !area.isNull
    }

    private func place() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let notch = screen.frame.maxY - screen.safeAreaInsets.top, layout = model.preferences.values
        if layout.isMenuBarOnly {
            let icon = screen.frame.maxX - (model.iconFromRight?() ?? 0)
            whole = Self.frame(under: icon, in: screen.visibleFrame, below: notch)
            shown.hangsAt = icon - whole.minX - Self.margin
        } else {
            whole = Self.frame(at: layout.pillPlace, in: screen.visibleFrame, below: notch)
            shown.hangsAt = nil
        }
        fit()
    }

    static func frame(under icon: Double, in usable: NSRect, below notch: CGFloat) -> NSRect {
        var frame = frame(at: .topRight, in: usable, below: notch)
        frame.origin.x = max(usable.minX + gap - margin, min(icon - frame.width / 2, frame.minX))
        return frame
    }

    static func frame(at place: PillPlace, in usable: NSRect, below notch: CGFloat) -> NSRect {
        let inset = gap - margin
        let x = switch place.alignment.horizontal {
        case .leading: usable.minX + inset
        case .trailing: usable.maxX - inset - size.width
        default: usable.midX - size.width / 2
        }
        return NSRect(x: x, y: place.isTop ? min(usable.maxY, notch) - inset - size.height : usable.minY + inset, width: size.width, height: size.height)
    }
}

extension NSPanel {
    package convenience init(floating size: NSSize) {
        self.init(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        (isOpaque, backgroundColor, hasShadow) = (false, .clear, false)
        (hidesOnDeactivate, isReleasedWhenClosed, ignoresMouseEvents) = (false, false, true)
    }
}

@MainActor @Observable
private final class Shown {
    var pill: Pill?
    var hangsAt: Double?
    @ObservationIgnored var drew: (CGRect) -> Void = { _ in }
}

private struct PillStage: View {
    let model: AppModel
    let shown: Shown
    @Environment(\.accessibilityReduceMotion) private var isStill

    var body: some View {
        let layout = model.preferences.values
        ZStack {
            if let pill = shown.pill {
                PillView(
                    pill: pill, profile: model.status.profile, side: layout.pillPlace.alignment.horizontal, hangsAt: shown.hangsAt, level: { [meter = model.meter] in meter.level }, press: { model.press($0) }, type: { model.type($0) },
                    answer: { model.answer($0, to: $1) }, drew: { shown.drew($0) })
                    .transition(isStill ? .opacity : arrival(layout.pillPlace))
            }
        }
        .padding(PillWindow.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: shown.hangsAt == nil ? layout.pillPlace.alignment : .top)
        .environment(\.pillSize, shown.hangsAt == nil ? layout.pillSize : .small)
        .animation(isStill ? .easeOut(duration: 0.15) : shown.hangsAt == nil ? .smooth(duration: PillView.changeSeconds) : .spring(duration: PillView.changeSeconds, bounce: 0.25), value: shown.pill)
        .coordinateSpace(.named(PillView.stage))
    }

    private func arrival(_ place: PillPlace) -> AnyTransition {
        guard let hangsAt = shown.hangsAt else { return .opacity.combined(with: .scale(scale: 0.94, anchor: place.isTop ? .top : .bottom)) }
        let room = PillWindow.size.width - 2 * PillWindow.margin
        return .opacity.combined(with: .modifier(active: Drip(done: 0, from: hangsAt / room), identity: Drip(done: 1, from: hangsAt / room)))
    }
}

private struct Drip: ViewModifier {
    private static let start = (width: 0.06, height: 0.3, above: PillWindow.gap + MenuBarIcon.size.height / 2)
    let done: Double
    let from: Double

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: Self.start.width + (1 - Self.start.width) * done, y: Self.start.height + (1 - Self.start.height) * done, anchor: UnitPoint(x: from, y: 0))
            .offset(y: -Self.start.above * (1 - done))
    }
}

extension NSView {
    fileprivate var firstEditable: NSTextField? {
        if let field = self as? NSTextField, field.isEditable { return field }
        return subviews.lazy.compactMap(\.firstEditable).first
    }
}
