import CoreGraphics
import Foundation
import Testing

@testable import SamanthaControl

@Suite struct AskedTests {
    private static let page = URL(string: "https://example.org/find")!, reload = CGRect(x: 80, y: 60, width: 30, height: 30), badge = CGRect(x: 900, y: 60, width: 30, height: 30)

    private func button(_ label: String, _ frame: CGRect = reload, isEnabled: Bool = true) -> Asked.Button {
        .init(label: label, frame: frame, isEnabled: isEnabled, isBeforeTheAddress: frame == Self.reload)
    }

    private func isLoading(_ before: [Asked.Button], _ now: [Asked.Button], pointer: CGPoint = .zero, drawnAnew: CGRect? = nil) -> Bool {
        Asked(page: Self.page, buttons: before, pointer: pointer).isLoading(now) { $0 == drawnAnew }
    }

    @Test func aButtonThatGetsAnotherNameInItsPlaceSaysThatThePageLoads() {
        #expect(isLoading([button("Reload this page")], [button("Stop loading this page")]))
        #expect(isLoading([button("Neu laden")], [button("Stopp", Self.reload.insetBy(dx: 3, dy: 2))]))
        #expect(!isLoading([button("Reload")], [button("Reload")]))
        #expect(!isLoading([button("Reload")], [button("Reload"), button("Downloads", Self.badge)]), "A new button")
        #expect(!isLoading([button("Reload"), button("Reader", Self.badge)], [button("Reload")]), "One less")
        #expect(!isLoading([button("Blocked: 12", Self.badge)], [button("Blocked: 13", Self.badge)]), "Only its count changed")
        #expect(!isLoading([button("Reload")], [button("Stop", Self.reload.offsetBy(dx: 200, dy: 0))]), "The window moved")
        #expect(!isLoading([], [button("Stop")]), "The page was still loading before")
    }

    @Test func aButtonBeforeTheAddressThatIsDrawnAnewSaysItToo() {
        #expect(isLoading([button("Reload")], [button("Reload")], drawnAnew: Self.reload))
        #expect(!isLoading([button("Reload")], [button("Reload")], pointer: CGPoint(x: 90, y: 70), drawnAnew: Self.reload), "The pointer lights it up")
        #expect(!isLoading([button("Back", isEnabled: false)], [button("Back")], drawnAnew: Self.reload), "It can be pressed now")
        #expect(!isLoading([button("Account", Self.badge)], [button("Account", Self.badge)], drawnAnew: Self.badge), "Behind the address they change on their own")
    }
}
