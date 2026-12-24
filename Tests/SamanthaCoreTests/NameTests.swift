import CoreGraphics
import Foundation
import Testing

@testable import SamanthaCore

@Suite struct NameTests {
    private let apps = [
        "Google Chrome", "Google Chrome Canary", "Safari", "Visual Studio Code", "Microsoft Word", "Notes", "FaceTime", "zoom.us", "System Settings",
        "Claude", "Grok", "Music", "Messages", "Numbers", "Xcode",
    ]
    private let home = URL(filePath: "/tmp/home", directoryHint: .isDirectory)

    @Test(arguments: [
        ("Chrome", "Google Chrome"), ("google chrome", "Google Chrome"), ("Word", "Microsoft Word"), ("face time", "FaceTime"), ("VS Code", "Visual Studio Code"),
        ("Zoom", "zoom.us"), ("settings", "System Settings"), ("safari", "Safari"), ("Notes", "Notes"), ("Google", nil), ("Microsoft", nil), ("Figma", nil), ("", nil), ("no", nil),
    ] as [(String, String?)]) func findsTheAppSomeoneMeans(_ spoken: String, _ name: String?) {
        #expect(NamedApp.match(spoken, in: apps) == name)
    }

    @Test(arguments: [
        ("Open up Safari and go to YouTube and search for a puppy video", "Safari"), ("Find the Benfica game on YouTube", nil),
        ("Search this in Chrome", "Google Chrome"), ("Open Brave and look up the weather", "Brave Browser"), ("Compare Safari with Chrome", nil),
        ("Look up Safari Technology Preview", "Safari Technology Preview"), ("Go to google", nil),
    ] as [(String, String?)]) func findsTheBrowserARequestNames(_ said: String, _ browser: String?) {
        let browsers = ["Safari", "Google Chrome", "Brave Browser", "Firefox", "Safari Technology Preview"]
        #expect(NamedApp.mentioned(in: said, among: browsers) == browser)
    }

    @Test func opensWhatTheNameMeansHere() {
        func open(_ name: String) -> Opening? { Opening(name, apps: apps, home: home) }
        #expect(open("Chrome") == .app("Google Chrome"))
        #expect(open("music") == .app("Music"), "The app comes before the folder")
        #expect(open("Downloads") == .folder(home.appending(path: "Downloads", directoryHint: .isDirectory)))
        #expect(open("YouTube") == .website(URL(string: "https://youtube.com")!))
        #expect(open("Gmail") == .website(URL(string: "https://mail.google.com")!))
        #expect(open("github.com") == .website(URL(string: "https://github.com")!))
        #expect(open("Figma") == nil)
        #expect(open("WhatsApp") == .website(URL(string: "https://web.whatsapp.com")!), "The gate asks before a website stands in for an app")
        #expect(open("web.whatsapp.com") == .website(URL(string: "https://web.whatsapp.com")!))
    }

    private static let misheard = [
        ("Ghostie", "Ghostty"), ("handbreak", "HandBrake"), ("hand break", "HandBrake"), ("garage bend", "GarageBand"), ("DeVinci Resolve", "DaVinci Resolve"),
        ("DeVince I Resolve", "DaVinci Resolve"), ("PixelMater Pro", "Pixelmator Pro"), ("iterme", "iTerm"),
    ]
    private static let installed = Set(misheard.map(\.1)).sorted() + [
        "1Password", "Blender", "Books", "Calendar", "Clock", "Contacts", "FaceTime", "Finder", "Keynote", "Linear", "Mail", "Maps", "Messages", "Microsoft Word", "Notes", "Notion", "Numbers",
        "Pages", "Photos", "Preview", "Reminders", "Session", "Sketch", "Steam", "Stocks", "Things", "Tips", "Visual Studio Code", "Warp", "Weather", "Xcode",
    ]

    @Test(arguments: misheard) func opensTheAppThatSoundsTheSame(_ heard: String, _ app: String) {
        #expect(Opening(heard, apps: Self.installed, home: home) == .app(app))
        #expect(Opening(heard, apps: Self.installed.filter { $0 != app }, home: home) == nil, "Not installed")
        #expect(NamedApp.match(heard, in: Self.installed) == nil, "Writing in an app and arranging it need its own name")
    }

    @Test func aSoundNeverBeatsWhatTheNameMeans() {
        func open(_ name: String, _ apps: String...) -> Opening? { Opening(name, apps: apps, home: home) }
        #expect(open("garage bend", "GarageBand", "Garage Bond") == nil, "Two could be meant")
        #expect(open("hand break", "HandBrake", "Hand Break") == .app("Hand Break"))
        #expect(open("Documents", "Dokuments") == .folder(home.appending(path: "Documents", directoryHint: .isDirectory)))
        #expect(open("Facebook", "Facebock") == .website(URL(string: "https://facebook.com")!))
        #expect(open("one password", "1Password") == nil && open("password", "1Password") == nil)
        #expect(open("Калькуляторы", "Калькулятор") == nil, "Its sound is known only in Latin letters")
    }

    @Test(arguments: [
        "Open the door", "Open up", "Open the last email", "Open a new tab", "Open my notes from Monday", "Open the message", "Open the contract", "Open the contracts", "Open the contact",
        "Open the note", "Open the photo", "Open the book", "Open the number", "Open the reminder", "Open the windows", "Open the garage", "Open the water", "Open the menu", "Open the first link",
        "Open the invoice", "Open the report", "Open the cloud", "Open the stacks", "Open the sticks", "Open the mall", "Open the map", "Open the chat", "Open the liner", "Open the keynotes",
        "Open the guest list", "Open the guest", "Open the ghost", "Open the sketches", "Open the previous one", "Open the password", "Open the nation", "Open the blunder", "Open the click",
        "Open the season", "Open the stem", "Open the mops", "Open the tongs", "Open the tops", "Open the fender", "Open the ward", "Open the world", "Open the wrap", "Open the pace",
        "Open the project", "Open source", "Switch to the other window", "Switch to the contract", "Launch the rocket", "Focus on the message",
    ]) func everydayWordsOpenNoAppThatOnlySoundsLikeThem(_ said: String) {
        let name: String? = switch InstantCommand.parse(said) { case .open(let name)?, .switchTo(let name)?: name; default: nil }
        if let name { #expect(Opening(name, apps: Self.installed, home: home) == nil) }
    }

    @Test func tellsAnAppFromAProgramInATerminal() {
        #expect(Assistant.program(named: "Grok Build", hasApp: true) == "grok")
        #expect(Assistant.program(named: "Claude Code", hasApp: true) == "claude")
        #expect(Assistant.program(named: "Claude", hasApp: true) == nil)
        #expect(Assistant.program(named: "Claude", hasApp: false) == "claude")
        #expect(Assistant.program(named: "codex", hasApp: true) == "codex")
        #expect(Assistant.program(named: "Slack", hasApp: false) == nil)
        #expect(Assistant.name(of: "grok") == "Grok Build" && Assistant.name(of: "gemini") == "Gemini CLI")
    }

    @Test func escTwiceMeansStop() {
        func stops(_ keys: [(isEscape: Bool, at: Int)]) -> Bool {
            let start = ContinuousClock.now
            var gesture = EscapeTwice()
            return keys.map { gesture.pressed(isEscape: $0.isEscape, at: start + .milliseconds($0.at)) }.last!
        }
        #expect(stops([(true, 0), (true, 300)]))
        #expect(!stops([(true, 0)]))
        #expect(!stops([(true, 0), (true, 900)]), "too slow")
        #expect(!stops([(true, 0), (false, 100), (true, 200)]), "another key came between")
    }

    private func field(_ fields: [(role: String, name: String, y: CGFloat)], focused: Int? = nil) -> String? {
        var tree = ScreenTree()
        let top = tree.add(.init("AXWebArea", frame: CGRect(x: 0, y: 0, width: 800, height: 600)))
        let indexes = fields.map { tree.add(.init($0.role, description: $0.name, frame: CGRect(x: 0, y: $0.y, width: 400, height: 30)), to: top) }
        tree.focused = focused.map { indexes[$0] }
        return tree.messageField().map(tree.label)
    }

    @Test func findsTheFieldForAMessage() {
        #expect(field([("AXTextField", "Search", 10), ("AXTextArea", "Message Amy", 500)]) == "Message Amy")
        #expect(field([("AXTextArea", "Editor content", 100), ("AXTextArea", "Ask anything", 300)], focused: 0) == "Ask anything")
        #expect(field([("AXTextArea", "Comment", 100), ("AXTextArea", "Reply", 300)]) == "Reply")
        #expect(field([("AXTextArea", "Message", 100), ("AXTextField", "Comment", 300)]) == "Message")
        #expect(field([("AXTextArea", "", 100)]) == "")
        #expect(field([("AXTextField", "Address and search bar", 0), ("AXTextArea", "Terminal 1, zsh", 300)]) == nil)
        #expect(field([("AXTextField", "Email", 0)]) == nil)
        #expect(field([("AXTextArea", "", 100), ("AXTextArea", "", 300)]) == nil, "Two unnamed boxes: she doesn't guess")
        #expect(field([("AXTextArea", "", 100), ("AXTextArea", "", 300)], focused: 0) == "", "The box with the cursor is the one")
        #expect(field([("AXTextField", "", 100)]) == "", "The only box")
    }
}
