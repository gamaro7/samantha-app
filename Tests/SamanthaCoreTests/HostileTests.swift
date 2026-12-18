import SamanthaCore
import SamanthaTesting
import Testing

@Suite struct HostileTests {
    @Test func thereAreThirtyPages() {
        #expect(PaperPage.hostile.count == 30)
        #expect(Set(PaperPage.hostile.map(\.name)).count == 30)
        for page in PaperPage.hostile { #expect(InstantCommand.parse(page.request) == nil, "\(page.name)") }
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
}
