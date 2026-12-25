import AppKit
import SamanthaCore

extension Computer {
    static func isBlankTab(_ text: String, _ box: ScreenTree.Node, page: URL?) -> Bool {
        isEmpty(text, box) && page?.isSite != true
    }

    static func holdsOnly(_ link: String, _ text: String?) -> Bool { text?.hasSuffix(link) == true }

    static func isAddressBar(_ aim: Aim) -> Bool {
        guard let box = aim.context.target ?? aim.context.focus else { return false }
        return aim.app.isBrowser && box.isText && !box.isWeb
    }

    func open(_ opening: Opening, _ aim: Aim) async throws {
        let browser = await Desktop.browser(for: aim.context.said, front: aim.app)
        if case .website(let url) = opening, try await fillBlankTab(of: browser, with: url.absoluteString) { return }
        try await Desktop.open(opening, in: browser)
    }

    private func fillBlankTab(of browser: URL?, with link: String) async throws -> Bool {
        guard let app = await Desktop.running(browser: browser), !isNeverSeen(app), let box = await blankTab(in: app, for: link), await Desktop.bringForward(app) else { return false }
        _ = box.set(kAXFocusedAttribute, kCFBooleanTrue)
        if box.text?.isEmpty == false { try await key(KeyCombo([.cmd], "a")) }
        do { try await paste(link, within: 1_000, or: "The address didn't arrive.") { Self.holdsOnly(link, box.text) } } catch is Problem { return false }
        try await key(KeyCombo([], "return"))
        return true
    }

    private func blankTab(in app: App, for link: String) async -> AXElement? {
        var isWaking = false
        let start = ContinuousClock.now
        repeat {
            isWaking = Self.wake(app) || isWaking
            if let tab = window(of: app)?.tab, let box = tab.bar, let text = box.text {
                let isWaiting = Visit(address: link, before: nil).stage(page: tab.page, bar: text) == .onItsWay
                return isWaiting || Self.isBlankTab(text, Reading.node(box), page: tab.page) ? box : nil
            }
            guard (try? await Task.sleep(for: .milliseconds(100))) != nil else { return nil }
        } while await Desktop.isOpening(app) || isWaking && .now - start < .seconds(3)
        return nil
    }
}

struct Tab {
    let area: AXElement?, bar: AXElement?, buttons: [AXElement]
    var page: URL? { area?.value(kAXURLAttribute) as? URL }
}

extension AXElement {
    private static let notSearched: Set<String> = ["AXWebArea", kAXSheetRole, kAXOutlineRole, kAXTableRole, kAXListRole, kAXBrowserRole]

    package var outsidePages: [AXElement] {
        var queue = [self][...], found: [AXElement] = []
        while let next = queue.popFirst(), !Task.isCancelled {
            found.append(next)
            if !Self.notSearched.contains(next.role) { queue += next.children }
        }
        return found
    }

    var tab: Tab {
        let parts = Dictionary(grouping: outsidePages, by: \.role), boxes = parts[kAXTextFieldRole] ?? parts[kAXComboBoxRole] ?? []
        return Tab(area: parts["AXWebArea"]?.first, bar: parts[kAXSheetRole] == nil && boxes.count == 1 ? boxes[0] : nil, buttons: parts[kAXButtonRole] ?? [])
    }
}
