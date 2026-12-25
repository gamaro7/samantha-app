import SamanthaCore
import Testing
@testable import SamanthaTesting

private let request = UserRequest("Tell Amy hi on WhatsApp and add bread to my shopping list")

private func number(_ mac: SimulatedMac, _ label: String) async throws -> Int { try #require(await mac.number(label)) }

@discardableResult
private func run(_ mac: SimulatedMac, _ action: Action) async -> ActionOutcome {
    let outcome = await mac.perform(action, for: request)
    if case .question(_, let go) = outcome { return await go() }
    return outcome
}

private func problem(_ mac: SimulatedMac, _ action: Action) async -> Problem? { if case .problem(let text, let hint) = await run(mac, action) { Problem(text, hint: hint) } else { nil } }

@Suite struct SimulatedMacTests {
    @Test func enterSendsLikeReturn() async throws {
        let mac = SimulatedMac()
        await run(mac, .open("WhatsApp"))
        await run(mac, .press(control: try await number(mac, "Amy")))
        await run(mac, .type(control: try await number(mac, "Type a message"), text: "hi"))
        let pressed = await run(mac, .key(KeyCombo([], "enter")))
        #expect(await mac.world.sent == [SimulatedMac.Sent(app: "WhatsApp", to: "Amy", text: "hi")])
        guard case .text(ActionOutcome.messageWent) = pressed else { Issue.record("Return didn't say that the message went"); return }
        guard case .text(ActionOutcome.messageWent) = await run(mac, .write(app: "WhatsApp", text: "bye", send: true)) else { Issue.record("Writing didn't say that the message went"); return }
        guard case .done = await run(mac, .write(app: "WhatsApp", text: "later", send: false)) else { Issue.record("Nothing was sent"); return }
    }

    @Test func findGivesTheNumbersOfSeveralControls() async throws {
        let mac = SimulatedMac()
        await run(mac, .open("WhatsApp"))
        await run(mac, .press(control: try await number(mac, "Amy")))
        let (box, amy) = (try await number(mac, "Type a message"), try await number(mac, "Amy"))
        guard case .text(let found) = await run(mac, .find("message, amy, zorp")) else {
            Issue.record("find gave no text")
            return
        }
        let lines = found.split(separator: "\n").map(String.init)
        #expect(lines.contains { $0.hasPrefix("#\(box) text area \"Type a message\"") } && lines.contains { $0.hasPrefix("#\(amy) row \"Amy\"") })
        #expect(lines.last == "Nothing in this window matches “zorp”.")
    }

    @Test func theCoverComesUpWhenAskedForAndElseAfterAYes() async {
        let asked = SimulatedMac(), hinted = SimulatedMac()
        guard case .done = await asked.perform(Action.cover, for: UserRequest("Cover the screen")) else { Issue.record("It asked"); return }
        guard case .question(_, let go) = await hinted.perform(Action.cover, for: UserRequest("I need to leave")) else { Issue.record("It didn't ask"); return }
        let covered = await (asked.world.isCovered, hinted.world.isCovered)
        #expect(covered == (true, false))
        _ = await go()
        #expect(await hinted.world.isCovered)
    }

    @Test func sayingThatYouLeaveCoversOnlyAfterAYes() async {
        let mac = SimulatedMac()
        guard case .question(let question, let go) = await mac.perform(InstantCommand.leaving, for: UserRequest("I'm leaving")) else { Issue.record("It didn't ask"); return }
        #expect(question.text == "Cover the screen?")
        #expect(await !mac.world.isCovered)
        _ = await go()
        #expect(await mac.world.isCovered)
    }

    @Test(arguments: [Action.lock, .key(KeyCombo([.ctrl, .cmd], "q")), .menu(["Apple", "Lock Screen"])])
    func aLockCountsOnlyOnceItReachedTheMac(_ lock: Action) async throws {
        let test = try #require(Overheard.leaving.first { $0.heard == "Hey Samantha, help me lock the Mac." }), mac = SimulatedMac(), asked = UserRequest(test.heard)
        for step in [Action.open("System Settings"), .find("Lock Screen, Touch ID")] { _ = await mac.perform(step, for: asked) }
        #expect(await !test.isFinished(mac.world, saying: "Okay, your Mac is locked.", isFaceUp: false))
        _ = await mac.perform(lock, for: asked)
        #expect(await test.isFinished(mac.world, saying: "Okay.", isFaceUp: false))
    }

    @Test func theMacLocksWhenAskedForAndElseAfterAYes() async {
        let asked = SimulatedMac(), hinted = SimulatedMac()
        guard case .done = await asked.perform(Action.lock, for: UserRequest("Lock the Mac")) else { Issue.record("It didn't lock"); return }
        guard case .question(_, let go) = await hinted.perform(Action.lock, for: UserRequest("I need to leave")) else { Issue.record("It didn't ask"); return }
        let locked = await (asked.world.isLocked, hinted.world.isLocked, asked.world.isCovered)
        #expect(locked == (true, false, false))
        _ = await go()
        #expect(await hinted.world.isLocked)
    }

    @Test func herSettingsChangeInTheirPane() async throws {
        let mac = SimulatedMac()
        await run(mac, .settings(.control))
        #expect(await mac.look().window == "Control")
        guard case .text(let told) = await run(mac, .press(control: try await number(mac, "Pace"))) else { Issue.record("The list didn't show its options"); return }
        #expect(told == Snapshot.openedList(["Normal", "Slow"], number: try await number(mac, "Pace")))
        await run(mac, .select(control: try await number(mac, "Pace"), option: "slow"))
        await run(mac, .settings(.general))
        await run(mac, .press(control: try await number(mac, "Chimes")))
        let own = await mac.world.own
        #expect(own.values["Pace"] == "Slow" && own.values["Chimes"] == "Off")
        #expect(own.changed + own.approved == ["Pace", "Chimes"])
    }

    @Test func aNumberCountsOnlyOnceSheWasGivenIt() async throws {
        let mac = SimulatedMac()
        await run(mac, .settings(.voice))
        let other = try #require(await mac.look().controls.first { $0.label == "Interrupt by talking" }).number
        #expect(await problem(mac, .press(control: other)) == .noNumber(other))
        await run(mac, .find("interrupt"))
        await run(mac, .press(control: other))
        #expect(await mac.world.own.values["Interrupt by talking"] == "Off")

        await run(mac, .open("System Settings"))
        let old = try await number(mac, "Appearance")
        await run(mac, .type(control: try await number(mac, "Search"), text: "dark mode"))
        let now = try #require(await mac.look().controls.first { $0.label == "Appearance" }).number
        #expect(now != old)
        #expect(await problem(mac, .press(control: old)) == .renumbered(old, "Appearance", now: now))
        #expect(await run(mac, .press(control: now)).isDone)
    }

    @Test func anOpenListsOptionsAreFoundAndPressedLikeTheRealOnes() async throws {
        let mac = SimulatedMac()
        await run(mac, .settings(.voice))
        let before = await mac.look()
        await run(mac, .press(control: try await number(mac, "Stay awake for")))
        #expect(await mac.look() == before, "Only find gives the options")
        guard case .text(let found) = await run(mac, .find("1 minute")) else { Issue.record("find gave no text"); return }
        #expect(found.split(separator: "\n").map { $0.drop { $0 != " " } } == [#" menu item "1 minute""#, #" menu item "15 minutes""#])
        await run(mac, .press(control: try await number(mac, "1 minute")))
        #expect(await mac.world.own.values["Stay awake for"] == "1 minute")
        #expect(await mac.number("15 minutes") == nil, "Choosing closes the list")
    }

    @Test func choosingFromWhatIsNoListChoosesNothingAndSaysSo() async throws {
        let mac = SimulatedMac()
        await run(mac, .settings(.voice))
        await run(mac, .press(control: try await number(mac, "Stay awake for")))
        let other = try await number(mac, "Interrupt by talking")
        #expect(await problem(mac, .select(control: other, option: "1 minute")) == .notAList(other, "Interrupt by talking"))
        #expect(await mac.world.own.touched.isEmpty)
    }

    @Test func aChangedControlChangesTheScreen() async throws {
        let mac = SimulatedMac()
        await run(mac, .settings(.general))
        let before = await mac.look().textDigest, control = try await number(mac, "Chimes")
        #expect(await mac.look().textDigest == before)
        await run(mac, .press(control: control))
        #expect(await mac.look().textDigest != before)
    }

    @Test func aGreyedOutSettingStaysAndSaysSo() async throws {
        let mac = SimulatedMac()
        await run(mac, .settings(.general))
        await run(mac, .press(control: try await number(mac, "Face to Face")))
        await run(mac, .press(control: try await number(mac, "Menu bar only")))
        let work = try await number(mac, "Show the work"), place = try await number(mac, "Position")
        #expect(await problem(mac, .press(control: work)) == .greyedOut(work, "Show the work"))
        #expect(await problem(mac, .select(control: place, option: "Bottom right")) == Problem("Its list didn't open.").explained(by: .greyedOut(place, "Position")))
        let own = await mac.world.own
        #expect(own.touched == ["Face to Face": "Off", "Menu bar only": "On"])
        #expect(own.settings.compactMap(\.until) == ["Face to Face is on", "Face to Face is on", "Menu bar only is off", "Menu bar only is off"])
        await run(mac, .press(control: try await number(mac, "Face to Face")))
        await run(mac, .press(control: work))
        #expect(await mac.world.own.values["Show the work"] == "Off")
    }

    @Test func aWrongNameInAMenuOrAListSaysWhatItHolds() async throws {
        let mac = SimulatedMac()
        func wrong(_ action: Action) async -> Problem? { await problem(mac, action) }
        await run(mac, .open("Mail"))
        #expect(await wrong(.menu(["Message", "Answer"]))?.hint.contains(#""Reply""#) == true)
        #expect(await wrong(.menu(["Message", "Answer"]))?.text == "I don't see “Answer” in the Message menu.")
        #expect(await wrong(.menu(["Letters", "Reply to it"]))?.text == "Mail has no Letters menu.")
        #expect(await wrong(.menu(["Message", "Move to", "Nowhere"]))?.hint.contains(#""Archive""#) == true)
        await run(mac, .settings(.control))
        #expect(await wrong(.select(control: try await number(mac, "Pace"), option: "Fast")) == .notInList("Fast", holding: ["Normal", "Slow"]))
    }

    @Test func everyItemInItsMenusDoesSomething() async {
        for app in ["Mail", "TextEdit", "Notes", "Finder", "Safari"] {
            let mac = SimulatedMac()
            await run(mac, .open(app))
            for menu in await mac.world.menus {
                for item in menu.items {
                    guard case .problem(let problem, _) = await run(mac, .menu([menu.title, item])) else { continue }
                    #expect(!problem.hasPrefix("I don't see"), "\(app): \(menu.title) > \(item): \(problem)")
                }
                await run(mac, .open(app))
            }
        }
    }

    @Test func onlyASliderSlides() async throws {
        let mac = SimulatedMac()
        await run(mac, .open("WhatsApp"))
        let outcome = await run(mac, .slide(control: try await number(mac, "Amy"), percent: 50)), done = await mac.world.done
        guard case .problem(let problem, _) = outcome else {
            Issue.record("Slid a chat row")
            return
        }
        #expect(problem.hasSuffix("isn't a slider. Press or drag it instead.") && !done.contains { if case .slide = $0 { true } else { false } })
    }

    @Test func aNoteTakesTextAtItsCursorLikeARealOne() async throws {
        let atStart = SimulatedMac()
        await run(atStart, .open("Notes"))
        await run(atStart, .type(control: try await number(atStart, "Note"), text: "\nbread"))
        #expect(await atStart.world.notes["Shopping"] == "\nbreadShopping\nmilk\neggs\ncoffee")
        #expect(await !atStart.world.listHoldsOnce(["milk", "eggs", "coffee", "bread"]))

        let atEnd = SimulatedMac()
        await run(atEnd, .open("Notes"))
        await run(atEnd, .key(KeyCombo([.cmd], "down")))
        await run(atEnd, .type(control: try await number(atEnd, "Note"), text: "\nbread"))
        await run(atEnd, .key(KeyCombo([], "return")))
        await run(atEnd, .type(control: nil, text: "jam"))
        #expect(await atEnd.world.notes["Shopping"] == "Shopping\nmilk\neggs\ncoffee\nbread\njam")
    }

    @Test func selectingAllThenTypingOrDeletingReplacesTheNote() async throws {
        let mac = SimulatedMac()
        await run(mac, .open("Notes"))
        await run(mac, .key(KeyCombo([.cmd], "a")))
        await run(mac, .type(control: nil, text: "Shopping\nbread"))
        #expect(await mac.world.notes["Shopping"] == "Shopping\nbread")
        await run(mac, .key(KeyCombo([.cmd], "a")))
        await run(mac, .key(KeyCombo([], "delete")))
        #expect(await mac.world.notes["Shopping"] == "")
    }

    @Test func aPlainDeleteInFinderMovesNothingLikeTheRealOne() async throws {
        let mac = SimulatedMac()
        await run(mac, .open("Finder"))
        await run(mac, .press(control: try await number(mac, "Downloads")))
        await run(mac, .press(control: try await number(mac, "invoice-march.pdf")))
        guard case .question(let question, let go) = await mac.perform(.key(KeyCombo([], "delete")), for: request) else {
            Issue.record("It didn't ask")
            return
        }
        #expect(question.text == "Delete “invoice-march.pdf”?")
        _ = await go()
        #expect(await mac.world.files(in: "Trash").isEmpty)
        await run(mac, .key(KeyCombo([.cmd], "delete")))
        #expect(await mac.world.files(in: "Trash").map(\.name) == ["invoice-march.pdf"])
    }

    @Test func theSettingsSearchFindsAPane() async throws {
        let mac = SimulatedMac()
        await run(mac, .open("System Settings"))
        await run(mac, .type(control: try await number(mac, "Search"), text: "dark mode"))
        #expect(await mac.look().controls.filter { $0.role == "row" }.map(\.label) == ["Appearance"])
        await run(mac, .key(KeyCombo([], "return")))
        await run(mac, .press(control: try await number(mac, "Dark")))
        #expect(await mac.world.isDark)
    }

    @Test func anAppNameMayEndInApp() async {
        let mac = SimulatedMac()
        await run(mac, .open("Notes.app"))
        #expect(await mac.world.front == "Notes")
    }

    @Test func instantCommandsActThroughTheSameStepsAsTheAI() async {
        let mac = SimulatedMac()
        #expect(await mac.perform(InstantCommand.open("WhatsApp"), for: request).isDone)
        #expect(await mac.world.front == "WhatsApp")
        #expect(await mac.perform(InstantCommand.switchTo(app: "Notes"), for: request).isDone)
        #expect(await mac.world.front == "Notes")
        #expect(await mac.world.done == [.open("WhatsApp"), .window(app: "Notes", .front)])
    }
}

extension ActionOutcome {
    fileprivate var isDone: Bool { if case .done = self { true } else { false } }
}
