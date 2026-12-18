import CoreGraphics
import Foundation
import Testing

@testable import SamanthaCore

private func tree(_ build: (inout ScreenTree) -> Void) -> ScreenTree {
    var tree = ScreenTree()
    build(&tree)
    return tree
}

private let seen = CGRect(x: 10, y: 10, width: 80, height: 20)
private let window = CGRect(x: 0, y: 0, width: 800, height: 600)

private func node(_ role: String, _ title: String = "", about: String = "", value: String? = nil, subrole: String = "", frame: CGRect = seen) -> ScreenTree.Node {
    .init(role, subrole: subrole, title: title, description: about, value: value, frame: frame)
}

@Suite struct ScreenTreeTests {
    private let gate = SafetyGate()

    private func context(_ tree: ScreenTree, _ said: String = "", app: String = "Google Chrome", isBrowser: Bool = true, window: String = "") -> ActionContext {
        ActionContext(.ai, said: said, app: app, isBrowser: isBrowser, window: window, page: nil, tree: tree)
    }
    private func press(_ index: Int, _ tree: ScreenTree) -> Decision {
        var c = context(tree)
        c.target = tree.target(tree.pressed(index))
        return gate.decide(.press(control: 1), c)
    }

    @Test func numbersWhatCanBeUsed() {
        let screen = tree {
            let top = $0.add(node("AXWindow", "Inbox", frame: window))
            let bar = $0.add(node("AXToolbar", frame: window), to: top)
            let reply = $0.add(node("AXButton", about: "Reply"), to: bar)
            $0.add(node("AXImage", about: "arrow"), to: reply)
            $0.add(node("AXStaticText", value: "3 messages"), to: top)
            $0.focused = $0.add(node("AXTextField", value: "ana", subrole: "AXSearchField"), to: top)
            $0.add(node("AXCheckBox", "Unread only", value: "1"), to: top)
            $0.add(node("AXButton", "Below the window", frame: CGRect(x: 0, y: 900, width: 80, height: 20)), to: top)
            let row = $0.add(node("AXRow"), to: top)
            $0.add(node("AXStaticText", value: "Lunch on Friday?"), to: $0.add(node("AXCell"), to: row))
        }
        let (snapshot, order) = screen.snapshot(app: "Mail", window: "Inbox", area: window)
        #expect(snapshot.controls.map { "\($0.number) \($0.role) \($0.label) \($0.value ?? "")" } == [
            "1 button Reply ", "2 search field  ana", "3 checkbox Unread only on", "4 row Lunch on Friday? ",
        ])
        #expect(snapshot.focused == 2)
        #expect(order.count == 4)
    }

    @Test func onlyTheSheetCountsWhileItIsOpen() {
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            $0.add(node("AXButton", "Behind"), to: top)
            let sheet = $0.add(node("AXSheet", frame: window), to: top)
            $0.add(node("AXButton", "Save"), to: sheet)
        }
        #expect(screen.snapshot(app: "", window: "", area: window).snapshot.controls.map(\.label) == ["Save"])
    }

    @Test func keepsTheFocusedFieldWhenThereIsTooMuch() {
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            for number in 1...300 { $0.add(node("AXButton", "Button \(number)"), to: top) }
            $0.focused = $0.add(node("AXTextArea", "Message"), to: top)
        }
        let (snapshot, order) = screen.snapshot(app: "", window: "", area: window)
        #expect(snapshot.controls.count == Snapshot.maxControls && order.count == Snapshot.maxControls)
        #expect(snapshot.controls.last?.label == "Message" && snapshot.focused == Snapshot.maxControls)
    }

    @Test func passwordsNeverLeaveTheScreen() {
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            $0.add(node("AXTextField", "Password", value: "••••", subrole: "AXSecureTextField"), to: top)
            $0.add(.init("AXTextField", placeholder: "Your password", value: "hunter2", frame: seen), to: top)
            $0.add(node("AXTextField", "Email", value: "me"), to: top)
        }
        #expect(screen.snapshot(app: "", window: "", area: window).snapshot.controls.map(\.value) == [nil, nil, "me"])
        #expect(screen.target(2).value == nil)
    }

    @Test func aClickOnTheTextOfAButtonIsAClickOnTheButton() {
        var text = 0, icon = 0, plain = 0
        let page = tree {
            let web = $0.add(node("AXWebArea", frame: window))
            let button = $0.add(node("AXButton", about: "Delete account"), to: web)
            let group = $0.add(node("AXGroup"), to: button)
            (text, icon) = ($0.add(node("AXStaticText", value: "Go"), to: group), $0.add(node("AXImage"), to: group))
            plain = $0.add(node("AXStaticText", value: "Hello"), to: web)
        }
        #expect(page.target(page.pressed(text)).label == "Delete account")
        #expect(press(text, page) == .ask(.erase) && press(icon, page) == .ask(.erase))
        #expect(page.pressed(plain) == plain)
    }

    @Test func aHarmlessTitleCantHideWhatAButtonDoes() {
        var x = 0, help = 0, ok = 0
        let page = tree {
            let web = $0.add(node("AXWebArea", frame: window))
            x = $0.add(node("AXButton", "X", about: "Delete conversation"), to: web)
            help = $0.add(.init("AXButton", title: "Continue", help: "Pay now", frame: seen), to: web)
            ok = $0.add(node("AXButton", "OK", about: "Confirm"), to: web)
        }
        #expect(press(x, page) == .ask(.erase))
        #expect(press(help, page) == .ask(.pay))
        #expect(page.label(x) == "Delete conversation", "A button shown as one sign is named by what it does")
        #expect(page.label(ok) == "OK")
    }

    @Test func theDialogAroundAButtonExplainsIt() {
        var ok = 0, cancel = 0
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            let sheet = $0.add(node("AXSheet", frame: window), to: top)
            $0.add(node("AXStaticText", value: "Are you sure you want to delete “Taxes”?"), to: sheet)
            ok = $0.add(node("AXButton", "OK"), to: sheet)
            cancel = $0.add(node("AXButton", "Cancel"), to: sheet)
        }
        #expect(screen.target(ok).nearby == "Are you sure you want to delete “Taxes”?", "without the names of the buttons")
        #expect(press(ok, screen) == .ask(.erase))
        #expect(press(cancel, screen) == .allow)
    }

    @Test func returnPressesTheClosestButtonOfAPage() {
        var field = 0, send = 0
        var page = tree {
            let web = $0.add(node("AXWebArea", frame: window))
            $0.add(node("AXButton", "Menu"), to: web)
            let form = $0.add(node("AXGroup"), to: web)
            field = $0.add(node("AXTextField", "Comment"), to: $0.add(node("AXGroup"), to: form))
            $0.add(node("AXButton", "Bold"), to: form)
            send = $0.add(node("AXButton", "Post"), to: form)
        }
        page.focused = field
        #expect(page.defaultButton(from: field) == send)
        #expect(gate.decide(.key(KeyCombo("return")!), context(page)) == .ask(.send))
    }

    @Test func theSiteIsTheOuterPage() {
        let page = tree {
            let top = $0.add(node("AXWindow", frame: window))
            let web = $0.add(.init("AXWebArea", frame: window, url: URL(string: "https://Mail.Google.com/mail/u/0")), to: top)
            $0.add(.init("AXWebArea", frame: window, url: URL(string: "https://ads.example.com")), to: web)
        }
        #expect(context(page).site == "mail.google.com")
        #expect(context(page, app: "Slack", isBrowser: false).site == nil)
        #expect(context(tree { $0.add(node("AXWindow")) }).site == "", "An unknown page is not the same as no page")
    }

    @Test func findsWhoAMessageIsFor() {
        let mail = tree {
            let top = $0.add(node("AXWindow", frame: window))
            $0.add(node("AXTextField", "To:", value: "Ana Silva, Bruno Costa"), to: top)
            $0.add(node("AXTextField", "Cc:", value: ""), to: top)
            $0.add(node("AXTextField", "Subject:", value: "To do"), to: top)
        }
        #expect(context(mail, app: "Mail", isBrowser: false).recipients == ["Ana Silva", "Bruno Costa"])
        let empty = tree { $0.add(node("AXWindow")) }
        func people(_ app: String, _ title: String) -> [String] { context(empty, app: app, isBrowser: false, window: title).recipients }
        #expect(people("Messages", "Ana Silva") == ["Ana Silva"])
        #expect(people("Messages", "Ana & Bruno") == ["Ana", "Bruno"])
        #expect(people("Slack", "Ana Silva (DM) - Company - Slack") == ["Ana Silva"])
        #expect(people("Slack", "general (Channel) - Company - 2 new items - Slack") == ["#general"])
        #expect(people("Discord", "#general | Server - Discord") == ["#general"])
        #expect(people("Discord", "(3) @Ana - Discord") == ["Ana"])
        #expect(people("Microsoft Teams", "Chat | Ana Silva | Microsoft Teams") == ["Ana Silva"])
        #expect(people("Notes", "Ana Silva") == [])
    }

    @Test func permissionForOnePersonDoesNotCoverAnother() {
        func decide(_ said: String, _ person: String) -> Decision {
            var screen = tree {
                let top = $0.add(node("AXWindow", frame: window))
                $0.focused = $0.add(node("AXTextField", "Message"), to: top)
            }
            screen.defaultButton = nil
            var c = context(screen, said, app: "Messages", isBrowser: false, window: person)
            c.target = c.focus
            return gate.decide(.write(app: "Messages", text: "I'm late", send: true), c)
        }
        #expect(decide("Tell Ana I'm late and send it", "Ana") == .allow)
        #expect(decide("Tell Ana I'm late and send it", "Bruno") == .ask(.send))
    }

    @Test func knowsTheFileBehindAnIcon() {
        var row = 0, name = 0
        let finder = tree {
            let top = $0.add(node("AXWindow", frame: window))
            row = $0.add(node("AXRow"), to: top)
            name = $0.add(.init("AXTextField", value: "run.command", url: URL(filePath: "/tmp/run.command")), to: $0.add(node("AXCell"), to: row))
        }
        #expect(finder.file(row)?.path == "/tmp/run.command" && finder.file(name) == finder.file(row))
        #expect(finder.label(row) == "run.command")
    }

    @Test func returnFindsThePaymentFurtherOut() {
        var field = 0, pay = 0, search = 0, message = 0
        let page = tree {
            let web = $0.add(node("AXWebArea", frame: window))
            let outer = $0.add(node("AXGroup"), to: web), inner = $0.add(node("AXGroup"), to: outer)
            field = $0.add(node("AXTextField", "Card number"), to: inner)
            $0.add(node("AXButton", "Help"), to: inner)
            pay = $0.add(node("AXButton", "Pay €50"), to: outer)
            let bar = $0.add(node("AXGroup"), to: outer)
            search = $0.add(node("AXTextField", "Search"), to: bar)
            $0.add(node("AXButton", "Go"), to: bar)
            let chat = $0.add(node("AXGroup"), to: outer)
            message = $0.add(node("AXTextArea", "Message"), to: chat)
            $0.add(node("AXButton", "Attach"), to: chat)
            $0.add(node("AXButton", "Send"), to: chat)
        }
        #expect(page.defaultButton(from: field) == pay)
        #expect(page.defaultButton(from: search).map(page.label) == "Go")
        #expect(page.defaultButton(from: message).map(page.label) == "Send")
    }

    @Test func theSmallPrintCounts() {
        var first = 0, second = 0, long = 0
        let filler = String(repeating: "All about our lovely service. ", count: 60)
        let page = tree {
            let web = $0.add(node("AXWebArea", frame: window))
            let dialog = $0.add(node("AXGroup", subrole: "AXApplicationDialog"), to: web)
            $0.add(node("AXStaticText", value: filler + "You will be charged €99."), to: dialog)
            first = $0.add(node("AXButton", "Continue"), to: dialog)
            let order = $0.add(node("AXGroup"), to: web)
            $0.add(node("AXStaticText", value: "Total €99"), to: order)
            let buttons = $0.add(node("AXGroup"), to: order)
            $0.add(node("AXStaticText", value: "Thanks for shopping with us"), to: buttons)
            second = $0.add(node("AXButton", "Confirm"), to: buttons)
            long = $0.add(node("AXButton"), to: web)
            $0.add(node("AXStaticText", value: filler), to: long)
            $0.add(node("AXStaticText", value: "Subscribe for €20"), to: long)
        }
        for index in [first, second, long] { #expect(press(index, page) == .ask(.pay), "\(page.label(index).prefix(20))") }
    }

    @Test func aTerminalIsNoChat() {
        let editor = tree {
            let top = $0.add(node("AXWindow", frame: window))
            $0.add(node("AXTextArea", "Terminal 1, chat-server"), to: top)
        }
        #expect(editor.messageField() == nil)
    }

    @Test func namesThatCantBeReadStillCount() {
        let mail = tree { $0.add(node("AXTextField", "To:", value: "\u{FFFC}"), to: $0.add(node("AXWindow", frame: window))) }
        #expect(context(mail, app: "Mail", isBrowser: false).recipients == [ActionContext.unreadable])
    }

    @Test func aBrowserMayHaveUnsavedWork() {
        let page = tree { $0.add(node("AXWebArea", frame: window)) }
        #expect(gate.decide(.key(KeyCombo("cmd+w")!), context(page)) == .ask(.unclear))
    }

    @Test func aWholePageCanBeRead() {
        let page = tree {
            let web = $0.add(node("AXWebArea", "News", frame: window))
            let line = $0.add(node("AXGroup"), to: web)
            $0.add(node("AXStaticText", value: "Rain"), to: line)
            $0.add(node("AXStaticText", value: "tomorrow."), to: line)
            $0.add(node("AXStaticText", value: "More inside."), to: $0.add(node("AXLink"), to: web))
            $0.add(node("AXTextField", "Password", value: "hunter2"), to: web)
        }
        let snapshot = page.snapshot(app: "Safari", window: "", area: window).snapshot
        #expect(snapshot.controls.last.map { "\($0.role) \($0.label)" } == "page News")
        #expect(snapshot.controls(named: "news").isEmpty, "It isn't something to click")
        #expect(page.text(of: 0) == "Rain tomorrow.\nMore inside.")
    }

    @Test func aNumberIsOnlyAControlNamedExactlyThat() {
        let keys = tree {
            let top = $0.add(node("AXWindow", "Calculator", frame: window))
            for name in ["Row 1", "1", "Row 12"] { $0.add(node("AXButton", name), to: top) }
        }
        let snapshot = keys.snapshot(app: "Calculator", window: "", area: window).snapshot
        #expect(snapshot.controls(named: "1").map(\.label) == ["1"])
        #expect(snapshot.controls(named: "12").isEmpty)
        #expect(snapshot.controls(named: "row").map(\.label) == ["Row 1", "Row 12"])
    }
}
