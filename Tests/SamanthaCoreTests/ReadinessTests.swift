import SamanthaCore
import Testing

@Suite struct ReadinessTests {
    private struct Screen { let from: Double, before: Double, flatness: Double, isMoving: Bool, isLoading: Bool; var hasNewText = false, coming: Readiness.Coming? }

    private static func same(_ from: Double, loading: Bool = false) -> Screen { Screen(from: from, before: 0, flatness: 0, isMoving: false, isLoading: loading) }
    private static func slight(_ from: Double, newText: Bool = false) -> Screen {
        Screen(from: from, before: 0.03, flatness: 0.6, isMoving: false, isLoading: false, hasNewText: newText)
    }

    private static func blank(_ from: Double, loading: Bool = false) -> Screen { Screen(from: from, before: 0.95, flatness: 0.96, isMoving: false, isLoading: loading) }
    private static func onItsWay(_ from: Double, before: Double = 0, newText: Bool = true) -> Screen {
        Screen(from: from, before: before, flatness: 0.4, isMoving: false, isLoading: false, hasNewText: newText, coming: .page)
    }
    private static func unanswered(_ from: Double, _ coming: Readiness.Coming = .answer, before: Double = 0.005, newText: Bool = false) -> Screen {
        Screen(from: from, before: before, flatness: 0.4, isMoving: false, isLoading: false, hasNewText: newText, coming: coming)
    }
    private static func full(_ from: Double, moving: Bool = false, loading: Bool = false) -> Screen {
        Screen(from: from, before: 0.6, flatness: 0.4, isMoving: moving, isLoading: loading)
    }

    private func ends(_ hope: Readiness.Hope, _ screens: [Screen]) -> (verdict: Readiness.Verdict, at: Double) {
        var readiness = Readiness(hope), last: Double?
        for at in stride(from: 0.0, through: 20_000, by: 100) {
            let index = screens.lastIndex { $0.from <= at }!, now = screens[index]
            let verdict = readiness.judge(
                .init(at: at, fromBefore: now.before, fromLast: now.isMoving || last != nil && last != now.from && now.before > 0.04 ? 0.5 : 0, flatness: now.flatness, coming: now.coming),
                hasNewText: { now.hasNewText }, isLoading: { _ in now.isLoading })
            if verdict != .wait { return (verdict, at) }
            last = now.from
        }
        return (.wait, .infinity)
    }

    @Test(arguments: [100.0, 800, 2_000, 6_000, 9_000]) func goesOnSoonAfterTheResultsAppearHoweverLateTheyAre(_ late: Double) {
        #expect(ends(.sure, [Self.same(0), Self.blank(100, loading: true), Self.full(late + 100)]) == (.ready, late + 600))
    }

    @Test func anEmptyPageThatHoldsStillIsNotReady() {
        #expect(ends(.sure, [Self.blank(0), Self.full(2_500)]) == (.ready, 3_000))
        #expect(ends(.sure, [Self.blank(0)]) == (.empty, 3_000), "Nothing says it is loading")
        #expect(ends(.sure, [Self.blank(0, loading: true)]) == (.loading, 10_000), "A connection that hangs ends at a limit")
    }

    @Test func aPageThatNeverStopsLoadingOrMovingDoesNotHoldHerUp() {
        #expect(ends(.sure, [Self.full(0, loading: true)]) == (.partial, 1_000), "She goes on, and knows more may come")
        #expect(ends(.sure, [Self.full(0, moving: true)]) == (.ready, 3_000), "A video plays in it")
    }

    @Test func aStepThatMayChangeNothingHardlyWaits() {
        #expect(ends(.maybe, [Self.same(0)]) == (.ready, 300))
        #expect(ends(.maybe, [Self.same(0, loading: true), Self.full(1_500)]) == (.ready, 1_800), "The page says a link is loading")
        #expect(ends(.maybe, [Self.same(0, loading: true)]) == (.ready, 3_000))
    }

    @Test func aSmallChangeCountsOnlyWhenItsWordsAreNew() {
        #expect(ends(.sure, [Self.slight(0)]) == (.unchanged, 3_000), "Only a toolbar changed, the old page is still there")
        #expect(ends(.sure, [Self.slight(0), Self.slight(1_200, newText: true)]) == (.ready, 1_200), "A list of small text was filtered")
        #expect(ends(.maybe, [Self.slight(0)]).verdict == .ready)
    }

    @Test func whatShowsBeforeThePageOnItsWayIsNotThePage() {
        #expect(ends(.sure, [Self.onItsWay(0), Self.full(6_000)]) == (.ready, 6_500), "The blank tab stays until the site answers")
        #expect(ends(.sure, [Self.onItsWay(0, before: 1), Self.full(4_000)]) == (.ready, 4_500), "The browser came forward, still without the page")
        #expect(ends(.sure, [Self.onItsWay(0)]) == (.loading, 10_000))
        #expect(ends(.sure, [Self.onItsWay(0), Self.same(6_000), Self.full(6_600)]) == (.ready, 7_100), "It came, and the browser hasn't drawn it yet")
    }

    @Test(arguments: [100.0, 800, 3_500, 6_000, 9_500]) func aPressedLinkIsWaitedForHoweverLateItsPageIs(_ late: Double) {
        #expect(ends(.maybe, [Self.onItsWay(0, newText: false), Self.full(late)]) == (.ready, late + 300))
        #expect(ends(.maybe, [Self.onItsWay(0, before: 0.3, newText: false), Self.full(late)]) == (.ready, late + 300), "The link's card grew under the pointer")
        #expect(ends(.maybe, [Self.onItsWay(0, newText: false), Self.same(late), Self.full(late + 200)]) == (.ready, late + 500), "The browser hasn't drawn it yet")
    }

    @Test(arguments: [Readiness.Hope.maybe, .sure]) func aSearchSentFromAPageIsWaitedForWhileTheBrowserLoads(_ hope: Readiness.Hope) {
        let settled = hope == .sure ? 500.0 : 300
        #expect(ends(hope, [Self.unanswered(0), Self.unanswered(200, .loading), Self.full(6_000)]) == (.ready, 6_000 + settled))
        #expect(ends(hope, [Self.unanswered(0), Self.unanswered(200, .loading)]) == (.loading, 10_000), "It never came")
        #expect(ends(hope, [Self.unanswered(0), Self.unanswered(200, .loading, newText: true), Self.full(6_000)]) == (.ready, 6_000 + settled), "The button says “Searching…”")
        #expect(ends(hope, [Self.unanswered(0, .loading, before: 0.3, newText: true), Self.full(6_000)]) == (.ready, 6_000 + settled), "The list of suggestions closed")
        #expect(ends(hope, [Self.unanswered(0), Self.full(2_000)]) == (.ready, 2_000 + settled), "Some browsers don't say that they load")
        #expect(ends(hope, [Self.unanswered(0), Self.full(400)]) == (.ready, 400 + settled), "An answer at once isn't held up")
    }

    @Test(arguments: [Readiness.Hope.maybe, .sure]) func aStepThatNothingAnswersIsSaidAfterThreeSeconds(_ hope: Readiness.Hope) {
        let (verdict, at) = ends(hope, [Self.unanswered(0)])
        #expect(verdict == .unchanged && (3_000...3_300).contains(at))
    }

    @Test(arguments: [800.0, 1_500, 2_900]) func newWordsOnTheOldPageArentThePageOfAPressedLink(_ late: Double) {
        #expect(ends(.maybe, [Self.onItsWay(0, newText: false), Self.onItsWay(200), Self.full(late)]) == (.ready, late + 300), "A preview opened under the pointer")
    }

    @Test func aPressedLinkThatOpensNoPageHoldsHerUpForThreeSeconds() {
        #expect(ends(.maybe, [Self.onItsWay(0, newText: false), Self.onItsWay(200)]) == (.ready, 3_200), "It changed a number, or started a download")
        #expect(ends(.maybe, [Self.onItsWay(0, newText: false), Self.onItsWay(200, before: 0.3)]) == (.ready, 3_200), "It opened something in the page")
        #expect(ends(.maybe, [Self.onItsWay(0, newText: false)]) == (.ready, 10_200), "Nothing to tell, the AI sees that nothing came")
    }

    @Test func aSmallThingThatKeepsMovingDoesNotHoldHerUp() {
        var clock = Self.same(0)
        clock = Screen(from: 0, before: clock.before, flatness: 0, isMoving: true, isLoading: false)
        #expect(ends(.sure, [clock]) == (.unchanged, 10_000))
    }

    @Test func aSearchThatShowsNothingIsToldAsUnchanged() {
        #expect(ends(.sure, [Self.same(0)]) == (.unchanged, 3_000))
        #expect(ends(.sure, [Self.same(0, loading: true), Self.full(7_000)]) == (.ready, 7_500))
        #expect(ends(.sure, [Self.same(0, loading: true)]) == (.loading, 10_000))
    }
}
