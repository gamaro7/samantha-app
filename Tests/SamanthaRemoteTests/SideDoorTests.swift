import CryptoKit
import Foundation
import Testing
@testable import SamanthaRemote

private let host = "192.168.1.20", start = Date(timeIntervalSince1970: 1_000_000)

private struct Caller {
    let user: String, key: Data

    init(_ invitation: SideDoor.Invitation) { self.init(invitation.user, invitation.pass) }
    init(_ user: String, _ pass: String) { (self.user, key) = (user, SideDoor.key(user, pass)) }

    func ask(_ kind: Stun.Kind, _ more: [Stun.Attribute] = [], signed: Bool = true) -> Data {
        Stun(kind: kind.request, id: Data((0..<12).map { _ in UInt8.random(in: 0...255) }), attributes: (signed ? [.user(user)] : []) + more).data(key: signed ? key : nil)
    }

    func bind(_ port: UInt16, at address: String = host, channel: UInt16 = 0x4000) -> Data { ask(.bind, [.channel(channel), .peer(address, port)]) }
}

private func answers(_ effects: [SideDoor.Effect]) -> [Stun] {
    effects.compactMap { if case .send(let data) = $0 { Stun(data) } else { nil } }
}

private func forwards(_ effects: [SideDoor.Effect]) -> Int { effects.count { if case .forward = $0 { true } else { false } } }

struct SideDoorTests {
    private var door = SideDoor(hosts: [host])

    private mutating func inside(_ ports: Set<UInt16> = [6_000]) -> (id: Int, caller: Caller) {
        let invitation = door.invite(now: start), id = door.came(now: start) ?? 0, caller = Caller(invitation)
        _ = door.received(caller.ask(.allocate), from: id, now: start)
        door.allow(invitation.user, ports: ports)
        return (id, caller)
    }

    @Test mutating func aStrangerGetsNothingButARefusal() {
        let invitation = door.invite(now: start), unsigned = door.came(now: start)!
        #expect(answers(door.received(Caller("x", "y").ask(.allocate, signed: false), from: unsigned, now: start)).map(\.error) == [401])
        for bytes in [Caller("x", "y").ask(.allocate), Caller(invitation.user, "wrong").ask(.allocate), Caller(invitation).bind(6_000)] {
            let id = door.came(now: start)!, effects = door.received(bytes, from: id, now: start)
            #expect(answers(effects).map(\.error) == [401] && effects.last == .close, "One wrong signature, or a step before coming in, ends it")
            #expect(door.received(Caller(invitation).ask(.allocate), from: id, now: start) == [.close])
        }
    }

    @Test mutating func anInvitedCallerComesIn() {
        let invitation = door.invite(now: start), id = door.came(now: start)!, caller = Caller(invitation)
        let answer = answers(door.received(caller.ask(.allocate), from: id, now: start)).first
        #expect(answer?.error == nil && answer?.kind == Stun.Kind.allocate.success)
        #expect(answer?.isSigned(with: caller.key) == true)
        #expect(invitation.user != door.invite(now: start).user && invitation.pass.count >= 32)
    }

    @Test mutating func aCopiedSignInOpensNothing() {
        let invitation = door.invite(now: start), id = door.came(now: start)!, thief = door.came(now: start)!, caller = Caller(invitation), ask = caller.ask(.allocate)
        #expect(answers(door.received(ask, from: id, now: start)).map(\.error) == [nil])
        let effects = door.received(ask, from: thief, now: start)
        #expect(answers(effects).map(\.error) == [401] && effects.last == .close, "Heard on the Wi-Fi and sent again from elsewhere")
        door.allow(invitation.user, ports: [6_000])
        #expect(answers(door.received(caller.bind(6_000), from: id, now: start)).map(\.error) == [nil], "The device itself goes on")
    }

    @Test mutating func theDevicesOwnRepeatGetsTheSameAnswer() {
        let invitation = door.invite(now: start), id = door.came(now: start)!, caller = Caller(invitation), ask = caller.ask(.allocate)
        let first = door.received(ask, from: id, now: start)
        door.shut(invitation.user, now: start)
        #expect(door.received(ask, from: id, now: start) == first, "A slow Wi-Fi makes a browser ask twice")
        #expect(door.received(caller.ask(.allocate), from: id, now: start).last == .close, "A second sign-in isn’t a repeat")
    }

    @Test mutating func aCallerReachesOnlyTheLinksOwnPorts() {
        let (id, caller) = inside([6_000])
        #expect(answers(door.received(caller.bind(6_000), from: id, now: start)).map(\.error) == [nil])
        #expect(answers(door.received(caller.bind(5_353, channel: 0x4001), from: id, now: start)).map(\.error) == [403])
        #expect(answers(door.received(caller.bind(6_000, at: "192.168.1.1", channel: 0x4002), from: id, now: start)).map(\.error) == [403])
        #expect(answers(door.received(caller.ask(.permit, [.peer("8.8.8.8", 53)]), from: id, now: start)).map(\.error) == [403])
        #expect(door.received(SideDoor.framed(Data([1, 2, 3]), channel: 0x4000), from: id, now: start) == [.forward(Data([1, 2, 3]), port: 6_000)])
        #expect(door.received(SideDoor.framed(Data([1]), channel: 0x4001), from: id, now: start).isEmpty)
        let note = Stun(kind: Stun.Kind.send.note, id: Data(repeating: 1, count: 12), attributes: [.peer(host, 5_353), .content(Data([9]))]).data(key: nil)
        #expect(door.received(note, from: id, now: start).isEmpty)
    }

    @Test mutating func nothingIsForwardedBeforeThePortsAreKnown() {
        let invitation = door.invite(now: start), id = door.came(now: start)!, caller = Caller(invitation)
        _ = door.received(caller.ask(.allocate), from: id, now: start)
        #expect(answers(door.received(caller.bind(6_000), from: id, now: start)).map(\.error) == [403])
        #expect(forwards(door.received(SideDoor.framed(Data([1]), channel: 0x4000), from: id, now: start)) == 0)
    }

    @Test mutating func onePersonsInvitationDoesNotOpenAnothersPorts() {
        let first = inside([6_000]), second = inside([7_000])
        #expect(answers(door.received(first.caller.bind(7_000), from: first.id, now: start)).map(\.error) == [403])
        #expect(door.received(second.caller.bind(7_000), from: first.id, now: start).last == .close, "Another’s name in this connection")
        #expect(answers(door.received(second.caller.bind(7_000), from: second.id, now: start)).map(\.error) == [nil])
    }

    @Test mutating func anInvitationEndsAndIsUsedOnlyAFewTimes() {
        let old = door.invite(now: start), late = start + SideDoor.life + 1, id = door.came(now: late)
        #expect(id == nil, "The door is closed to everyone by then")
        let invitation = door.invite(now: late), again = door.came(now: late)!, last = door.came(now: late)!
        #expect(answers(door.received(Caller(old).ask(.allocate), from: again, now: late)).map(\.error) == [401])
        for _ in 0..<SideDoor.uses {
            let id = door.came(now: late)!
            #expect(answers(door.received(Caller(invitation).ask(.allocate), from: id, now: late)).map(\.error) == [nil])
        }
        #expect(answers(door.received(Caller(invitation).ask(.allocate), from: last, now: late)).map(\.error) == [401])
    }

    @Test mutating func theDoorIsClosedUnlessSomeoneIsInvited() {
        #expect(!door.isOpen(now: start))
        #expect(door.came(now: start) == nil)
        _ = door.invite(now: start)
        #expect(door.isOpen(now: start + SideDoor.life - 1))
        #expect(!door.isOpen(now: start + SideDoor.life + 1))
    }

    @Test mutating func theDoorShutsOnceTheDeviceIsInAndItsLinkGoesOn() {
        let (id, caller) = inside(), waiting = door.came(now: start)!
        _ = door.received(caller.bind(6_000), from: id, now: start)
        door.shut(caller.user, now: start)
        #expect(!door.isOpen(now: start) && door.came(now: start) == nil, "Nobody else gets in")
        #expect(door.received(caller.ask(.allocate), from: waiting, now: start).last == .close, "Not even with the same key")
        #expect(door.received(SideDoor.framed(Data([1]), channel: 0x4000), from: id, now: start) == [.forward(Data([1]), port: 6_000)])
        #expect(door.wrapped(Data([1]), from: 6_000, to: id) != nil)
        _ = door.invite(now: start + 60)
        #expect(door.wrapped(Data([1]), from: 6_000, to: id) != nil, "A later call doesn’t end this one")
    }

    @Test mutating func strangersAreFewAndDoNotStay() {
        let guest = inside()
        for _ in 0..<SideDoor.strangers { #expect(door.came(now: start) != nil) }
        #expect(door.came(now: start) == nil, "Too many at the door")
        #expect(door.overdue(now: start + SideDoor.signInTime + 1).count == SideDoor.strangers)
        #expect(!door.overdue(now: start + SideDoor.signInTime + 1).contains(guest.id), "Whoever came in stays")
        #expect(door.overdue(now: start + SideDoor.silence + 1).contains(guest.id), "Until nothing is heard any more")
    }

    @Test mutating func nonsenseEndsTheConnection() {
        for bytes in [Data(repeating: 0xFF, count: 64), Data([0, 1, 0xFF, 0xFF]) + Data(repeating: 0, count: 40), Data("GET / HTTP/1.1\r\n\r\n".utf8), Data(repeating: 0, count: 20)] {
            _ = door.invite(now: start)
            let id = door.came(now: start)!
            #expect(door.received(bytes, from: id, now: start) == [.close])
            door.left(id)
        }
        let (id, _) = inside()
        #expect(door.received(Data([0x40, 0, 0xFF, 0xFF]), from: id, now: start) == [.close], "Longer than any packet of the link")
        #expect(door.received(Data([1]), from: 99, now: start) == [.close], "Nobody by that number")
    }

    @Test mutating func aMessageArrivesInPiecesOrTwoAtOnce() {
        let invitation = door.invite(now: start), id = door.came(now: start)!, caller = Caller(invitation), ask = caller.ask(.allocate)
        for byte in ask.dropLast() { #expect(door.received(Data([byte]), from: id, now: start).isEmpty) }
        #expect(answers(door.received(ask.suffix(1), from: id, now: start)).count == 1)
        door.allow(invitation.user, ports: [6_000])
        let two = caller.bind(6_000) + SideDoor.framed(Data([5, 6]), channel: 0x4000) + SideDoor.framed(Data([7]), channel: 0x4000)
        #expect(forwards(door.received(two, from: id, now: start)) == 2)
    }

    @Test mutating func answersComeBackOnTheirChannel() {
        let (id, caller) = inside()
        #expect(Stun(door.wrapped(Data([1]), from: 6_000, to: id) ?? Data())?.kind == Stun.Kind.data.note, "Before a channel is bound")
        _ = door.received(caller.bind(6_000), from: id, now: start)
        #expect(door.wrapped(Data([1, 2, 3, 4, 5]), from: 6_000, to: id) == SideDoor.framed(Data([1, 2, 3, 4, 5]), channel: 0x4000))
        #expect(door.wrapped(Data([1]), from: 6_001, to: id) == nil)
        #expect(SideDoor.framed(Data([1, 2, 3, 4, 5]), channel: 0x4000).count == 12)
    }

    @Test mutating func leavingIsAskedForOrHappens() {
        let (id, caller) = inside()
        #expect(answers(door.received(caller.ask(.refresh, [.life(600)]), from: id, now: start)).map(\.error) == [nil])
        #expect(door.received(caller.ask(.refresh, [.life(0)]), from: id, now: start).last == .close)
        door.left(id)
        #expect(door.received(caller.ask(.refresh), from: id, now: start) == [.close])
    }
}
