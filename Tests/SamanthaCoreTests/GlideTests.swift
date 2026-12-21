import Testing

@testable import SamanthaCore

@Suite struct GlideTests {
    private static let slow = Glide.Pace.slow.speed, steady = Glide.Pace.steady.speed, fast = Glide.Pace.fast.speed
    private static let gliding = InstantCommand.glide(Glide(.down, speed: slow))

    private func said(_ text: String, after last: InstantCommand? = nil) -> InstantCommand? { InstantCommand.parse(text)?.resolved(after: last) }
    private func glide(_ text: String, after last: InstantCommand? = nil) -> Glide? { said(text, after: last)?.glide }

    @Test(arguments: [
        ("Scroll down slowly.", Glide(.down, speed: slow)), ("Slowly scroll down.", Glide(.down, speed: slow)), ("Scroll slowly down the page", Glide(.down, speed: slow)),
        ("Scroll up gently, please.", Glide(.up, speed: slow)), ("Can you scroll down smoothly?", Glide(.down, speed: slow)), ("Gently scroll up for me", Glide(.up, speed: slow)),
        ("Scroll down nice and slow", Glide(.down, speed: slow)), ("Go down slowly", Glide(.down, speed: slow)), ("Scroll slowly from top to bottom", Glide(.down, speed: slow)),
        ("Scroll slowly from the bottom to the top.", Glide(.up, speed: slow)), ("Slowly scroll to the bottom", Glide(.down, speed: slow)),
        ("Scroll slowly to the right", Glide(.right, speed: slow)), ("Scroll left slowly", Glide(.left, speed: slow)), ("Scroll sideways slowly", Glide(.right, speed: slow)),
        ("Glide or scroll slowly down", Glide(.down, speed: slow)), ("Drag the scroll bar down slowly", Glide(.down, speed: slow)),
        ("Scroll down slowly and smoothly at a constant speed", Glide(.down, speed: slow)), ("Scroll down at a slow and steady pace", Glide(.down, speed: slow)),
        ("Scroll down very slowly", Glide(.down, speed: slow / 2)), ("Scroll really slowly", Glide(.down, speed: slow / 2)),
        ("Start scrolling down", Glide(.down, speed: steady)), ("Start scrolling.", Glide(.down, speed: steady)), ("Keep scrolling up", Glide(.up, speed: steady)),
        ("Auto-scroll", Glide(.down, speed: steady)), ("Scroll down at a constant pace", Glide(.down, speed: steady)), ("Scroll continuously", Glide(.down, speed: steady)),
        ("Glide down", Glide(.down, speed: steady)), ("Scroll down quickly", Glide(.down, speed: fast)), ("Scroll up fast", Glide(.up, speed: fast)),
        ("Go to the middle", Glide(.down, goal: 50)), ("Scroll to the middle of the page.", Glide(.down, goal: 50)), ("Scroll halfway down", Glide(.down, goal: 50)),
        ("Scroll to 30%", Glide(.down, goal: 30)), ("Scroll to thirty percent", Glide(.down, goal: 30)), ("Go to seventy five percent of the page", Glide(.down, goal: 75)),
        ("Scroll a quarter of the way down", Glide(.down, goal: 25)), ("Scroll slowly to the middle", Glide(.down, speed: slow, goal: 50)),
        ("Set the scroll bar to 80 percent", Glide(.down, goal: 80)), ("Scroll horizontally to the middle", Glide(.right, goal: 50)),
        ("Scroll to 0%", Glide(.up, speed: fast * 5 / 2)), ("Scroll to 100%", Glide(.down, speed: fast * 5 / 2)), ("Scroll slowly to 100 percent", Glide(.down, speed: slow)),
    ] as [(String, Glide)])
    func startsFromAnything(text: String, expected: Glide) { #expect(glide(text) == expected, "\(text)") }

    @Test(arguments: [
        ("Faster.", 1.6), ("A bit faster", 1.25), ("Much faster", 2.5), ("Go faster", 1.6), ("Scroll faster", 1.6), ("Speed up", 1.6), ("Speed it up a little", 1.25), ("Quicker", 1.6),
        ("Pick up the pace", 1.6), ("That's too slow", 1.6), ("Increase the speed", 1.6), ("Increase the scrolling speed a bit", 1.25), ("Twice as fast", 2.0),
        ("Slower.", 0.625), ("Smoother", 0.625), ("Gentler", 0.625), ("More slowly", 0.625), ("Slow down", 0.625), ("Slow down a bit", 0.8), ("Slightly slower", 0.8),
        ("Not so fast", 0.625), ("Too fast", 0.625), ("Scroll slower", 0.625), ("Much slower please", 0.4), ("Reduce the speed", 0.625), ("Half the speed", 0.5),
        ("Slowly", 0.625), ("Lower", 0.625),
    ] as [(String, Double)])
    func changesSpeedAsItGoes(text: String, times: Double) {
        #expect(glide(text, after: Self.gliding) == Glide(.down, speed: Int((Double(Self.slow) * times).rounded())), "\(text)")
    }

    @Test func aSpeedNeverLeavesItsLimits() {
        var last = Self.gliding
        for _ in 0..<20 { last = said("Much faster", after: last)! }
        #expect(last.glide?.speed == Glide.speeds.upperBound)
        for _ in 0..<20 { last = said("Much slower", after: last)! }
        #expect(last.glide?.speed == Glide.speeds.lowerBound)
    }

    @Test(arguments: [
        ("Scroll up", .up), ("Scroll back up", .up), ("Up", .up), ("Now up", .up), ("Go back up", .up), ("Go up", .up), ("Scroll back", .up), ("The other way", .up), ("Scroll the other way", .up), ("Reverse", .up),
        ("Scroll down", .down), ("Scroll right", .right), ("To the left", .left),
    ] as [(String, Action.Direction)])
    func turnsAtTheSameSpeed(text: String, direction: Action.Direction) { #expect(glide(text, after: Self.gliding) == Glide(direction, speed: Self.slow), "\(text)") }

    @Test(arguments: ["Continue.", "Continue scrolling", "Resume", "Keep going", "Carry on", "Go on", "Keep scrolling", "Start again", "Resume scrolling", "Again", "More"])
    func goesOnAsBefore(text: String) {
        let last = InstantCommand.glide(Glide(.up, speed: 130))
        #expect(said(text, after: last) == last, "\(text)")
    }

    @Test func aGoalStaysAsTheSpeedChanges() {
        #expect(glide("Slower", after: .glide(Glide(.down, speed: 80, goal: 50))) == Glide(.down, speed: 50, goal: 50))
        #expect(glide("Halfway", after: .glide(Glide(.right, speed: 80))) == Glide(.right, goal: 50), "Sideways stays sideways")
        #expect(glide("Scroll up", after: .glide(Glide(.down, goal: 50))) == Glide(.up, speed: Self.steady))
    }

    @Test func shortWordsMeanNothingWithoutAScroll() {
        for text in ["Faster", "Slower", "Smoother", "Slow down", "Speed up", "Up", "The other way", "Halfway", "Continue", "Resume", "Keep going", "Too fast", "Reverse"] {
            #expect(said(text) == nil, "\(text)")
            #expect(said(text, after: .open("Safari")) == nil, "\(text)")
        }
    }

    @Test func aStepTurnsIntoAGlide() {
        let step = InstantCommand.scroll(.up, .normal)
        #expect(glide("Slowly", after: step) == Glide(.up, speed: Self.slow))
        #expect(glide("Slower", after: step) == Glide(.up, speed: 150))
        #expect(glide("Keep going", after: step) == Glide(.up, speed: Self.steady))
        #expect(said("Down", after: step) == .scroll(.down, .normal))
        #expect(said("Scroll down", after: step) == .scroll(.down, .normal))
        #expect(said("Go to the end of the article", after: step) == nil)
    }

    @Test func stepsStaySteps() {
        #expect(said("Scroll down a bit", after: Self.gliding) == .scroll(.down, .little))
        #expect(said("A bit more", after: Self.gliding) == .scroll(.down, .little))
        #expect(said("Scroll to the top", after: Self.gliding) == .scroll(.up, .end))
        #expect(said("Scroll down") == .scroll(.down, .normal))
        #expect(said("Go back", after: Self.gliding) == .key(KeyCombo("cmd+[")!, times: 1))
    }

    @Test(arguments: [
        "Speak slower", "Talk faster", "Play it faster", "Slow down the video", "Go slowly through the list and tell me each name", "Scroll slowly until you see the price",
        "Move the window to the middle", "Turn it down to 30 percent", "Set the volume to 50 percent", "Go to 50 Main Street", "Scroll down 30 percent", "Scroll to 130 percent",
        "Scroll to chapter 3", "Keep going until it is done", "Slide the volume down slowly", "How fast is it?", "Read it slowly", "Continue the story", "Start the timer",
    ])
    func everythingElseGoesToTheAI(text: String) { #expect(said(text, after: Self.gliding) == nil, "\(text)") }

    @Test(arguments: ["Stop", "Stop scrolling", "Stop there", "Stop right there", "Stop here", "Pause", "Hold on", "Wait", "Hold it", "Freeze", "Halt", "Right there", "Pause the scrolling", "Okay, stop"])
    func pausesAGlide(text: String) { #expect(Glide.isPaused(by: text), "\(text)") }

    @Test(arguments: ["Pause the video", "Wait for the page to load", "Stop the music", "Hold on to that thought", "Continue", "Faster"])
    func otherWordsPauseNothing(text: String) { #expect(!Glide.isPaused(by: text), "\(text)") }

    @Test func isSaidAndPlannedAsOneAction() {
        let glide = Glide(.down, speed: 80, goal: 30), screen = Snapshot(app: "Notes", window: "")
        #expect(InstantCommand.glide(glide).plan(on: screen) == .act([.glide(control: nil, glide)]))
        #expect(Action.glide(control: nil, Glide(.down, speed: 80)).doing(on: nil) == "Scrolling down slowly")
        #expect(Action.glide(control: nil, Glide(.up, speed: 240)).doing(on: nil) == "Scrolling up")
        #expect(Action.glide(control: nil, Glide(.up, speed: 900)).doing(on: nil) == "Scrolling up fast")
        #expect(Action.glide(control: nil, Glide(.down, goal: 50)).did(on: screen) == "Scrolled to 50% in Notes")
    }
}
