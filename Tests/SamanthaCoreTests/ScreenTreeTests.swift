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
            $0.focused = $0.add(node("AXTextField", value: "amy", subrole: "AXSearchField"), to: top)
            $0.add(node("AXCheckBox", "Unread only", value: "1"), to: top)
            $0.add(node("AXButton", "Below the window", frame: CGRect(x: 0, y: 900, width: 80, height: 20)), to: top)
            let row = $0.add(node("AXRow"), to: top)
            $0.add(node("AXStaticText", value: "Lunch on Friday?"), to: $0.add(node("AXCell"), to: row))
        }
        let (snapshot, order) = screen.snapshot(app: "Mail", window: "Inbox", area: window)
        #expect(snapshot.controls.map { "\($0.number) \($0.role) \($0.label) \($0.value ?? "")" } == [
            "1 button Reply ", "2 search field  amy", "3 checkbox Unread only on", "4 row Lunch on Friday? ",
        ])
        #expect(snapshot.focused == 2)
        #expect(order.count == 4)
    }

    @Test func allTheTextInTheWindowIsDigestedSoAChangeShows() {
        func screen(_ step: String, below: String = "Below") -> Snapshot {
            tree {
                let top = $0.add(node("AXWindow", "Setup", frame: window))
                $0.add(node("AXStaticText", value: step), to: top)
                $0.add(node("AXButton", "Continue"), to: top)
                $0.add(node("AXStaticText", value: below, frame: CGRect(x: 0, y: 900, width: 80, height: 20)), to: top)
            }.snapshot(app: "Installer", window: "Setup", area: window).snapshot
        }
        #expect(screen("Step 1 of 3").text == screen("Step 2 of 3").text)
        #expect(screen("Step 1 of 3").textDigest != screen("Step 2 of 3").textDigest)
        #expect(screen("Step 1 of 3").textDigest == screen("Step 1 of 3", below: "Out of sight").textDigest)
    }

    @Test func whatMovesOnItsOwnIsNoChangeOnTheScreen() {
        func playing(_ at: String, title: String = "Song") -> Snapshot {
            tree {
                let top = $0.add(node("AXWindow", "Player", frame: window))
                $0.add(node("AXStaticText", value: title), to: top)
                $0.add(node("AXSlider", "Seek slider", value: at), to: top)
                $0.add(node("AXProgressIndicator", "Loading", value: at), to: top)
            }.snapshot(app: "Music", window: "Player", area: window).snapshot
        }
        #expect(playing("51.4%").textDigest == playing("51.8%").textDigest, "A playing track's slider or a progress bar moves by itself")
        #expect(playing("51.4%").textDigest != playing("51.4%", title: "Next song").textDigest)
    }

    @Test func aBusyPageLeavesRoomForTheBrowsersTabs() {
        let prices = Snapshot.maxControls * 5 / 2, tabs = Snapshot.maxControls / 2 + 2, room = Snapshot.maxControls - 1
        let screen = tree {
            let top = $0.add(node("AXWindow", "Prices", frame: window))
            $0.add(node("AXButton", "Back"), to: top)
            let page = $0.add(node("AXWebArea", "Prices", frame: window), to: top)
            for number in 1...prices { $0.add(node("AXLink", "Price \(number)"), to: page) }
            let strip = $0.add(node("AXTabGroup", frame: window), to: top)
            for number in 1...tabs { $0.add(node("AXRadioButton", "Tab \(number)", value: "0", subrole: "AXTabButton"), to: strip) }
        }
        let snapshot = screen.snapshot(app: "Brave Browser", window: "Prices", area: window).snapshot, labels = snapshot.controls.map(\.label)
        #expect(snapshot.controls.count == Snapshot.maxControls)
        #expect(labels.contains("Back") && labels.contains("Tab 1") && labels.contains("Tab \(room - room / 2 - 1)") && !labels.contains("Tab \(room - room / 2)"))
        #expect(labels.filter { $0.hasPrefix("Price ") }.count == room / 2)
        #expect(snapshot.controls.last?.role == Snapshot.page)
        #expect(snapshot.unlisted == 1 + prices + tabs - room)
        #expect(snapshot.count == 2 + prices + tabs)
    }

    @Test func eachControlSaysWhereItIsInThePicture() {
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            $0.add(node("AXButton", "Send", frame: CGRect(x: 100, y: 50, width: 40, height: 20)), to: top)
            $0.add(node("AXButton", "Off screen", frame: CGRect(x: 790, y: 590, width: 40, height: 40)), to: top)
        }
        let map = ScreenMap(area: window, scale: 2, longEdge: 1_600)
        let snapshot = screen.snapshot(app: "Mail", window: "", area: CGRect(x: 0, y: 0, width: 900, height: 700), map: map).snapshot
        #expect(snapshot.controls.map(\.at) == [.init(x: 240, y: 120), nil])
        #expect(Snapshot.line(snapshot.controls[0]) == "#1 button \"Send\" @240,120")
        #expect(screen.snapshot(app: "Mail", window: "", area: window).snapshot.controls.allSatisfy { $0.at == nil })
    }

    @Test func aSmallPageKeepsEverything() {
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            let page = $0.add(node("AXWebArea", "Shop", frame: window), to: top)
            for number in 1...30 { $0.add(node("AXLink", "Item \(number)"), to: page) }
            for number in 1...80 { $0.add(node("AXRadioButton", "Tab \(number)", subrole: "AXTabButton"), to: top) }
        }
        let snapshot = screen.snapshot(app: "Safari", window: "Shop", area: window).snapshot
        #expect(snapshot.controls.filter { $0.label.hasPrefix("Item ") }.count == 30)
        #expect(snapshot.controls.filter { $0.label.hasPrefix("Tab ") }.count == 80)
        #expect(snapshot.unlisted == 0 && snapshot.count == 111)
    }

    @Test func aPointOnAnEmptyStripFindsTheTabUnderIt() {
        var hit = 0, first = 0, card = 0, inside = 0
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            let strip = $0.add(node("AXTabGroup", frame: CGRect(x: 86, y: 33, width: 600, height: 40)), to: top)
            first = $0.add(node("AXRadioButton", "WhatsApp", subrole: "AXTabButton", frame: CGRect(x: 86, y: 33, width: 38, height: 40)), to: strip)
            $0.add(node("AXRadioButton", "Gmail", subrole: "AXTabButton", frame: CGRect(x: 124, y: 33, width: 38, height: 40)), to: strip)
            hit = $0.add(node("AXGroup", frame: CGRect(x: 86, y: 33, width: 600, height: 40)), to: top)
            $0.add(node("AXButton", "Far away", frame: CGRect(x: 90, y: 300, width: 38, height: 40)), to: top)
            card = $0.add(node("AXGroup", frame: CGRect(x: 0, y: 200, width: 400, height: 200)), to: top)
            inside = $0.add(node("AXButton", "Inside", frame: CGRect(x: 10, y: 210, width: 60, height: 30)), to: card)
            $0.add(node("AXButton", "Beside", frame: CGRect(x: 5, y: 205, width: 20, height: 20)), to: top)
        }
        #expect(screen.control(at: CGPoint(x: 100, y: 50), inside: hit) == first)
        #expect(screen.control(at: CGPoint(x: 100, y: 310), inside: hit) == nil)
        #expect(screen.control(at: CGPoint(x: 15, y: 215), inside: card) == inside)
    }

    @Test func aClickAtASpotIsToldWhatItHit() {
        var hits: [Int] = []
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            hits.append($0.add(node("AXStaticText", value: "Ready"), to: top))
            hits.append($0.add(node("AXScrollArea"), to: top))
            hits.append($0.add(node("AXRow", "Amy"), to: top))
            let page = $0.add(node("AXWebArea", "Talks", frame: window), to: top)
            hits.append(page)
            let link = $0.add(node("AXLink"), to: page)
            hits.append($0.add(node("AXStaticText", value: "How to rest"), to: link))
            hits.append($0.add(node("AXImage"), to: page))
            hits.append($0.add(node("AXStaticText", value: "One night in three people sleep badly"), to: page))
            hits.append($0.add(node("AXGroup"), to: page))
            hits.append($0.add(node("AXTextField", "Search", value: "my words"), to: page))
            hits.append($0.add(.init("AXTextField", subrole: "AXSecureTextField", description: "Password", value: "hunter2", frame: seen), to: page))
        }
        #expect(hits.map(screen.landing) == [
            #"on text "Ready""#, "on a spot with no name", #"on row "Amy""#, "on \(Snapshot.page) \"Talks\"", #"on link "How to rest""#,
            "on an image, which is no link or button", #"on text "One night in three people sleep badly", which is no link or button"#,
            "on a group", #"on text field "Search""#, #"on text field "Password""#,
        ])
    }

    @Test func aLayerOnAWebPageIsNeverTakenForTheLinkUnderIt() {
        var layer = 0
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            let page = $0.add(node("AXWebArea", "Shop", frame: window), to: top)
            $0.add(node("AXLink", "Read more", frame: CGRect(x: 100, y: 200, width: 80, height: 20)), to: page)
            layer = $0.add(node("AXGroup", frame: window), to: page)
        }
        #expect(screen.control(at: CGPoint(x: 120, y: 210), inside: layer) == nil)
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

    @Test func findSearchesEveryControlAlsoThoseNotListed() {
        let screen = tree {
            let top = $0.add(node("AXWindow", "Chat", frame: window))
            for number in 1...(Snapshot.maxControls * 2) { $0.add(node("AXButton", "Reply \(number)"), to: top) }
            $0.add(node("AXTextArea", "Message input"), to: top)
            $0.add(node("AXStaticText", "message history"), to: top)
            $0.add(node("AXButton", "Send"), to: top)
            $0.add(node("AXWebArea", "Shop"), to: top)
        }
        let listed = screen.snapshot(app: "Chat", window: "Chat", area: window).snapshot.controls.map(\.label)
        #expect(!listed.contains("Message input"))
        #expect(screen.controls(matching: "message").map(screen.label) == ["Message input"])
        #expect(screen.controls(matching: "MESSAGE input").map(screen.label) == ["Message input"])
        #expect(screen.controls(matching: "send").map(screen.label) == ["Send"])
        #expect(screen.controls(matching: "shop").map(screen.label) == ["Shop"], "A web page is found by its title, so it can be read")
        #expect(screen.controls(matching: "Reply 1999").count == 1)
        #expect(screen.controls(matching: "nothing like it").isEmpty && screen.controls(matching: " ").isEmpty)
        #expect(screen.controls(matching: "to").isEmpty, "Words match from their start, never inside another word or the role")
        #expect(screen.controls(matching: "mess inp").map(screen.label) == ["Message input"])
        let music = tree {
            let bar = $0.add(node("AXGroup", subrole: "AXLandmarkSearch"), to: $0.add(node("AXWebArea", frame: window)))
            $0.add(node("AXButton", "Search"), to: bar)
            $0.add(node("AXComboBox", "What do you want to play?"), to: bar)
            $0.add(node("AXTextField", "Name"))
        }
        #expect(music.controls(matching: "search").map(music.label) == ["Search", "What do you want to play?"], "A search box is found whatever its label")
    }

    @Test func buttonsWithTheSameNameAreToldApartByTheTextBesideThem() {
        let rows = tree {
            let list = $0.add(node("AXList"), to: $0.add(node("AXWindow", "Files", frame: window)))
            for name in ["Invoice March", "Al"] {
                let row = $0.add(node("AXGroup"), to: list)
                $0.add(node("AXStaticText", value: name), to: row)
                $0.add(node("AXButton", "Delete"), to: $0.add(node("AXGroup"), to: row))
            }
            $0.add(node("AXButton", "Delete all"), to: list)
        }
        func near(_ screen: ScreenTree, _ words: String) -> [String?] {
            let found = screen.controls(matching: words), texts = screen.textsApart(found)
            return found.map { texts[$0] }
        }
        #expect(near(rows, "delete") == ["Invoice March", "Al", nil], "A name of its own needs no more")
        #expect(near(rows, "delete all") == [nil])
        let plans = tree {
            let page = $0.add(node("AXWebArea", "Plans", frame: window))
            for (name, price) in [("Basic", "5 a month"), ("Pro", "9 a month")] {
                $0.add(node("AXHeading", name), to: page)
                $0.add(node("AXStaticText", value: price), to: $0.add(node("AXGroup"), to: page))
                $0.add(node("AXButton", "Choose"), to: page)
            }
            $0.add(node("AXButton", "Choose"), to: page)
        }
        #expect(near(plans, "choose") == ["Basic 5 a month", "Pro 9 a month", ""], "Nothing stands between the last two")
        #expect(Snapshot.line(.init(4, "button", "Delete", at: .init(x: 7, y: 9), near: "Invoice March")) == #"#4 button "Delete" near "Invoice March" @7,9"#)
    }

    @Test func aWindowReadOnlyInPartSaysSo() {
        var screen = tree { $0.add(node("AXWindow", "Notes", frame: window)) }
        #expect(!screen.snapshot(app: "Notes", window: "Notes", area: window).snapshot.text.contains(Snapshot.partial))
        screen.isWhole = false
        #expect(screen.snapshot(app: "Notes", window: "Notes", area: window).snapshot.text.contains(Snapshot.partial))
    }

    @Test func keepsTheFocusedFieldWhenThereIsTooMuch() {
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            for number in 1...(Snapshot.maxControls * 5 / 2) { $0.add(node("AXButton", "Button \(number)"), to: top) }
            $0.focused = $0.add(node("AXTextArea", "Message"), to: top)
        }
        let (snapshot, order) = screen.snapshot(app: "", window: "", area: window)
        #expect(snapshot.controls.count == Snapshot.maxControls && order.count == Snapshot.maxControls)
        #expect(snapshot.controls.last?.label == "Message" && snapshot.focused == Snapshot.maxControls)
    }

    @Test func theScreenNamesOnlyTheFocusedControl() {
        let screen = tree {
            let top = $0.add(node("AXWindow", frame: window))
            for number in 1...20 { $0.add(node("AXButton", "Button \(number)"), to: top) }
            $0.focused = $0.add(node("AXTextArea", "Message"), to: top)
        }
        let snapshot = screen.snapshot(app: "Mail", window: "New", area: window).snapshot
        #expect(snapshot.controls.count == 21)
        #expect(snapshot.text.hasSuffix("\nControls: get their numbers with find\n#21 text area \"Message\" focused"))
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

    @Test func anIconDrawnByAFontHasNoName() {
        var icon = 0
        let page = tree {
            let top = $0.add(node("AXWebArea", frame: window))
            $0.add(node("AXTextField", "Search videos"), to: top)
            icon = $0.add(node("AXButton", "\u{E938}"), to: top)
        }
        #expect(page.label(icon) == "")
        #expect(page.snapshot(app: "Safari", window: "", area: window).snapshot.controls.contains { $0.role == "button" && $0.label.isEmpty })
        var c = context(page, "Search for videos")
        c.target = page.pressedTarget(page.pressed(icon))
        #expect(gate.decide(.press(control: 1), c) == .allow)
    }

    @Test func anAppInTheDockIsNamedLikeOpeningIt() {
        var safari = 0, folder = 0, window = 0, script = 0, trash = 0
        let dock = tree {
            let list = $0.add(node("AXList", frame: seen))
            safari = $0.add(node("AXDockItem", "Safari", subrole: "AXApplicationDockItem"), to: list)
            folder = $0.add(node("AXDockItem", "Downloads", subrole: "AXFolderDockItem"), to: list)
            window = $0.add(node("AXDockItem", "Notes", subrole: "AXMinimizedWindowDockItem"), to: list)
            script = $0.add(node("AXDockItem", "install.command", subrole: "AXDocumentDockItem"), to: list)
            trash = $0.add(node("AXDockItem", "Trash", subrole: "AXTrashDockItem"), to: list)
        }
        func click(_ index: Int) -> Decision {
            var c = context(dock, "Open Safari", app: "Dock", isBrowser: false)
            c.target = dock.pressedTarget(dock.pressed(index))
            return gate.decide(.click(x: 5, y: 5, .left), c)
        }
        #expect(dock.pressedTarget(dock.pressed(safari))?.label == "Safari")
        #expect([safari, folder, window].map(click) == [.allow, .allow, .allow])
        #expect([script, trash].map(click) == [.ask(.command), .allow])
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

    private func click(_ index: Int, at spot: CGPoint?, _ tree: ScreenTree, _ said: String = "Play some famous Thai songs") -> Decision {
        var c = context(tree, said)
        c.target = tree.pressedTarget(tree.pressed(index), at: spot)
        return gate.decide(spot == nil ? .press(control: 1) : .click(x: 1, y: 1, .left), c)
    }

    private static let page = CGRect(x: 0, y: 0, width: 1200, height: 800)

    @Test func anEmptySpotIsJudgedByWhatIsUnderItNotByTheWholePage() {
        var backdrop = 0
        let screen = tree {
            let web = $0.add(node("AXWebArea", frame: Self.page))
            let app = $0.add(node("AXGroup", frame: Self.page), to: web)
            let side = $0.add(node("AXGroup", frame: CGRect(x: 0, y: 40, width: 240, height: 760)), to: app)
            $0.add(node("AXStaticText", value: "Clear filters", frame: CGRect(x: 16, y: 60, width: 90, height: 20)), to: side)
            $0.add(node("AXStaticText", value: "Your playlists and saved songs", frame: CGRect(x: 16, y: 90, width: 200, height: 20)), to: side)
            let list = $0.add(node("AXGroup", frame: CGRect(x: 400, y: 60, width: 460, height: 300)), to: app)
            let row = $0.add(node("AXRow", frame: CGRect(x: 408, y: 70, width: 444, height: 60)), to: list)
            $0.add(node("AXStaticText", value: "Famous Thai songs", frame: CGRect(x: 470, y: 80, width: 200, height: 20)), to: row)
            backdrop = $0.add(node("AXGroup", frame: CGRect(x: 8, y: 48, width: 1184, height: 744)), to: $0.add(node("AXGroup", frame: Self.page), to: app))
        }
        #expect(click(backdrop, at: CGPoint(x: 600, y: 112), screen) == .allow, "Over a suggestion")
        #expect(click(backdrop, at: CGPoint(x: 1000, y: 600), screen) == .allow, "Over nothing at all")
        #expect(screen.target(backdrop, at: CGPoint(x: 600, y: 112)).nearby == "Famous Thai songs")
        #expect(!screen.target(backdrop, at: CGPoint(x: 1000, y: 600)).nearby.contains("Clear filters"))
    }

    @Test func wordsAtOrRightNextToAClickStillAsk() {
        var delete = 0, trash = 0, icon = 0, cart = 0
        let screen = tree {
            let web = $0.add(node("AXWebArea", frame: Self.page))
            let app = $0.add(node("AXGroup", frame: Self.page), to: web)
            $0.add(node("AXStaticText", value: "Your songs and saved albums", frame: CGRect(x: 16, y: 16, width: 200, height: 20)), to: app)
            delete = $0.add(node("AXButton", "Delete", frame: CGRect(x: 20, y: 100, width: 80, height: 24)), to: app)
            trash = $0.add(node("AXButton", frame: CGRect(x: 120, y: 100, width: 80, height: 24)), to: app)
            $0.add(node("AXStaticText", value: "Delete", frame: CGRect(x: 130, y: 104, width: 50, height: 16)), to: trash)
            let pay = $0.add(node("AXGroup", frame: CGRect(x: 300, y: 100, width: 140, height: 30)), to: app)
            $0.add(node("AXStaticText", value: "Pay €20", frame: CGRect(x: 304, y: 105, width: 60, height: 20)), to: pay)
            icon = $0.add(node("AXButton", frame: CGRect(x: 400, y: 103, width: 24, height: 24)), to: pay)
            let order = $0.add(node("AXGroup", frame: CGRect(x: 300, y: 200, width: 300, height: 80)), to: app)
            $0.add(node("AXStaticText", value: "Remove everything in your cart", frame: CGRect(x: 304, y: 205, width: 260, height: 20)), to: order)
            cart = $0.add(node("AXButton", frame: CGRect(x: 304, y: 240, width: 24, height: 24)), to: order)
        }
        #expect(click(delete, at: CGPoint(x: 60, y: 112), screen) == .ask(.erase), "Its own label")
        #expect(click(trash, at: CGPoint(x: 160, y: 112), screen) == .ask(.erase), "Its own text")
        #expect(click(icon, at: CGPoint(x: 412, y: 115), screen) == .ask(.pay), "A price right beside it")
        #expect(click(icon, at: nil, screen) == .ask(.pay), "Pressed by number")
        #expect(click(cart, at: CGPoint(x: 316, y: 252), screen) == .ask(.erase), "A warning in its own small group")
    }

    private func card(clicking index: Int, _ tree: ScreenTree, _ action: Action = .click(x: 1, y: 1, .left), app: String = "Safari", risk: Risk = .pay, _ change: (inout ActionContext) -> Void = { _ in }) -> Question {
        var c = context(tree, "Play the video of Amy", app: app, isBrowser: tree.hasPage)
        c.target = tree.pressedTarget(tree.pressed(index), at: CGPoint(x: 290, y: 240))
        change(&c)
        return Question(about: action, risk, c)
    }

    @Test func aCardForAClickThatOnlyFoundABoxIsNameless() {
        var picture = 0, main = 0, title = 0, chip = 0, held = 0, pane = 0
        let screen = tree {
            let web = $0.add(node("AXWebArea", frame: Self.page))
            main = $0.add(node("AXGroup", subrole: "AXLandmarkMain", frame: Self.page), to: web)
            picture = $0.add(node("AXGroup", frame: CGRect(x: 40, y: 100, width: 500, height: 280)), to: main)
            title = $0.add(node("AXLink", about: "Amy sings in the garden", frame: CGRect(x: 556, y: 100, width: 540, height: 26)), to: main)
            $0.add(node("AXStaticText", value: "Subscribe for more songs", frame: CGRect(x: 556, y: 200, width: 420, height: 14)), to: main)
            chip = $0.add(node("AXGroup", frame: CGRect(x: 900, y: 20, width: 100, height: 30)), to: main)
            $0.add(node("AXStaticText", value: "Buy now", frame: CGRect(x: 910, y: 26, width: 80, height: 16)), to: chip)
            held = $0.add(node("AXGroup", about: "Order summary", frame: CGRect(x: 600, y: 400, width: 300, height: 200)), to: main)
            $0.add(node("AXButton", "Pay", frame: CGRect(x: 610, y: 560, width: 60, height: 24)), to: held)
        }
        let native = tree {
            let top = $0.add(node("AXWindow", "Library", frame: Self.page))
            pane = $0.add(node("AXGroup", frame: CGRect(x: 0, y: 40, width: 900, height: 700)), to: top)
            $0.add(node("AXStaticText", value: "Remove from your library"), to: pane)
            $0.add(node("AXButton", "Shuffle"), to: pane)
        }
        #expect(card(clicking: picture, screen).isNameless, "Chromium keeps the empty box around a picture")
        #expect(card(clicking: main, screen).isNameless, "WebKit drops it, and the click finds the page's whole main part")
        #expect(card(clicking: pane, native, app: "Records").isNameless, "A pane of a window")
        #expect(card(clicking: picture, screen) { $0.target = nil }.isNameless, "A drawing with nothing to read")
        #expect(!card(clicking: title, screen).isNameless)
        #expect(!card(clicking: chip, screen).isNameless, "A box drawn as a button is named by its only text")
        #expect(!card(clicking: held, screen).isNameless, "A box with a name of its own")
        #expect(!card(clicking: picture, screen, .press(control: 3)).isNameless, "A numbered control was chosen, not found under a spot")
        #expect(!card(clicking: picture, screen, .drag(fromX: 1, fromY: 1, toX: 9, toY: 9)).isNameless, "A drag has no number to use instead")
        #expect(!card(clicking: picture, screen, risk: .erase) { $0.selection = .init("Taxes", count: 2) }.isNameless, "It names what is selected")
    }

    @Test func aNamedLinkWithAnAddressOfItsOwnOpensAPage() {
        func opens(_ role: String, _ address: String?, title: String = "Read on", app: Bool = false) -> Bool {
            var link = 0
            let screen = tree {
                let top = $0.add(app ? node("AXWindow") : .init("AXWebArea", frame: Self.page, url: URL(string: "https://news.example/today?p=1#top")))
                link = $0.add(.init(role, title: title, frame: seen, url: address.flatMap(URL.init)), to: top)
            }
            return screen.target(link).opensPage
        }
        #expect(opens("AXLink", "https://news.example/story"))
        #expect(opens("AXLink", "https://news.example/today?p=2"))
        #expect(opens("AXLink", "http://other.example"))
        #expect(opens("AXLink", "https://news.example", app: true), "A link in a letter")
        #expect(!opens("AXLink", "https://news.example/today?p=1#"), "Its page runs a script on a press")
        #expect(!opens("AXLink", "https://news.example/today?p=1#more"))
        #expect(!opens("AXLink", "javascript:buy()"))
        #expect(!opens("AXLink", "mailto:amy@example.org"))
        #expect(!opens("AXLink", nil))
        #expect(!opens("AXButton", "https://news.example/story"))
        #expect(!opens("AXLink", "https://news.example/story", title: ""), "Nothing says where it leads")
    }

    @Test func aCardToSendSaysWhatOrToWhom() {
        let mail = ActionContext(.ai, said: "Send it", app: "Mail")
        func isNameless(_ change: (inout ActionContext) -> Void) -> Bool {
            var c = mail
            c.target = .init("group", "")
            change(&c)
            return Question(about: .click(x: 1, y: 1, .left), .send, c).isNameless
        }
        #expect(isNameless { _ in })
        #expect(!isNameless { $0.recipients = ["Amy"] })
        #expect(!isNameless { $0.sentBefore = true })
        #expect(!isNameless {
            $0.focus = .init("text area", "Message")
            $0.focus?.value = "See you at seven"
        })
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

    @Test func returnInASearchFieldDoesntPressTheButtonThatEmptiesIt() {
        func press(_ field: String, beside buttons: [String]) -> Decision {
            var page = tree {
                let web = $0.add(node("AXWebArea", frame: window))
                $0.add(node("AXButton", "Upload"), to: web)
                let form = $0.add(node("AXGroup"), to: web)
                $0.add(node("AXTextField", field, value: "linux"), to: form)
                for button in buttons { $0.add(node("AXButton", button), to: form) }
            }
            page.focused = page.nodes.firstIndex { $0.role == "AXTextField" }
            return gate.decide(.key(KeyCombo("return")!), context(page, "Search for linux"))
        }
        for field in ["Search", "Find a film", "Filter by name"] {
            for clear in ["Clear", "clear", "Reset"] { #expect(press(field, beside: [clear]) == .allow, "\(field), \(clear)") }
            #expect(press(field, beside: ["Clear", "Search"]) == .allow, "\(field)")
            #expect(press(field, beside: ["Clear", "Delete all"]) == .ask(.erase), "\(field) beside a button that deletes")
            #expect(press(field, beside: ["Clear history"]) == .ask(.erase), "\(field) beside a button that empties more than the field")
        }
        #expect(press("Name", beside: ["Clear"]) == .ask(.erase), "Any other form")
    }

    @Test func returnWithTheWholePageInFocusIsTurnedBackWithoutAQuestion() {
        func press(_ focus: String, _ label: String = "", inDialog: Bool = false, by origin: ActionContext.Origin = .ai) -> Decision {
            var page = tree {
                let web = $0.add(node("AXWebArea", frame: window))
                let box = $0.add(node("AXGroup", label, subrole: inDialog ? "AXApplicationDialog" : ""), to: web)
                $0.add(node("AXLink", "Skip to main content"), to: box)
                $0.add(node("AXLink", "Donate"), to: box)
                $0.add(node("AXTextField", "Search books"), to: box)
                $0.add(node("AXButton", inDialog ? "Delete project" : "Go!"), to: box)
            }
            page.focused = page.nodes.firstIndex { $0.role == focus }
            var c = context(page, "Find books about whales")
            if origin == .user { c = ActionContext(.user, said: "Press return", app: "Google Chrome", isBrowser: true, window: "", page: nil, tree: page) }
            return gate.decide(.key(KeyCombo("return")!), c)
        }
        for focus in ["AXWebArea", "AXGroup"] {
            guard case .refuse(let why) = press(focus) else { Issue.record("\(focus): \(press(focus))"); continue }
            #expect(why.contains("click"), "She learns what to do instead")
            #expect(press(focus, by: .user) == .allow, "\(focus), asked for by the user")
        }
        var music = tree { $0.add(node("AXButton", "Go!"), to: $0.add(node("AXGroup"), to: $0.add(node("AXWindow")))) }
        music.focused = 1
        #expect(gate.decide(.key(KeyCombo("return")!), context(music, app: "Music", isBrowser: false)) == .ask(.unclear), "An app's own box may take Return")
        #expect(press("AXGroup", inDialog: true) == .ask(.erase), "A dialog's own button takes Return")
        #expect(press("AXGroup", "Donate now") == .ask(.pay), "A box with a name may be a button")
    }

    @Test func returnInASearchAreaIgnoresTheRestOfThePage() {
        func search(_ box: String, _ area: String = "AXLandmarkSearch", beside buttons: [String] = ["Search", "Clear search field", "Browse"], inDialog: Bool = false) -> (page: ScreenTree, box: Int) {
            var found = 0
            var page = tree {
                let web = $0.add(node("AXWebArea", frame: window))
                let main = $0.add(node("AXGroup"), to: web)
                $0.add(node("AXButton", "Remove Sounds of the Ocean from Your Library"), to: $0.add(node("AXGroup"), to: main))
                var bar = $0.add(node("AXGroup", subrole: area), to: $0.add(node("AXGroup"), to: main))
                if inDialog { bar = $0.add(node("AXGroup", subrole: "AXApplicationDialog"), to: bar) }
                found = $0.add(node(box, "What do you want to play?", value: "Moon Song"), to: bar)
                for button in buttons { $0.add(node("AXButton", button), to: $0.add(node("AXGroup"), to: bar)) }
            }
            page.focused = found
            return (page, found)
        }
        func press(_ found: (page: ScreenTree, box: Int)) -> Decision {
            gate.decide(.key(KeyCombo("return")!), context(found.page, "Play a recent song", app: "Spotify", isBrowser: false))
        }
        for box in ["AXComboBox", "AXTextField"] {
            #expect(search(box).page.role(search(box).box) == "search field")
            #expect(press(search(box)) == .allow, "\(box)")
            #expect(press(search(box, beside: ["Delete all songs"])) == .ask(.erase), "\(box) with a deleting button in its own area")
            #expect(press(search(box, "")) == .ask(.erase), "\(box) outside a search area")
        }
        #expect(search("AXTextArea").page.role(search("AXTextArea").box) == "text area")
        #expect(search("AXComboBox", inDialog: true).page.role(search("AXComboBox", inDialog: true).box) == "combo box", "A dialog inside it is not a search")
        let secret = tree { $0.add(node("AXTextField", "Password", subrole: "AXSecureTextField"), to: $0.add(node("AXGroup", subrole: "AXLandmarkSearch"))) }
        #expect(secret.role(1) == "text field" && secret.target(1).isSecure)
    }

    @Test func returnOnASuggestionChoosesItAndNothingElse() {
        func press(_ role: String, _ title: String, among other: String = "Remove Sounds of the Ocean from Your Library", inDialog: Bool = false) -> Decision {
            let page = tree {
                let web = $0.add(node("AXWebArea", frame: window))
                let main = $0.add(node("AXGroup", subrole: inDialog ? "AXApplicationDialog" : ""), to: web)
                $0.add(node("AXButton", other), to: $0.add(node("AXGroup"), to: main))
                let list = $0.add(node("AXList"), to: $0.add(node("AXGroup"), to: main))
                $0.focused = $0.add(node(role, title, value: role == "AXStaticText" ? title : nil), to: list)
            }
            return gate.decide(.key(KeyCombo("return")!), context(page, "Play a recent song", app: "Spotify", isBrowser: false))
        }
        for role in ["AXStaticText", "AXRow", "AXLink", "AXButton"] {
            #expect(press(role, "The Moon Song") == .allow, "\(role)")
            #expect(press(role, "Delete issue") == .ask(.erase), "\(role) that deletes")
        }
        #expect(press("AXGroup", "", among: "Delete account", inDialog: true) == .ask(.erase), "A dialog may press its button from anywhere in it")
        for role in ["AXTextField", "AXCheckBox", "AXPopUpButton"] {
            #expect(press(role, "Name", among: "Delete account") == .ask(.erase), "\(role) of a form")
        }
    }

    @Test func returnInASearchBoxNeverPressesTheButtonOfASuggestion() {
        func press(_ button: String, near text: String, inARow: Bool) -> Decision {
            let page = tree {
                let web = $0.add(node("AXWebArea", frame: window))
                let area = $0.add(node("AXGroup", subrole: "AXLandmarkSearch"), to: web)
                $0.focused = $0.add(node("AXComboBox", "What are you looking for?"), to: area)
                let place = inARow ? $0.add(node("AXRow"), to: $0.add(node("AXTable"), to: $0.add(node("AXList"), to: area))) : area
                $0.add(node("AXStaticText", text, value: text), to: place)
                $0.add(node("AXButton", button), to: inARow ? $0.add(node("AXCell"), to: place) : place)
            }
            return gate.decide(.key(KeyCombo("return")!), context(page, "Look for a song", app: "Songs", isBrowser: false))
        }
        #expect(press("OK", near: "Delete all your songs", inARow: true) == .allow, "It belongs to a suggestion")
        #expect(press("OK", near: "Delete all your songs", inARow: false) == .ask(.erase), "It may be the form's own button")
        #expect(press("Delete all songs", near: "", inARow: true) == .ask(.erase), "A button that says it deletes always counts")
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
            $0.add(node("AXTextField", "To:", value: "Amy Silva, Bruno Costa"), to: top)
            $0.add(node("AXTextField", "Cc:", value: ""), to: top)
            $0.add(node("AXTextField", "Subject:", value: "To do"), to: top)
        }
        #expect(context(mail, app: "Mail", isBrowser: false).recipients == ["Amy Silva", "Bruno Costa"])
        let empty = tree { $0.add(node("AXWindow")) }
        func people(_ app: String, _ title: String) -> [String] { context(empty, app: app, isBrowser: false, window: title).recipients }
        #expect(people("Messages", "Amy Silva") == ["Amy Silva"])
        #expect(people("Messages", "Amy & Bruno") == ["Amy", "Bruno"])
        #expect(people("Slack", "Amy Silva (DM) - Company - Slack") == ["Amy Silva"])
        #expect(people("Slack", "general (Channel) - Company - 2 new items - Slack") == ["#general"])
        #expect(people("Discord", "#general | Server - Discord") == ["#general"])
        #expect(people("Discord", "(3) @Amy - Discord") == ["Amy"])
        #expect(people("Microsoft Teams", "Chat | Amy Silva | Microsoft Teams") == ["Amy Silva"])
        #expect(people("Notes", "Amy Silva") == [])
    }

    @Test(arguments: [
        ("Type a message to Amy Silva", ["Amy Silva"]), ("Type a message to mum", ["mum"]), ("Type to Amy", ["Amy"]), ("Reply to Bruno", ["Bruno"]), ("Message to Amy Silva", ["Amy Silva"]),
        ("Message Amy", ["Amy"]), ("Message @bruno", ["@bruno"]), ("Message #general", ["#general"]), ("Message Amy & Bruno", ["Amy", "Bruno"]), ("Type a message to 🌸", []),
        ("Type a message", []), ("Message", []), ("Message Body", []), ("Message (optional)", []), ("Message text", []), ("Write a message here", []), ("Search", []), ("Comment", []),
    ] as [(String, [String])]) func aMessageFieldCanSayWhoItIsFor(_ label: String, _ people: [String]) {
        let page = tree {
            let web = $0.add(.init("AXWebArea", frame: window, url: URL(string: "https://chat.example")), to: $0.add(node("AXWindow", "Chat", frame: window)))
            $0.add(node("AXStaticText", value: "Type a message to Dana"), to: web)
            $0.add(node("AXTextArea", label, frame: CGRect(x: 300, y: 500, width: 400, height: 40)), to: web)
        }
        #expect(context(page).recipients == people)
    }

    @Test(arguments: [("Type a message to Amy", "Type a message"), ("Type a message", "Message Amy"), ("Message Amy", "Message Amy")])
    func aMessageFieldWithTwoNamesIsStillForOnePerson(_ label: String, _ placeholder: String) {
        let page = tree {
            let web = $0.add(.init("AXWebArea", frame: window, url: URL(string: "https://chat.example")), to: $0.add(node("AXWindow", "Chat", frame: window)))
            var field = node("AXTextArea", label, frame: CGRect(x: 300, y: 500, width: 400, height: 40))
            field.placeholder = placeholder
            $0.add(field, to: web)
        }
        #expect(context(page).recipients == ["Amy"])
    }

    @Test func sheIsToldWhenMacOSIsAsking() {
        var seen = Snapshot(app: "Notes", window: "Notes")
        #expect(!seen.text.contains("only you can answer"))
        seen.isMacAsking = true
        #expect(seen.text.contains("only you can answer"))
    }

    @Test func twoOpenChatsNameBoth() {
        let page = tree {
            let web = $0.add(.init("AXWebArea", frame: window, url: URL(string: "https://social.example")), to: $0.add(node("AXWindow", "Home", frame: window)))
            for (label, x) in [("Message Amy", 100.0), ("Message Bruno", 400), ("Message Amy", 700)] { $0.add(node("AXTextArea", label, frame: CGRect(x: x, y: 500, width: 200, height: 40)), to: web) }
        }
        #expect(context(page).recipients == ["Amy", "Bruno"])
        var asked = context(page)
        (asked.origin, asked.said, asked.target) = (.ai, "Tell Amy I'm late and send it", .init("button", "Send"))
        #expect(gate.decide(.press(control: 1), asked) == .ask(.send))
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
