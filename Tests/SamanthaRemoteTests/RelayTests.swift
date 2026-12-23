import Foundation
import SamanthaRemote
import Testing

@Suite struct RelayTests {
    private func open(_ link: String) -> HelperWire.Event { .init(open: .init(link: link, room: "device")) }
    private func heard(_ link: String, _ size: Int) -> HelperWire.Event { .init(heard: .init(link: link, text: String(repeating: "a", count: size))) }

    @Test func atMostFourStrangersAtOnce() {
        var relay = Relay()
        #expect((1...4).map { relay.check(open("\($0)")) } == Array(repeating: .pass, count: 4))
        #expect(relay.check(open("5")) == .close)
        relay.trust("1")
        #expect(relay.check(open("6")) == .pass)
        #expect(relay.check(.init(closed: .init(link: "2"))) == .pass)
        #expect(relay.check(.init(closed: .init(link: "2"))) == .drop)
        #expect(relay.check(open("7")) == .pass)
    }

    @Test func soundPassesOnlyFromASignedInLink() {
        var relay = Relay()
        _ = relay.check(open("1"))
        let sound = HelperWire.Event(sound: .init(link: "1", rate: 48_000, data: Data([0, 64, 0, 192]).base64EncodedString()))
        #expect(relay.check(sound) == .drop)
        relay.trust("1")
        #expect(relay.check(sound) == .pass)
        #expect(relay.check(.init(sound: .init(link: "9", rate: 48_000, data: ""))) == .drop)
        #expect(sound.sound?.samples == [0.5, -0.5])
    }

    @Test func messagesAreSmallUntilSignedIn() {
        var relay = Relay()
        _ = relay.check(open("1"))
        #expect(relay.check(heard("1", Relay.strangerLimit)) == .pass)
        #expect(relay.check(heard("1", Relay.strangerLimit + 1)) == .close)
        relay.trust("1")
        #expect(relay.check(heard("1", Relay.signedInLimit)) == .pass)
        #expect(relay.check(heard("1", Relay.signedInLimit + 1)) == .close)
        #expect(relay.check(heard("9", 10)) == .drop)
        #expect(relay.check(.init(bytes: .init(link: "1", kind: 1, data: Data([1])))) == .close)
    }

    @Test func nothingFromThePageCanQuitHer() {
        var relay = Relay()
        _ = relay.check(open("1"))
        relay.trust("1")
        #expect(relay.check(.init(quit: true)) == .drop)
        #expect(relay.check(.init(open: .init(link: "2", room: "device"), quit: true)) == .drop)
    }

    @Test func aStrangerHasTenSecondsToSignIn() {
        var relay = Relay()
        let start = Date.now
        _ = relay.check(open("1"), now: start)
        _ = relay.check(open("2"), now: start + 5)
        _ = relay.check(open("3"), now: start)
        relay.trust("3")
        #expect(relay.overdue(now: start + 9.9).isEmpty)
        #expect(relay.overdue(now: start + 10) == ["1"])
        #expect(relay.overdue(now: start + 15) == ["1", "2"])
    }
}
