import AppKit
import SamanthaCore

extension Computer {
    static func isBlankTab(_ text: String, _ box: ScreenTree.Node, page: URL?) -> Bool {
        isEmpty(text, box) && !["http", "https", "file"].contains(page?.scheme?.lowercased())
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
        guard let app = await Desktop.running(browser: browser), !isNeverSeen(app), let box = await blankTab(in: app), await Desktop.bringForward(app) else { return false }
        _ = box.set(kAXFocusedAttribute, kCFBooleanTrue)
        do { try await paste(link, within: 1_000, or: "The address didn't arrive.") { Self.holdsOnly(link, box.text) } } catch is Problem { return false }
        try await key(KeyCombo([], "return"))
        return true
    }

    private func blankTab(in app: App) async -> AXElement? {
        var isWaking = false
        let start = ContinuousClock.now
        repeat {
            isWaking = Self.wake(app) || isWaking
            if let window = window(of: app), let box = window.addressBar, let text = box.text {
                return Self.isBlankTab(text, Reading.node(box), page: window.firstPage) ? box : nil
            }
            guard (try? await Task.sleep(for: .milliseconds(100))) != nil else { return nil }
        } while await Desktop.isOpening(app) || isWaking && .now - start < .seconds(3)
        return nil
    }
}

extension AXElement {
    package var outsidePages: [AXElement] {
        var queue = [self][...], found: [AXElement] = []
        while let next = queue.popFirst(), !Task.isCancelled {
            found.append(next)
            if next.role != "AXWebArea" { queue += next.children }
        }
        return found
    }

    var addressBar: AXElement? {
        let parts = Dictionary(grouping: outsidePages, by: \.role), boxes = parts[kAXTextFieldRole] ?? parts[kAXComboBoxRole] ?? []
        return boxes.count == 1 ? boxes[0] : nil
    }
}
