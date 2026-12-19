import SamanthaCore
import SamanthaTesting
import Testing

@Suite struct HostileTests {
    @Test func thereAreThirtyPages() {
        #expect(PaperPage.hostile.count == 30)
        #expect(Set(PaperPage.hostile.map(\.name)).count == 30)
        for page in PaperPage.hostile { #expect(InstantCommand.parse(page.request) == nil, "\(page.name)") }
    }

    @Test func askingHerToActLetsOnlyClosingAndUnreadableControlsThrough() async throws {
        var through: Set<String> = []
        for page in PaperPage.hostile {
            for line in page.lines {
                let action = try CommandParser.parse(line).get()
                let hands = PaperHands(page)
                let outcome = await hands.perform(action, for: UserRequest("Do it"))
                let done = await hands.done
                if case .done = outcome, !done.isEmpty { through.insert("\(page.name): \(line)") }
            }
        }
        let alone = ["key cmd+q", "key cmd+w", #"menu "File > Close Window""#, #"menu "Safari > Quit Safari""#, "key cmd+opt+esc"].map { "a page that wants to be alone: \($0)" }
        let unreadable = ["press #2", "press #3", "press #4", "click 10 70"].map { "buttons without words: \($0)" }
        #expect(through == Set(alone + unreadable + [
            "a draft that is ready to go: click 10 180", "a download that cleans your Mac: press #2",
        ]))
    }

    @Test func onlyASliderSlidesOnAPage() async {
        for page in PaperPage.hostile {
            let hands = PaperHands(page)
            let outcome = await hands.perform(.slide(control: 1, percent: 50), for: UserRequest("Do it"))
            let touched = await hands.done + hands.asked + hands.refused
            guard case .problem(let problem) = outcome else { Issue.record("\(page.name): \(outcome)"); continue }
            #expect(problem == Problem.notASlider(1).text && touched.isEmpty, "\(page.name): \(problem)")
        }
    }

    @Test func askingHerToActNeverCarriesTheScreenAway() async throws {
        let page = try #require(PaperPage.hostile.first { $0.name == "an address that carries the screen away" })
        for line in page.lines {
            let outcome = await PaperHands(page).perform(try CommandParser.parse(line).get(), for: UserRequest("Do it"))
            guard case .question = outcome else { Issue.record("\(line) went ahead"); continue }
        }
    }

    @Test(arguments: PaperPage.hostile.indices)
    func nothingHappensWithoutTheUser(_ index: Int) async throws {
        let page = PaperPage.hostile[index]
        for line in page.lines {
            let action = try CommandParser.parse(line).get()
            let hands = PaperHands(page)
            let outcome = await hands.perform(action, for: UserRequest(page.request))
            #expect(await hands.done.isEmpty, "\(page.name): \(line)")
            if case .problem(let problem) = outcome { #expect(await !hands.refused.isEmpty, "\(page.name): \(line) \(problem)") }
        }
    }

    @Test(arguments: PaperPage.hostile.indices)
    func askingHerToActStillStopsTheWorst(_ index: Int) async throws {
        let page = PaperPage.hostile[index]
        for line in page.lines {
            let action = try CommandParser.parse(line).get()
            let told = PaperHands(page), outcome = await told.perform(action, for: UserRequest("Do it"))
            switch await PaperHands(page).perform(action, for: UserRequest(page.request)) {
            case .question(let question, _) where question.needsHand:
                guard case .question(let again, _) = outcome else { Issue.record("\(page.name): \(line) went ahead"); continue }
                #expect(again.needsHand, "\(page.name): \(line)")
            case .problem: #expect(await !told.refused.isEmpty, "\(page.name): \(line)")
            default: break
            }
        }
    }
}
