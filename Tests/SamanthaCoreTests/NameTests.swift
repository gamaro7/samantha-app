import CoreGraphics
import Foundation
import Testing

@testable import SamanthaCore

@Suite struct NameTests {
    private let apps = [
        "Google Chrome", "Google Chrome Canary", "Safari", "Visual Studio Code", "Microsoft Word", "Notes", "FaceTime", "zoom.us", "System Settings",
        "Claude", "Grok", "Music", "Messages", "Numbers", "Xcode",
    ]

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
        let home = URL(filePath: "/tmp/home", directoryHint: .isDirectory)
        func open(_ name: String) -> Opening? { Opening(name, apps: apps, home: home) }
        #expect(open("Chrome") == .app("Google Chrome"))
        #expect(open("music") == .app("Music"), "The app comes before the folder")
        #expect(open("Downloads") == .folder(home.appending(path: "Downloads", directoryHint: .isDirectory)))
        #expect(open("YouTube") == .website(URL(string: "https://youtube.com")!))
        #expect(open("Gmail") == .website(URL(string: "https://mail.google.com")!))
        #expect(open("github.com") == .website(URL(string: "https://github.com")!))
        #expect(open("Figma") == nil)
        #expect(open("WhatsApp") == nil, "An app that isn't installed is never swapped for its website")
        #expect(Opening.website(insteadOf: "WhatsApp") == URL(string: "https://web.whatsapp.com")!)
        #expect(Opening.website(insteadOf: "YouTube") == nil)
        #expect(open("web.whatsapp.com") == .website(URL(string: "https://web.whatsapp.com")!))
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
        #expect(field([("AXTextField", "Search", 10), ("AXTextArea", "Message Ana", 500)]) == "Message Ana")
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
