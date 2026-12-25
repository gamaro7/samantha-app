import AppKit
import SamanthaCore
import SwiftUI
import Synchronization

@MainActor
package final class MenuBarItem: NSObject, NSMenuDelegate {
    private static let framesPerSecond = 30.0
    private static let headWidth = 300.0

    private let model: AppModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let moving = MovingIcon(frame: NSRect(origin: .zero, size: MenuBarIcon.size))
    private let menu = NSMenu()
    private var look = MenuBarIcon.Look(nil), pill: Pill?, inMenu: Pill?, lastFromRight: Double?
    private var accent = Accent("")
    private var isMoving = false
    private var updateLine: NSMenuItem?

    package init(_ model: AppModel) {
        self.model = model
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        if let button = item.button {
            button.imagePosition = .imageOnly
            moving.setFrameOrigin(NSPoint(x: (button.bounds.width - moving.frame.width) / 2, y: (button.bounds.height - moving.frame.height) / 2))
            button.addSubview(moving)
        }
        moving.changedLook = { [weak self] in self?.draw() }
        model.iconFromRight = { [weak self] in self?.findFromRight() }
        follow { [weak self] in self?.update() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
    }

    private var isStill: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func update() {
        let isAwake = model.status.state != .asleep, name = model.status.profile.name, isAlone = model.preferences.values.isMenuBarOnly
        pill = isAlone ? model.pill : nil
        accent = Accent(model.status.profile.accentColor)
        let hasPhone = model.remote.visitor != nil, updates = model.updates
        look = MenuBarIcon.Look(pill, isAwake: isAwake, isMuted: model.isMuted, hasPhone: hasPhone, updated: updates.state.fraction, at: .now)
        let title = (isAlone ? "\(model.doing), \(model.microphone)" : "\(name), \(model.microphone)") + (hasPhone ? ", device connected" : "") + (updates.state.fraction == nil ? "" : ", updating")
        item.button?.setAccessibilityLabel(title)
        item.button?.toolTip = title
        if let line = updates.state.menuLine(name), line.act == nil { updateLine?.title = line.words }
        if let inMenu, inMenu.question != nil, pill?.question == nil || pill?.number != inMenu.number { menu.cancelTracking() }
        let isSettled = pill.map(model.isPutAway) ?? false, rate = isStill || isSettled ? 1 : Self.framesPerSecond
        isMoving = look.moves && !isSettled && (!isStill || pill?.question != nil)
        draw(rate)
    }

    private func draw(_ rate: Double? = nil) {
        guard let button = item.button else { return }
        guard isMoving else {
            moving.brush.move(nil)
            button.image = MenuBarIcon.image(look, accent)
            return
        }
        if button.image !== MenuBarIcon.room { button.image = MenuBarIcon.room }
        let isDark = button.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua, scale = button.window.map { Double($0.backingScaleFactor) } ?? 2
        moving.brush.move(at: rate) { [look, accent, isStill, meter = model.meter, asking = pill.flatMap { $0.question == nil ? nil : $0 }] in
            var look = look
            if let asking { look.count = asking.timeLeft(at: .now) }
            return MenuBarIcon.bitmap(look, accent, isDark: isDark, at: isStill ? nil : LineThread.seconds(at: CACurrentMediaTime()), level: meter.level, scale: scale)
        }
    }

    private func findFromRight() -> Double? {
        guard let button = item.button, let window = button.window, window.occlusionState.contains(.visible), let screen = window.screen else { return lastFromRight }
        let middle = Double(window.convertToScreen(button.convert(button.bounds, to: nil)).midX)
        let notch = screen.auxiliaryTopLeftArea.flatMap { left in screen.auxiliaryTopRightArea.map { Double(left.maxX)...Double(max(left.maxX, $0.minX)) } }
        lastFromRight = Self.fromRight(middle, of: screen.frame, notch: notch) ?? lastFromRight
        return lastFromRight
    }

    static func fromRight(_ middle: Double, of screen: NSRect, notch: ClosedRange<Double>?) -> Double? {
        screen.minX < middle && middle < screen.maxX && notch?.contains(middle) != true ? screen.maxX - middle : nil
    }

    package func menuWillOpen(_ menu: NSMenu) { model.isMenuOpen = true }

    package func menuDidClose(_ menu: NSMenu) {
        if let inMenu, inMenu.leavesByItself { model.putAway(inMenu) }
        inMenu = nil
        model.isMenuOpen = false
    }

    private func head(of menu: NSMenu) -> NSMenuItem? {
        guard let pill, let head = MenuHead(pill: pill, accentHex: model.status.profile.accentColor, press: { [model, menu] in
            menu.cancelTracking()
            model.press($0)
        }, answer: { [model, menu] in
            menu.cancelTracking()
            model.answer($0, to: $1)
        }) else { return nil }
        inMenu = pill
        let host = NSHostingView(rootView: head.frame(width: Self.headWidth, alignment: .leading))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let top = NSMenuItem()
        top.view = host
        return top
    }

    package func menuNeedsUpdate(_ menu: NSMenu) {
        fill(menu, isSetUp: SetupWindow.isDone, isAwake: model.status.state != .asleep, isReady: model.isReady)
    }

    func fill(_ menu: NSMenu, isSetUp: Bool, isAwake: Bool, isReady: Bool) {
        let model = model, character = MenuAction("Character") {}, profiles = NSMenu()
        profiles.autoenablesItems = false
        profiles.items = model.profiles.map { profile in
            let choice = MenuAction(profile.name) { model.use(profile.id) }
            choice.state = profile.id == model.status.profile.id ? .on : .off
            return choice
        }
        character.submenu = profiles
        updateLine = model.updates.state.menuLine(model.status.profile.name).map { line in MenuAction(line.words, line.act.map { act in { model.updates.press(act) } }) }
        let help = if model.problem?.stopsHer == true {
            MenuAction("Try again") { model.press(.retry) }
        } else if let missing = model.missing {
            MenuAction("Allow \(missing.name)…") { missing.ask() }
        } else {
            MenuAction(model.microphone)
        }
        let groups: [[NSMenuItem?]] = [
            [head(of: menu)],
            [isSetUp ? nil : MenuAction("Finish setting up…") { model.openSetup() }],
            [MenuAction(model.doing), help],
            [MenuAction("Type a request…", key: "t", isReady ? { model.shortcut(.type) } : nil), character],
            [
                MenuAction(model.isMuted ? "Unmute" : "Mute", key: "m") { model.setMuted(!model.isMuted) },
                isAwake ? MenuAction("Go to sleep") { model.sleep(because: .menu) } : nil,
                MenuAction("Activate cover", key: "k", isReady ? { model.choose(.cover) } : nil),
                MenuAction("Activate lock", key: "l", isReady ? { model.choose(.lock) } : nil),
            ],
            [
                MenuAction("History…", key: "y") { model.openHistory(.conversations) },
                MenuAction("Settings…", key: ",") { model.openSettings(nil) },
                MenuAction("Help") { model.openSettings(.help) },
                updateLine,
            ],
            [MenuAction("Quit", key: "q") { NSApp.terminate(nil) }],
        ]
        menu.items = Array(groups.map { $0.compactMap(\.self) }.filter { !$0.isEmpty }.map { [.separator()] + $0 }.joined().dropFirst())
    }
}

final class MenuAction: NSMenuItem {
    private let act: (() -> Void)?

    init(_ title: String, key: String = "", _ act: (() -> Void)? = nil) {
        self.act = act
        super.init(title: title, action: #selector(run), keyEquivalent: key)
        target = self
        isEnabled = act != nil
    }

    required init(coder: NSCoder) { fatalError("Menus are made in code") }

    @objc private func run() { act?() }
}

final class IconBrush: @unchecked Sendable {
    let layer = CALayer()
    private let wanted = Mutex(Wanted())
    private var timer: Timer?

    private struct Wanted { var picture: (@Sendable () -> CGImage?)? }

    @MainActor func move(at rate: Double? = nil, _ picture: (@Sendable () -> CGImage?)?) {
        wanted.withLock { $0.picture = picture }
        draw()
        let moves = picture != nil
        LineThread.run { [self] in turn(moves, rate) }
    }

    private func turn(_ moves: Bool, _ rate: Double?) {
        if !moves || rate != nil && timer?.timeInterval != rate.map({ 1 / $0 }) {
            timer?.invalidate()
            timer = nil
        }
        draw()
        guard moves, timer == nil, let rate else { return }
        let new = Timer(timeInterval: 1 / rate, repeats: true) { [weak self] _ in self?.draw() }
        RunLoop.current.add(new, forMode: .common)
        timer = new
    }

    func draw() {
        let picture = wanted.withLock { $0 }.picture?()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contents = picture
        CATransaction.commit()
        CATransaction.flush()
    }
}

private final class MovingIcon: NSView {
    let brush = IconBrush()
    var changedLook: () -> Void = {}

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        autoresizingMask = [.minXMargin, .maxXMargin, .minYMargin, .maxYMargin]
    }

    required init?(coder: NSCoder) { fatalError("Views are made in code") }

    override func makeBackingLayer() -> CALayer { brush.layer }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        changedLook()
    }
}

struct MenuHead: View {
    private static let inset = 16.0

    let pill: Pill
    let accentHex: String
    let press: (Pill.Button) -> Void
    let answer: (Bool, Int) -> Void

    init?(pill: Pill, accentHex: String, press: @escaping (Pill.Button) -> Void = { _ in }, answer: @escaping (Bool, Int) -> Void = { _, _ in }) {
        guard pill.form != .thinking, !pill.text.isEmpty else { return nil }
        (self.pill, self.accentHex, self.press, self.answer) = (pill, accentHex, press, answer)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(pill.text.text).fontWeight(pill.waitsForYou ? .semibold : .regular)
                if let detail = pill.detail { Text(detail).font(.system(size: 12)).foregroundStyle(.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Self.inset)
            if let question = pill.question {
                QuestionView(pill: pill, question: question, accent: Color(profile: accentHex), answer: { answer($0, pill.number) }).padding(.horizontal, Self.inset - 10)
            } else if let button = pill.button {
                Button(button.rawValue) { if !Pill.isPressedByHer { press(button) } }.buttonStyle(PillButton()).padding(.horizontal, Self.inset)
            }
        }
        .font(.system(size: 13))
        .padding(.vertical, 6)
        .environment(\.pillSize, .small)
    }
}
