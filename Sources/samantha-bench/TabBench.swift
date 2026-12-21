import AppKit
import SamanthaControl
import SamanthaCore

@MainActor
enum TabBench {
    static func run(_ options: Options) async throws {
        try EndToEnd.needAccessibility()
        let site = "http://localhost:\(options.int("port", 8931))"
        for name in options.string("app", "Google Chrome,Brave Browser,Firefox,Safari").split(separator: ",").map(String.init) {
            do {
                let browser = try await TestBrowser(name)
                do { try await check(browser, site, options.int("count", 3)) } catch { report(name, false, "\(error)") }
                try await browser.close()
            } catch { report(name, false, "\(error)") }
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
        try await browser.press(newTab)
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.activate()
        try await Task.sleep(for: .milliseconds(700))
        try await go("a blank tab behind another app", "\(site)/gh", addsTab: false)
        if browser.isAlone { try await go("a page is open", "\(site)/ef", addsTab: true) }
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
