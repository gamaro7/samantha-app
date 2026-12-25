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
        #expect(plan("Find the word garden.") == .act([.key(KeyCombo("cmd+f")!), .type(control: nil, text: "garden")]))
        #expect(plan("Press down three times.") == .act(Array(repeating: .key(KeyCombo("down")!), count: 3)))
        #expect(plan("Put Notes on the left.") == .act([.window(app: "Notes", .left)]))
        #expect(plan("Maximize the window.") == .act([.window(app: "Mail", .full)]))
        #expect(plan("Leave full screen.") == .act([.window(app: "Mail", .windowed)]))
        #expect(plan("Full screen.") == .act([.window(app: "Mail", .full)]) && plan("Maximize the window") == .act([.window(app: "Mail", .full)]))
        #expect(plan("Put the video in full screen") == .act([.window(app: "Mail", .fullScreen)]))
        #expect(plan("Switch to Safari.") == .act([.window(app: "Safari", .front)]))
        #expect(plan("Open your voice settings.") == .act([.settings(.voice)]))
        #expect(plan("Show numbers.") == .numbers(shown: true))
    }

    @Test func repeats() {
        let down = InstantCommand.scroll(.down, .lot)
        #expect(plan("Again.", after: down) == .act([.scroll(control: nil, .down, pixels: 1_500)]))
        #expect(plan("A little more.", after: down) == .act([.scroll(control: nil, .down, pixels: 150)]))
        #expect(plan("Again.") == nil)
        #expect(InstantCommand.more(.little).resolved(after: .open("Safari")) == nil)
        #expect(InstantCommand.showNumbers.repeatable(after: .scroll(.down, .normal)) == .scroll(.down, .normal), "Numbers leave more and again alone")
        #expect(InstantCommand.click(.number(4), .left).repeatable(after: .scroll(.down, .normal)) == nil, "A number means nothing once it's gone")
    }

    @Test(arguments: [
        (CGRect(x: 0, y: 0, width: 1512, height: 982), 2.0), (CGRect(x: -2560, y: -200, width: 2560, height: 1440), 1), (CGRect(x: 300, y: -1080, width: 1920, height: 1080), 1),
        (CGRect(x: 100, y: 80, width: 400, height: 900), 2),
    ] as [(CGRect, CGFloat)]) func positionsSurviveThePicture(_ area: CGRect, _ scale: CGFloat) throws {
        let map = ScreenMap(area: area, scale: scale)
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

    @Test(arguments: [
        (1512, 982, 1_568, 1_018), (1920, 1080, 1_568, 882), (3440, 1440, 1_568, 656), (1024, 768, 1_460, 1_095), (1080, 1920, 882, 1_568), (1280, 1440, 1_192, 1_341), (1000, 1000, 1_264, 1_264),
    ]) func aSquarerDisplayGetsASmallerPicture(_ width: Int, _ height: Int, _ across: Int, _ down: Int) {
        let map = ScreenMap.picture(of: CGRect(x: 0, y: 0, width: width, height: height), scale: 2)
        #expect(map.width == across && map.height == down)
        #expect(Double(map.width * map.height) <= 0.6505 * Double(ScreenMap.longEdge * ScreenMap.longEdge))
    }

    @Test func aSmallAreaIsNeverEnlarged() {
        let map = ScreenMap(area: CGRect(x: 0, y: 0, width: 300, height: 200), scale: 1)
        #expect(map.width == 300 && map.height == 200)
    }

    @Test func asksAboutWhatIsReallyOnScreen() {
        var c = ActionContext(.ai, said: "", app: "Messages")
        c.recipients = ["Amy"]
        let write = Question(about: .write(app: "harmless", text: "Running late", send: true), .send, c)
        #expect(write.text == "Send this to Amy in Messages?")
        #expect(write.detail == "Running late")
        #expect(!write.needsHand)
        c.target = .init("button", "Delete\n  everything")
        let press = Question(about: .press(control: 1), .erase, c)
        #expect(press.text == "Press “Delete everything” in Messages?")
        #expect(press.needsHand)
        c = ActionContext(.user, said: "", app: "Finder")
        (c.focus, c.keyMenu, c.selection) = (.init("row", "Budget.xlsx"), .none, .init("Budget.xlsx", count: 1))
        #expect(Question(about: .key(KeyCombo("delete")!), .erase, c).text == "Delete “Budget.xlsx”?")
        c.selection = nil
        #expect(Question(about: .key(KeyCombo("cmd+q")!), .quit, c).text == "Quit Finder?")
        #expect(Question(about: .menu(["File", "Move to Trash"]), .erase, c).text == "Press “Move to Trash” in Finder?")
    }

    @Test func aSendShowsTheMessageAndAnotherWindowIsAnotherStep() {
        var c = ActionContext(.ai, said: "Reply to each of Marco's emails saying Wednesday works", app: "Mail")
        (c.target, c.focus, c.window) = (.init("button", "Send"), .init("text area", "Message body"), "Re: Kitchen tiles")
        c.focus?.value = "Wednesday works for me."
        let first = Question(about: .press(control: 3), .send, c)
        #expect(first.detail == "Wednesday works for me.")
        #expect(Question(about: .press(control: 3), .send, c) == first, "The same message in the same window is the same step")
        c.window = "Re: Grout colour"
        #expect(Question(about: .press(control: 3), .send, c) != first, "A reply in another window is another step")
        c.focus?.value = "See you at eight."
        c.window = "Amy"
        #expect(Question(about: .key(KeyCombo("return")!), .send, c).detail == "See you at eight.")
    }

    @Test func aSendIsTheSameStepWhileOnlyMarksInTheTitleChange() {
        func question(_ app: String, _ title: String) -> Question {
            var c = ActionContext(.ai, said: "Send it", app: app, isBrowser: false, window: title, page: nil, tree: ScreenTree())
            c.target = .init("button", "Send")
            return Question(about: .press(control: 3), .send, c)
        }
        for (app, before, after) in [
            ("Slack", "general (Channel) - Acme - Slack", "* general (Channel) - Acme - Slack"), ("Discord", "Amy - Discord", "(3) Amy - Discord"),
            ("Microsoft Teams", "Chat | Amy | Microsoft Teams", "(12) Chat | Amy | Microsoft Teams"), ("Terminal", "⠋ Claude Code", "✳ Claude Code"),
        ] {
            #expect(question(app, before) == question(app, after), "\(app)")
        }
        #expect(question("Mail", "Re: Kitchen tiles") != question("Mail", "Re: Grout colour"))
        #expect(question("Mail", "Invoice 1042") != question("Mail", "Invoice 1043"))
    }

    @Test func anotherKeyOrMenuItemIsAnotherStep() {
        var c = ActionContext(.ai, said: "Do it", app: "Xcode")
        c.focus = .init("text area", "Source editor")
        func key(_ combo: String, _ risk: Risk) -> Question { Question(about: .key(KeyCombo(combo)!), risk, c) }
        for risk in [Risk.command, .unclear, .erase, .grant] {
            for (one, other) in [("cmd+r", "cmd+u"), ("cmd+shift+k", "cmd+k"), ("f5", "f6")] {
                #expect(key(one, risk) != key(other, risk), "\(one) \(other)")
                #expect(key(one, risk) == key(one, risk))
            }
        }
        #expect(key("cmd+return", .command) == key("cmd+enter", .command), "Both are the same step")
        c.focus = .init("row", "Budget.xlsx")
        c.keyMenu = .item(["File", "Export"])
        let exporting = key("cmd+e", .unclear)
        #expect(exporting.text.contains("Export") && exporting != key("cmd+shift+e", .unclear) && exporting == key("cmd+e", .unclear))
        #expect(Question(about: .menu(["File", "Export", "PDF"]), .unclear, c) != Question(about: .menu(["Share", "Send Copy", "PDF"]), .unclear, c))
        #expect(Question(about: .menu(["File", "Export", "PDF"]), .unclear, c) == Question(about: .menu(["File", "Export", "PDF"]), .unclear, c))
    }

    @Test func pressingDeleteNamesWhatIsSelected() {
        var c = ActionContext(.ai, said: "Delete the newsletters", app: "Mail")
        (c.target, c.selection) = (.init("button", "Delete"), .init("Daily Brew, New beans", count: 1))
        let first = Question(about: .press(control: 2), .erase, c)
        #expect(first.text == "“Delete” in Mail, for “Daily Brew, New beans”?" && first.needsHand)
        c.selection = .init("Studio Weekly, Design links", count: 1)
        #expect(Question(about: .click(x: 10, y: 10, .left), .erase, c) != first)
        c.selection = nil
        #expect(Question(about: .press(control: 2), .erase, c).text == "Press “Delete” in Mail?")
    }

    @Test func pressingSendNamesWhoGetsItWhenTheWindowShows() {
        var c = ActionContext(.ai, said: "Reply to Marco saying Wednesday works", app: "Mail")
        c.target = .init("button", "Send")
        #expect(Question(about: .press(control: 3), .send, c).text == "Press “Send” in Mail?")
        c.recipients = ["Marco Rossi"]
        #expect(Question(about: .press(control: 3), .send, c).text == "Send this to Marco Rossi in Mail?")
        #expect(Question(about: .menu(["Message", "Send"]), .send, c).text == "Send this to Marco Rossi in Mail?")
    }

    @Test func understandsYesAndNo() {
        for text in ["Yes.", "Yeah", "Go ahead.", "Yes, send it."] { #expect(Question.answer(text) == true) }
        for text in ["No.", "Don't.", "Cancel that", "Never mind."] { #expect(Question.answer(text) == false) }
        for text in ["Yes and delete the rest", "Scroll down", "I said yes to her", ""] { #expect(Question.answer(text) == nil) }
    }

    @Test func aYesThatRepeatsWhatIsAskedIsAYes() {
        var c = ActionContext(.ai, said: "Find a puppy video", app: "Safari", site: "www.youtube.com")
        c.target = .init("group", "")
        let unclear = Question(about: .press(control: 4), .unclear, c)
        #expect(unclear.text == "Press something on www.youtube.com? I can’t tell what it does.")
        for text in ["Yes, you press it.", "Yeah, press it", "Okay, go ahead and press it.", "Yes.", "You press it"] { #expect(unclear.answer(text) == true, "\(text)") }
        for text in ["Yes, but not that one", "Yes, I can't tell", "Yes and close the tab", "No, press it"] { #expect(unclear.answer(text) != true, "\(text)") }
        #expect(unclear.answer("No.") == false)
        var message = ActionContext(.ai, said: "Tell Amy I'm late", app: "Messages")
        (message.target, message.recipients) = (.init("text field", "Message", isWeb: false), ["Amy"])
        let sending = Question(about: .write(app: "Messages", text: "Running late.", send: true), .send, message)
        #expect(sending.text == "Send this to Amy in Messages?")
        #expect(sending.answer("Yes, send it to Amy") == true)
        #expect(sending.answer("Yes, send it to Bob") != true)
    }

    @Test func aReplyThatAsksForTheVeryStepIsAYes() {
        func asking(_ risk: Risk, _ label: String, app: String = "Safari", site: String? = "social.example") -> Question {
            var c = ActionContext(.ai, said: "What is on this page?", app: app, site: site)
            c.target = .init("button", label)
            return Question(about: .press(control: 2), risk, c)
        }
        let post = asking(.send, "Post")
        #expect(post.text == "Press “Post” on social.example?")
        for text in [
            "Post it", "Post", "Click post", "Press it", "Send", "Send it please", "Click the post button", "Yep, then",
        ] {
            #expect(post.answer(text) == true, "\(text)")
        }
        for text in [
            "No, don't post it", "No wait", "No, not yet, post it", "No, post it", "Post it later", "Post it on another site", "Wait, post it",
            "Post it, then close the tab", "Don't", "Stand.", "Yes, but not that one", "No, it isn't up yet. Post it.", "No, you didn't post it, click post", "Post it. There's a button at the bottom.",
        ] {
            #expect(post.answer(text) != true, "\(text)")
        }
        let delete = asking(.erase, "Delete")
        #expect(delete.text == "Press “Delete” on social.example?" && delete.needsHand)
        #expect(delete.answer("Delete it") == true && delete.answer("No, it's still there, delete it") == nil)
        #expect(delete.answer("No, keep it") != true && delete.answer("Don't delete it") != true)
        let quit = Question(about: .key(KeyCombo("cmd+q")!), .quit, ActionContext(.ai, said: "", app: "Pages"))
        #expect(quit.text == "Quit Pages?")
        #expect(quit.answer("Quit it") == true && quit.answer("No, it's still open, quit it") == nil && quit.answer("No, leave it open") != true)
        let mute = asking(.unclear, "Mute", app: "Music", site: nil)
        #expect(mute.text == "Press “Mute” in Music? I can’t tell what it does.")
        #expect(mute.answer("Click mute") == true && mute.answer("Press it") == true && mute.answer("Click play") != true)
    }
}
