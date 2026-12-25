import AppKit
import SamanthaControl
import SamanthaCore

@MainActor
enum TabBench {
    static func run(_ options: Options) async throws {
        try EndToEnd.needAccessibility()
        let site = try await TestSite(), only = options.string("only", "")
        defer { site.close() }
        for name in options.string("app", "Google Chrome,Brave Browser,Firefox,Safari").split(separator: ",").map(String.init) {
            do {
                let browser = try await TestBrowser(name, isBeside: only == "form")
                do {
                    if ["", "tabs"].contains(only) { try await check(browser, site.address, options.int("count", 3)) }
                    if ["", "hanging"].contains(only) { try await checkHanging(browser, site) }
                    if ["", "link"].contains(only) { try await checkLink(browser, site.address, options.int("count", 3)) }
                    if ["", "form"].contains(only) { try await checkForm(browser, site.address, options.int("count", 3)) }
                    if ["", "zoom"].contains(only) { try await checkZoom(browser, site.address) }
                    if ["", "message"].contains(only) { try await checkMessage(browser, site.address) }
                } catch { report(name, false, "\(error)") }
                try await browser.close()
            } catch { report(name, false, "\(error)") }
        }
    }

    private static func checkMessage(_ browser: TestBrowser, _ site: String) async throws {
        let text = "on my way"
        for (chat, words, sends) in [
            ("Amy", "Reply to Amy: \(text)", true), ("Lena", "Reply to Amy: \(text)", false), ("Amy,Lena", "Reply to Amy: \(text)", false), ("Amy", "Tell Amy \(text)", false),
        ] {
            let computer = Computer(), link = "\(site)/chat/\(chat)", request = UserRequest(words)
            _ = await computer.perform([.open(link)], for: UserRequest("Go to \(link) in \(browser.name)"))
            _ = await computer.settle()
            let seen = try await computer.look()
            guard let box = seen.controls.first(where: { $0.label.hasPrefix("Type a message to") }), let send = seen.controls.first(where: { $0.label == "Send" }) else {
                throw BenchError("the chat page shows no box or no button")
            }
            let typing = await computer.perform([.type(control: try await EndToEnd.given(box, by: computer), text: text)], for: request)
            guard case .done = typing else { throw BenchError("typing: \(EndToEnd.describe(typing))") }
            let outcome = await computer.perform([.press(control: try await EndToEnd.given(send, by: computer), .left)], for: request)
            try await Task.sleep(for: .milliseconds(300))
            let isSent = browser.isShowing("Sent: \(text)"), hasAsked = if case .question = outcome { true } else { false }
            report("\(browser.name), “\(words)” with the chat of \(chat) open", isSent == sends && hasAsked != sends, "\(isSent ? "sent" : "not sent"), \(EndToEnd.describe(outcome))")
        }
    }

    private static func checkZoom(_ browser: TestBrowser, _ site: String) async throws {
        let computer = Computer(), link = "\(site)/zoom"
        _ = await computer.perform([.open(link)], for: UserRequest("Go to \(link) in \(browser.name)"))
        func zoomed() -> Int? { browser.text(with: "Zoomed to ").flatMap { Int($0.dropFirst("Zoomed to ".count)) } }
        for _ in 0..<100 where zoomed() == nil { try await Task.sleep(for: .milliseconds(50)) }
        guard var last = zoomed() else { throw BenchError("the page never said how far it is zoomed") }
        var steps = ["\(last)"], isRight = last == 100
        for (words, holds) in [
            ("Zoom in", { $0 > $1 }), ("Zoom in on this page twice", { $0 > $1 }), ("Zoom out a bit", { $0 < $1 }), ("Reset the zoom", { now, _ in now == 100 }),
            ("Make the page smaller", { $0 < $1 }), ("Zoom to 100%", { now, _ in now == 100 }),
        ] as [(String, (Int, Int) -> Bool)] {
            guard case .act(let actions)? = InstantCommand.parse(words)?.plan(on: try await computer.look()) else { throw BenchError("“\(words)” isn't understood") }
            let outcome = await computer.perform(actions, for: UserRequest(words))
            guard case .done = outcome else { throw BenchError("“\(words)”: \(EndToEnd.describe(outcome))") }
            for _ in 0..<40 where !holds(zoomed() ?? last, last) { try await Task.sleep(for: .milliseconds(50)) }
            let now = zoomed() ?? 0
            isRight = isRight && holds(now, last)
            steps.append("“\(words)” \(now)")
            last = now
        }
        report("\(browser.name), zoom", isRight, steps.joined(separator: ", ") + " percent")
    }

    private static func checkForm(_ browser: TestBrowser, _ site: String, _ runs: Int) async throws {
        let computer = Computer()
        for (way, answer, what, limit) in [
            ("Return", "soon", "a page that takes 2 seconds", 4_000), ("Go!", "soon", "a page that takes 2 seconds", 4_000),
            ("Return", "late", "a page that takes 6 seconds", 9_000), ("Go!", "late", "a page that takes 6 seconds", 9_000),
            ("Copy the address", "none", "nothing", 4_500), ("Add one", "none", "a new number", 1_500),
        ] {
            for _ in 0..<runs {
                let name = UUID().uuidString.prefix(6), request = UserRequest("Search the library for whales")
                try browser.show(URL(string: "\(site)/form/\(answer)/\(name)")!)
                try await Task.sleep(for: .seconds(2))
                for _ in 0..<60 where browser.page?.hasSuffix("\(name)") != true {
                    try await Task.sleep(for: .milliseconds(200))
                    try await computer.look()
                }
                let seen = try await computer.look()
                guard let box = seen.controls.first(where: { $0.label.hasPrefix("Book title") }) else { throw BenchError("the form isn't found") }
                let typing = await computer.perform([.type(control: try await EndToEnd.given(box, by: computer), text: "whales")], for: request)
                guard case .done = typing else { throw BenchError("typing: \(EndToEnd.describe(typing))") }
                _ = await computer.settle()
                var action = Action.key(KeyCombo([], "return"))
                if way != "Return" {
                    guard let button = try await computer.look().controls.first(where: { $0.label == way }) else { throw BenchError("“\(way)” isn't found") }
                    action = .press(control: try await EndToEnd.given(button, by: computer), .left)
                }
                let start = ContinuousClock.now, outcome = await computer.perform([action], for: request)
                guard case .done = outcome else { throw BenchError("\(way): \(EndToEnd.describe(outcome))") }
                let told = await computer.settle(), took = Int(start.millisecondsToNow)
                let isShown = browser.isShowing("This is /\(answer)/\(name)?q=whales"), isRight = answer == "none" || isShown
                report("\(browser.name), \(way), answered by \(what)", isRight && took < limit, "\(isShown ? "the page shows" : "no new page") after \(took) ms\(told.map { ". She was told: \($0)" } ?? "")")
            }
        }
    }

    private static func checkLink(_ browser: TestBrowser, _ site: String, _ runs: Int) async throws {
        let computer = Computer()
        _ = await computer.perform([.open("\(site)/link/first")], for: UserRequest("Open \(site)/link/first in \(browser.name)"))
        _ = await computer.settle()
        try await computer.look()
        for (kind, what, limit, runs) in [
            ("link", "a page that takes 6 seconds", 9_000, runs), ("count", "nothing but a new number", 4_500, runs), ("download", "a download", 4_500, 1),
        ] {
            for _ in 0..<runs {
                let name = UUID().uuidString.prefix(6), request = UserRequest("Open \(site)/\(kind)/\(name) in \(browser.name) and read the report")
                _ = await computer.perform([.open("\(site)/\(kind)/\(name)")], for: request)
                _ = await computer.settle()
                try await computer.look()
                let search = await computer.perform([.find("read the report")], for: request)
                guard case .text(let found) = search, let number = found.firstMatch(of: /#(\d+)/).flatMap({ Int($0.1) }) else {
                    throw BenchError("the link isn't found: \(EndToEnd.describe(search))")
                }
                let start = ContinuousClock.now, outcome = await computer.perform([.press(control: number, .left)], for: request)
                guard case .done = outcome else { throw BenchError("the link: \(EndToEnd.describe(outcome))") }
                let told = await computer.settle(), took = Int(start.millisecondsToNow), isRight = kind != "link" || browser.isShowing("This is /late/\(name)")
                report(
                    "\(browser.name), a link to \(what)", isRight && told == nil && took < limit,
                    "she went on after \(took) ms\(isRight ? "" : ", still on the old page")\(told.map { ". She was told: \($0)" } ?? "")")
            }
        }
    }

    private static func checkHanging(_ browser: TestBrowser, _ site: TestSite) async throws {
        let computer = Computer()
        for (kind, what, loads) in [
            ("silent", "a site that doesn't answer once", 2), ("shell", "a page that stays empty once", 2), ("shell#part", "a part of a page that stays empty once", 2), ("script", "a page that hangs on a script once", 2),
            ("late", "a page that takes 6 seconds", 1), ("file", "a download", 1),
        ] where kind != "file" || browser.name != "Safari" {
            let parts = kind.split(separator: "#"), path = "/\(parts[0])/\(UUID().uuidString.prefix(6))"
            let link = site.address + path + (parts.count > 1 ? "#\(parts[1])" : "")
            try await browser.press(KeyCombo([.cmd], "t"))
            let before = browser.tabs, start = ContinuousClock.now
            let outcome = await computer.perform([.open(link)], for: UserRequest("Go to \(link) in \(browser.name)"))
            guard case .done = outcome else { throw BenchError("\(what): \(EndToEnd.describe(outcome))") }
            var told = await computer.settle()
            if kind == "silent", told != nil {
                _ = await computer.perform([.open(link)], for: UserRequest("Go to \(link) in \(browser.name)"))
                told = await computer.settle()
            }
            let took = Int(start.millisecondsToNow), isShown = told == nil && browser.page == link && browser.isShowing("This is \(path)")
            report(
                "\(browser.name), \(what)", isShown == (kind != "file") && site.loads(of: path) == loads && browser.tabs <= before && took < 30_000,
                "loaded \(site.loads(of: path)) times in \(took) ms, \(before) tabs, then \(browser.tabs)\(told.map { ". She was told: \($0)" } ?? "")")
            if kind == "file" { try await browser.press(KeyCombo([], "esc")) }
        }
    }

    private static func check(_ browser: TestBrowser, _ site: String, _ runs: Int) async throws {
        let computer = Computer()
        func go(_ what: String, _ link: String, addsTab: Bool, _ steps: [Action]? = nil) async throws {
            let before = browser.tabs, start = ContinuousClock.now
            for step in steps ?? [.open(link)] {
                let outcome = await computer.perform([step], for: UserRequest("Go to \(link) in \(browser.name)"))
                guard case .done = outcome else { throw BenchError("\(what): \(EndToEnd.describe(outcome))") }
            }
            while browser.page != link, start.millisecondsToNow < 8_000 {
                try await computer.look()
                try await Task.sleep(for: .milliseconds(30))
            }
            let took = Int(start.millisecondsToNow), after = browser.tabs, page = browser.page
            report("\(browser.name), \(what)", page == link && (after > before) == addsTab, "\(page ?? "no page") in \(took) ms, \(before) tabs, then \(after)")
        }
        let newTab = KeyCombo([.cmd], "t"), typed = [Action.key(KeyCombo([.cmd], "l")), .type(control: nil, text: "\(site)/ab"), .key(KeyCombo([], "return"))]
        try await go("the blank tab it opens with", "\(site)/ab/cd", addsTab: false)
        if browser.isAlone {
            try await browser.press(newTab)
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.activate()
            try await Task.sleep(for: .milliseconds(700))
            try await go("a blank tab behind another app", "\(site)/gh", addsTab: false)
            try await go("a page is open", "\(site)/ef", addsTab: true)
        }
        if browser.isAlone, browser.name != "Safari" {
            try await browser.press(newTab)
            _ = await computer.perform([.type(control: nil, text: "best pizza in")], for: UserRequest("type best pizza in"))
            try await go("a half typed search stays", "\(site)/ef", addsTab: true)
        }
        for round in 0..<runs {
            guard try await browser.closeWindow() else {
                print("  \(browser.name), its window was closed: left out, a window stays open")
                break
            }
            let link = "\(site)/round\(round)"
            _ = await computer.perform([.open(browser.name)], for: UserRequest("Open \(browser.name)"))
            _ = await computer.perform([.open(link)], for: UserRequest("Go to \(link) in \(browser.name)"))
            for _ in 0..<100 where browser.page != link { try await Task.sleep(for: .milliseconds(50)) }
            let loose = browser.looseTabs
            report("\(browser.name), its window was closed", browser.page == link && loose <= 1, "\(browser.page ?? "no page"), \(loose) tabs besides the pinned ones")
        }
        for _ in 0..<runs {
            try await browser.press(newTab)
            try await go("a blank tab", "\(site)/ab", addsTab: false)
            try await browser.press(newTab)
            try await go("an address typed in the bar", "\(site)/ab", addsTab: false, typed)
        }
    }
}
