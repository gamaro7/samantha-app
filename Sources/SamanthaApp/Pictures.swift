import SamanthaBrain
import SamanthaControl
import SamanthaCore
import SamanthaSession
import SamanthaSpeech
import SamanthaUpdate
import SwiftUI

@MainActor
package enum Pictures {
    package static func pills(_ profile: Profile, _ scheme: ColorScheme) -> NSImage? {
        let pills: [Pill] = [
            Pill(hearing: LiveText()),
            Pill(hearing: LiveText(settled: ["Search", "for", "trains", "to", "Florence"], changing: ["on", "fri"])),
            Pill(hearing: LiveText(final: "I would like to know whether there is any direct train from Rome to Florence on Friday morning, and if not, what the fastest way is to get there before noon")),
            Pill(.thinking, "Thinking"),
            Pill(.speaking, "You have two meetings left, Theodore. Nothing scary."),
            Pill(.muted, "Microphone off", button: .unmute),
            Pill(.problem, "No internet. Instant commands still work.", button: .dismiss),
            Pill(.acting, "Downloading my ears and voice", detail: "212 of 920 MB, once only", fraction: 0.23),
            AppModel.Problem.notAllowed(.microphone).pill,
            Pill(asking: Question("Send this to Amy in Messages?", detail: "Running ten minutes late. Start without me.", yes: "Send", no: "Don’t send")),
            Pill(asking: Question("Delete “Budget 2025.xlsx”?", yes: "Delete", no: "Keep it", needsHand: true)),
            Pill(.acting, "Typing in Search"),
            Pill(.paused, "Paused. Say “continue”"),
            Pill(Session.limitReached),
            Pill(Session.Notice("Your AI didn’t accept the key.", .changeKey)),
            Pill(asking: Question(
                "Send this in Grok Build?", detail: (1...14).map { "\($0). Fix the failing test in part \($0) and explain what was wrong with it." }.joined(separator: "\n"),
                yes: "Send", no: "Don’t send")),
            .typing,
        ]
        let icons = [MenuBarIcon.Look(nil), MenuBarIcon.Look(nil, isFilled: true), MenuBarIcon.Look(.muted), MenuBarIcon.Look(nil, count: 0.41)]
            + pills.map { MenuBarIcon.Look($0, isAwake: $0.form != .muted, isMuted: false, at: .now) }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        let sheet = VStack(spacing: 14) {
            HStack(spacing: 12) {
                ForEach(icons.indices, id: \.self) { Image(nsImage: MenuBarIcon.image(icons[$0], Accent(profile.accentColor))) }
            }
            ForEach(pills.indices, id: \.self) { PillView(pill: pills[$0], profile: profile) }
        }
        .padding(24)
        .frame(width: 560)
        .background(scheme == .dark ? Color(white: 0.22) : Color(white: 0.8))
        .environment(\.colorScheme, scheme)
        .environment(\.isGlassAvailable, false)
        .environment(\.holdsStill, true)
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2
        return renderer.nsImage
    }

    package static func windows(_ store: ProfileStore, _ scheme: ColorScheme) -> [(name: String, image: NSImage)] {
        let model = AppModel(store)
        let problem = AISettings.describe(BrainError.keyRejected)
        let busy = AISettings(picture: Connection(.deepSeek), connected: [.deepSeek], draft: Connection(.openAI), problem: problem)

        var pictures = SettingsPane.allCases.filter { $0 != .learned }.map { pane in
            let place = SettingsWindow.Place()
            place.pane = pane
            return ("settings-\(pane.rawValue.lowercased())", draw(SettingsView(model: model, place: place), scheme))
        }
        pictures.append(("settings-ai-busy", draw(AIPane(ai: busy, spent: Spent()).frame(width: 540, height: 620), scheme)))
        let local = AISettings(picture: Connection(.deepSeek), connected: [.deepSeek], draft: Connection(.local), problem: nil, localModels: ["qwen3.5:9b", "gemma4:e4b"])
        pictures.append(("settings-ai-local", draw(AIPane(ai: local, spent: Spent()).frame(width: 540, height: 720), scheme)))
        pictures.append(("editor", draw(ProfileEditor(model: model, original: store.profiles[0]), scheme)))
        pictures.append(("editor-new", draw(ProfileEditor(model: model, original: store.copy(of: store.profiles[1]), isNew: true, wakePhrase: "Hey Friday"), scheme)))
        pictures.append(("settings-updates", draw(updates(store.profiles[0].name).frame(width: 540, height: 860), scheme)))
        let today = Calendar.current.startOfDay(for: .now)
        func at(_ hour: Int, _ minute: Int, daysAgo: Int = 0) -> Date { today.addingTimeInterval(Double(((hour - daysAgo * 24) * 60 + minute) * 60)) }
        let days = [
            History.Day(date: today, moments: [
                Moment(.reply, "Done. Amy has it.", by: "Jarvis", at: at(9, 42)),
                Moment(.did, "Sent a message in Messages", by: "Jarvis", at: at(9, 42)),
                Moment(.question, "Send the message to Amy in Messages?", detail: "Yes", by: "Jarvis", at: at(9, 41)),
                Moment(.you, "Tell Amy I’m running ten minutes late", at: at(9, 41)),
                Moment(.did, "Opened Safari", at: at(9, 12)),
            ]),
            History.Day(date: today.addingTimeInterval(-86_400), moments: [
                Moment(.reply, "The shop is closed until eight, so I couldn’t order it.", by: "Samantha", at: at(18, 5, daysAgo: 1)),
                Moment(.failed, "Pressed Order", detail: "The shop is closed until eight.", by: "Samantha", at: at(18, 5, daysAgo: 1)),
                Moment(.you, "Order my usual coffee", detail: "Typed", at: at(18, 4, daysAgo: 1)),
            ]),
        ]
        let notes = [
            MemoryNote(from: at(14, 0, daysAgo: 6), to: at(14, 5, daysAgo: 6), text: "The user’s sister Amy lands at six on Friday. Added a reminder to leave at five."),
            MemoryNote(from: at(18, 4, daysAgo: 1), to: at(18, 5, daysAgo: 1), text: "The user’s usual coffee is a flat white with oat milk. The order failed because the shop was closed until eight."),
        ]
        let lessons = [
            Lesson(when: "text Amy", how: "use WhatsApp", isTaught: true, at: at(9, 40)),
            Lesson(when: "my list", how: "the Shopping note in Notes", isTaught: true, at: at(20, 10, daysAgo: 3)),
            Lesson(when: "Turn on dark mode", how: "Opened System Settings, Pressed Appearance in System Settings, Pressed Dark in System Settings", isTaught: false, at: at(19, 45, daysAgo: 1)),
        ]
        let troubles = [History.Trouble(at: at(18, 5, daysAgo: 1), said: "Order my usual coffee", step: "Pressed Order in Coffee Shop", problem: "The shop is closed until eight.")]
        let learned = LearnedPane(model: model, preferences: model.preferences, lessons: lessons, troubles: troubles)
        pictures.append(("settings-learned", draw(learned.frame(width: 550, height: 520), scheme)))
        for tab in HistoryTab.allCases {
            let place = HistoryWindow.Place()
            place.tab = tab
            pictures.append(("history-\(tab.rawValue.lowercased())", draw(HistoryView(model: model, place: place, days: days, notes: notes).frame(width: 640, height: 560), scheme)))
        }
        let bytes = { (folders: [ModelFolder]) in folders.flatMap(\.files).reduce(0) { $0 + $1.bytes } }
        let total = bytes(ModelStore.folders), hearing = bytes(ModelStore.folders.filter { ModelStore.hearing.contains($0.name) })
        for step in 0..<6 {
            let place = SetupWindow.Place()
            place.step = step
            model.download = step == 2 ? .init(done: hearing + (total - hearing) / 3, total: total, hearing: hearing) : nil
            pictures.append(("setup-\(step + 1)", draw(SetupView(model: model, place: place), scheme)))
        }
        return pictures
    }

    private static func updates(_ name: String) -> some View {
        let new = Release(version: "1.9.0", page: URL(string: "https://github.com")!, image: nil)
        let states: [Updates.State] = [
            .newer(new, byHand: nil), .downloading(new, 12_000_000, of: 30_000_000), .checking(new), .waiting(new), .failed(new, .stopped), .failed(new, .didNotStart("1.9.0", back: "1.8.3")),
            .failed(new, .notHers), .newer(new, byHand: .builtHere), .newer(new, byHand: .readOnlyPlace),
        ]
        return Form { ForEach(states.indices, id: \.self) { index in Section { VersionRow(updates: Updates(states[index]), name: name) } } }.formStyle(.grouped)
    }

    package static func marks(_ profile: Profile, _ scheme: ColorScheme) -> NSImage? {
        let marks: [Computer.Mark] = [
            .number(7, CGRect(x: 30, y: 30, width: 90, height: 26)), .target(CGRect(x: 180, y: 30, width: 110, height: 30)),
            .circle(CGPoint(x: 400, y: 80), radius: 40),
            .arrow(CGPoint(x: 250, y: 200), CGPoint(x: 380, y: 130)),
        ]
        let size = CGSize(width: 520, height: 240)
        let renderer = ImageRenderer(
            content: MarksView(marks: marks, area: CGRect(origin: .zero, size: size), profile: profile).frame(width: size.width, height: size.height)
                .background(scheme == .dark ? Color(white: 0.15) : Color(white: 0.95)).environment(\.colorScheme, scheme))
        renderer.scale = 2
        return renderer.nsImage
    }

    package static func faces(_ profile: Profile) -> [(name: String, picture: Data?)] {
        let shown: [(String, Pill?, CGFloat?, Bool)] = [
            ("waiting", nil, nil, false), ("listening", Pill(hearing: LiveText(settled: ["What’s", "on"], changing: ["tomorrow?"])), nil, false), ("speaking", Pill(.speaking, "Two meetings, then dinner with Amy at half past seven"), nil, false),
            ("asking", Pill(asking: Question("Send this to Amy in Messages?", yes: "Send", no: "Don’t send")), nil, false), ("strip", Pill(.acting, "Opening your calendar"), 90, false), ("black", nil, nil, true),
        ]
        return shown.map { name, pill, strip, isBlack in
            let scene = FaceScene()
            (scene.strip, scene.isBlack, scene.ground) = (strip, isBlack, Color(nsColor: Backdrop.color(profile.accentColor)))
            return (name, png(FaceView(scene, pill: { pill }).frame(width: 1_728, height: 1_117).background(scene.ground), scale: 1))
        }
    }

    package static func places(_ profile: Profile) -> Data? {
        let glass = Color.white.opacity(0.35)
        let screen = VStack(spacing: 10) {
            glass.frame(height: 26)
            ZStack {
                ForEach(PillPlace.allCases, id: \.self) { place in
                    PillView(pill: Pill(.speaking, "I’ll be here"), profile: profile).fixedSize().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: place.alignment)
                }
            }
            .padding(.horizontal, 10)
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(glass).frame(width: 420, height: 52).padding(.bottom, 6)
        }
        .frame(width: 860, height: 480)
        return onCoral(screen)
    }

    package static func menuBarOnly(_ profile: Profile) -> Data? {
        let glass = Color.white.opacity(0.35), problem = Pill(Session.notice(for: URLError(.notConnectedToInternet))), middle = 128.0
        func icon(_ look: MenuBarIcon.Look, _ scale: Double) -> some View { MovingLook(look: look, accent: profile.accentColor, isStill: true, scale: scale) }
        let forms: [[Band.Form]] = [[.listening, .thinking, .acting, .speaking], [.needsYou, .paused, .muted, .problem]]
        let screen = VStack(spacing: PillWindow.gap) {
            glass.frame(height: 26)
                .overlay(alignment: .trailing) { icon(MenuBarIcon.Look(problem, isAwake: true, isMuted: false, at: .now), 1).padding(.trailing, middle - MenuBarIcon.size.width / 2) }
                .overlay(alignment: .trailing) { Text("14:20").font(.system(size: 13, weight: .medium)).padding(.trailing, 16) }
            PillView(pill: problem, profile: profile, side: .trailing).environment(\.pillSize, .small).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, PillWindow.gap)
            VStack(spacing: 20) {
                ForEach(forms, id: \.self) { row in
                    HStack(spacing: 20) {
                        ForEach(row, id: \.self) { form in
                            VStack(spacing: 6) {
                                icon(MenuBarIcon.Look(form, isFilled: form != .muted), 3.4)
                                Text(form.name).font(.system(size: 14, weight: .medium))
                            }
                            .frame(width: 150, height: 128)
                            .background(.white.opacity(0.82), in: .rect(cornerRadius: 20))
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(width: 860, height: 460)
        return onCoral(screen)
    }

    private static func onCoral(_ scene: some View) -> Data? {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return png(
            scene.background(Canvas { context, size in
                let area = CGRect(origin: .zero, size: size)
                Her.ground(context, Path(area), area)
            })
            .clipShape(shape).environment(\.colorScheme, .light).environment(\.isGlassAvailable, false), scale: 2)
    }

    package static func png(_ view: some View, scale: Double) -> Data? {
        let renderer = ImageRenderer(content: view.environment(\.holdsStill, true))
        renderer.scale = scale
        guard let image = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }

    private static func draw(_ view: some View, _ scheme: ColorScheme) -> NSImage {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, scheme).environment(\.holdsStill, true))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: .now + 0.3)
        let drawn = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: drawn)
        let image = NSImage(size: host.bounds.size)
        image.addRepresentation(drawn)
        return image
    }
}
