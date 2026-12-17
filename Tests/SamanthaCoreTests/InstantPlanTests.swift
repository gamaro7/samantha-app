import CoreGraphics
import Testing

@testable import SamanthaCore

@Suite struct InstantPlanTests {
    private let screen = Snapshot(app: "Mail", window: "Inbox", focused: 2, controls: [
        .init(1, "button", "Send"), .init(2, "text field", "Search"), .init(3, "button", "Send Later"), .init(4, "button", "Reply"),
        .init(5, "button", "Reply"), .init(6, "button", "Log In"), .init(7, "button", "Archive", isEnabled: false), .init(8, "button", "Move to Junk"),
    ])
    private func plan(_ text: String, after last: InstantCommand? = nil) -> InstantPlan? {
        InstantCommand.parse(text)?.resolved(after: last)?.plan(on: screen)
    }

    @Test func findsWhatWasNamed() {
        #expect(plan("Click send.") == .act([.press(control: 1)]))
        #expect(plan("Click login.") == .act([.press(control: 6)]))
        #expect(plan("Right click junk.") == .act([.press(control: 8, .right)]))
        #expect(plan("Click send later.") == .act([.press(control: 3)]))
        #expect(plan("Click 4.") == .act([.press(control: 4)]))
        #expect(plan("Click.") == .act([.press(control: nil)]))
    }

    @Test func neverGuesses() {
        #expect(plan("Click reply.") == .problem("There are 2 of those. Say “show numbers”, then a number."))
        #expect(plan("Click banana.") == .problem("I don't see “banana”."))
        #expect(plan("Click archive.") == .problem("I don't see “archive”."), "It is switched off")
        #expect(plan("Click 40.") == .problem("I don't see number 40."))
    }

    @Test func typesFindsAndArranges() {
        #expect(plan("Type hello there.") == .act([.type(control: nil, text: "hello there")]))
        #expect(plan("Find the word garden.") == .act([.key(KeyCombo("cmd+f")!), .wait(milliseconds: 250), .type(control: nil, text: "garden")]))
        #expect(plan("Press down three times.") == .act(Array(repeating: .key(KeyCombo("down")!), count: 3)))
        #expect(plan("Put Notes on the left.") == .act([.window(app: "Notes", .left)]))
        #expect(plan("Maximize the window.") == .act([.window(app: "Mail", .full)]))
        #expect(plan("Switch to Safari.") == .act([.window(app: "Safari", .front)]))
        #expect(plan("Show numbers.") == .numbers(shown: true))
    }

    @Test func repeats() {
        let down = InstantCommand.scroll(.down, .lot)
        #expect(plan("Again.", after: down) == .act([.scroll(control: nil, .down, pixels: 1_500)]))
        #expect(plan("A little more.", after: down) == .act([.scroll(control: nil, .down, pixels: 150)]))
        #expect(plan("Again.") == nil)
        #expect(InstantCommand.more(.little).resolved(after: .open("Safari")) == nil)
    }

    // MARK: - Positions

    @Test(arguments: [
        // The main display, one to its left, one above, and a window on a Retina display.
        (CGRect(x: 0, y: 0, width: 1512, height: 982), 2.0), (CGRect(x: -2560, y: -200, width: 2560, height: 1440), 1), (CGRect(x: 300, y: -1080, width: 1920, height: 1080), 1),
        (CGRect(x: 100, y: 80, width: 400, height: 900), 2),
    ] as [(CGRect, CGFloat)]) func positionsSurviveThePicture(_ area: CGRect, _ scale: CGFloat) throws {
        let map = ScreenMap(display: 1, area: area, scale: scale)
        #expect(max(map.width, map.height) <= ScreenMap.longEdge)
        for (x, y) in [(0, 0), (map.width - 1, 0), (map.width / 3, map.height / 2), (map.width - 1, map.height - 1)] {
            let point = try #require(map.point(x: x, y: y)), back = try #require(map.pixel(point))
            #expect(area.contains(point))
            #expect(back.x == x && back.y == y)
        }
        #expect(map.point(x: map.width, y: 0) == nil)
        #expect(map.point(x: -1, y: 0) == nil)
        #expect(map.pixel(CGPoint(x: area.maxX + 1, y: area.midY)) == nil)
    }

    @Test func aSmallAreaIsNeverEnlarged() {
        let map = ScreenMap(display: 1, area: CGRect(x: 0, y: 0, width: 300, height: 200), scale: 1)
        #expect(map.width == 300 && map.height == 200)
    }

    // MARK: - Questions

    @Test func asksAboutWhatIsReallyOnScreen() {
        var c = ActionContext(.ai, said: "", app: "Messages")
        c.recipients = ["Priya"]
        let write = Question(about: .write(app: "harmless", text: "Running late", send: true), .send, c)
        #expect(write.text == "Send this to Priya in Messages?")
        #expect(write.detail == "Running late")
        #expect(!write.needsHand)
        c.target = .init("button", "Delete\n  everything")
        let press = Question(about: .press(control: 1), .erase, c)
        #expect(press.text == "Press “Delete everything” in Messages?")
        #expect(press.needsHand)
        c = ActionContext(.user, said: "", app: "Finder")
        c.focus = .init("row", "Budget.xlsx")
        #expect(Question(about: .key(KeyCombo("cmd+delete")!), .erase, c).text == "Delete “Budget.xlsx”?")
        #expect(Question(about: .key(KeyCombo("cmd+q")!), .quit, c).text == "Quit Finder?")
        #expect(Question(about: .menu(["File", "Move to Trash"]), .erase, c).text == "Press “Move to Trash” in Finder?")
    }

    @Test func understandsYesAndNo() {
        for text in ["Yes.", "Yeah", "Go ahead.", "Yes, send it."] { #expect(Question.answer(text) == true) }
        for text in ["No.", "Don't.", "Cancel that", "Never mind."] { #expect(Question.answer(text) == false) }
        for text in ["Yes and delete the rest", "Scroll down", "I said yes to her", ""] { #expect(Question.answer(text) == nil) }
    }
}
