import CryptoKit
import Foundation
import SamanthaCore
import SamanthaTesting
import Testing

@testable import SamanthaRemote

private let site = "example.github.io", origin = "https://example.github.io"

@Suite struct VisitsTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "samantha-visits-\(UUID().uuidString)", directoryHint: .isDirectory)
    private var sealer: Sealer { Sealer(file: folder.appending(path: "Seal"), chip: .software) }
    private let link = Data((0..<32).map { _ in UInt8.random(in: 0...255) })

    private func text(_ message: PhoneMessage) -> String { message.json }

    private func signed(_ type: PhoneMessage.Kind, _ answer: (clientData: Data, authenticatorData: Data, signature: Data), by phone: SoftPasskey, id: String? = nil, yes: Bool? = nil) -> String {
        var message = PhoneMessage(type, id: id, yes: yes)
        (message.passkey, message.clientData, message.authenticatorData, message.signature) = (phone.id.base64URL, answer.clientData.base64URL, answer.authenticatorData.base64URL, answer.signature.base64URL)
        return text(message)
    }

    private func paired(_ visits: inout Visits, _ phone: SoftPasskey, as link: String = "1") throws -> PairedDevice {
        let secret = visits.invite()
        #expect(visits.rooms(sealer: sealer).map(\.room).contains(Visits.invitationRoom))
        #expect(visits.opened(link, room: Visits.invitationRoom) == [.send(link, .init(.hello, name: "MacBook Pro", version: "1.6.0"))])
        let made = phone.register(SignIn.Invitation(secret: secret, expires: .now).challenge)
        var message = PhoneMessage(.pair, name: "Safari on iPhone")
        (message.clientData, message.attestation, message.link) = (made.clientData.base64URL, made.attestation.base64URL, self.link.base64URL)
        let effects = visits.heard(link, text(message))
        guard case .offered(let pending) = effects.last else { throw SignIn.Problem.nothingToPair }
        #expect(effects.first == .send(link, .init(.offered)) && pending.name == "Safari on iPhone" && pending.code == SignIn.code(secret, phone.id))
        let done = visits.pair(sealer: sealer)
        guard case .paired(let device) = done.last else { throw SignIn.Problem.nothingToPair }
        #expect(Array(done.dropLast()) == [.send(link, .init(.paired)), .save, .rooms])
        #expect(visits.rooms(sealer: sealer).map(\.room) == visits.signIn.devices.map(\.id.uuidString))
        _ = visits.closed(link)
        return device
    }

    private func opened(_ visits: inout Visits, _ device: PairedDevice, _ phone: inout SoftPasskey, as link: String, now: Date = .now) -> [Visits.Effect] {
        _ = visits.opened(link, room: device.id.uuidString)
        return visits.heard(link, signed(.open, phone.sign(SoftPasskey.opening(at: now)), by: phone), now: now)
    }

    @Test func aPhoneIsPairedOnTheInvitationRoomAndThenOnlyByItsOwn() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        let device = try paired(&visits, SoftPasskey(site: site, origin: origin))
        #expect(visits.signIn.devices.map(\.id) == [device.id])
        #expect(visits.rooms(sealer: sealer).first?.key == link.base64EncodedString())

        _ = visits.invite()
        _ = visits.opened("2", room: Visits.invitationRoom)
        #expect(visits.heard("2", text(PhoneMessage(.pair))) == [.send("2", .init(.problem, text: "This pairing code didn’t work. Make a new one at the Mac.")), .close("2")])
        _ = visits.closed("2")
        _ = visits.invite()
        _ = visits.opened("3", room: Visits.invitationRoom)
        #expect(visits.decline() == [.send("3", .init(.declined)), .close("3"), .rooms])
        #expect(!visits.rooms(sealer: sealer).map(\.room).contains(Visits.invitationRoom))
        #expect(!visits.rooms(sealer: sealer, now: .now + 121).map(\.room).contains(Visits.invitationRoom))
    }

    @Test func aVisitStartsOnlyWithFaceIDAndCarriesRequests() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        _ = visits.opened("5", room: device.id.uuidString)
        #expect(visits.heard("5", text(PhoneMessage(.ask, text: "Open Safari"))) == [.close("5")])
        #expect(visits.heard("5", "not json") == [.close("5")])
        let effects = opened(&visits, device, &phone, as: "6")
        #expect(effects == [.trust("6"), .save, .send("6", .init(.signedIn, name: "Safari on iPhone")), .visit(device.id)])
        #expect(visits.visitor == device.id)
        #expect(visits.heard("6", text(PhoneMessage(.ask, text: "Open Safari"))) == [.tookCharge, .ask("Open Safari")])
        #expect(visits.heard("6", text(PhoneMessage(.stop))) == [.stop])
        #expect(visits.heard("6", text(PhoneMessage(.skip))) == [.skip])
        #expect(visits.heard("6", text(PhoneMessage(.screen, on: true))) == [.screen(true)])
        #expect(visits.heard("6", text(PhoneMessage(.remoteOff))) == [.remoteOff])
        #expect(visits.tell(.init(.said, text: "Done")) == [.send("6", .init(.said, text: "Done"))])
        #expect(visits.show(Data([1, 2])) == [.picture("6", Data([1, 2]))])
        #expect(visits.heard("6", text(PhoneMessage(.signOut))) == [.close("6"), .left(device.id)])
        #expect(visits.visitor == nil && visits.tell(.init(.said, text: "Done")).isEmpty && visits.show(Data([1])).isEmpty)
    }

    @Test func oneVisitAtATimeAndTenMinutesIdleEndsIt() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin), other = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone), second = try paired(&visits, other)
        let start = Date.now
        _ = opened(&visits, device, &phone, as: "7", now: start)
        let taken = opened(&visits, second, &other, as: "8", now: start)
        #expect(taken.contains(.send("7", .init(.signedOut, text: "Another phone signed in."))) && taken.contains(.close("7")) && taken.contains(.left(device.id)))
        #expect(visits.visitor == second.id)
        #expect(visits.tick(now: start + 599).isEmpty)
        #expect(visits.tick(now: start + 600) == [.send("8", .init(.signedOut, text: "Signed out after 10 minutes without use.")), .close("8"), .left(second.id)])
        #expect(visits.heard("8", text(PhoneMessage(.ask, text: "Hi")), now: start + 601) == [.close("8")])
    }

    @Test func faceIDAnswersOnlyItsOwnQuestion() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        _ = opened(&visits, device, &phone, as: "9")
        let step = Data(SHA256.hash(data: Data("Delete Budget.xlsx".utf8)))
        guard case .send(_, let question) = visits.ask("Delete “Budget.xlsx”?", about: step, faceID: true).first, let id = question.id,
            let challenge = question.challenge.flatMap(Data.init(base64URL:))
        else { throw SignIn.Problem.unknownChallenge }
        #expect(question.faceID == true)
        let answer = phone.sign(challenge)
        #expect(visits.heard("9", signed(.answer, answer, by: phone, id: id, yes: true)) == [.answer(id, yes: true, faceID: true)])
        #expect(visits.heard("9", signed(.answer, answer, by: phone, id: id, yes: true)).isEmpty)

        guard case .send(_, let again) = visits.ask("Delete “Budget.xlsx”?", about: step, faceID: true).first, let second = again.id else { throw SignIn.Problem.unknownChallenge }
        #expect(visits.heard("9", signed(.answer, answer, by: phone, id: second, yes: true)) == [.answer(second, yes: false, faceID: false)])

        guard case .send(_, let plain) = visits.ask("Send this to Amy?", about: step, faceID: false).first, let third = plain.id else { throw SignIn.Problem.unknownChallenge }
        #expect(plain.challenge == nil)
        #expect(visits.heard("9", text(PhoneMessage(.answer, id: third, yes: true))) == [.answer(third, yes: true, faceID: false)])
    }

    @Test func aSignedInPhoneAsksForASettingByItsName() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        _ = opened(&visits, device, &phone, as: "3")
        #expect(visits.heard("3", text(PhoneMessage(.setting, text: "Off", name: "General/Chimes"))) == [.tookCharge, .setting("General/Chimes", "Off")])
        #expect(visits.heard("3", text(PhoneMessage(.setting, text: "Off"))).isEmpty)
        var edit = PhoneMessage(.edit, name: "Jarvis")
        edit.fields = ["Calls you": "Tony"]
        #expect(visits.heard("3", text(edit)) == [.edit("Jarvis", ["Calls you": "Tony"])])
        edit.fields = [:]
        #expect(visits.heard("3", text(edit)).isEmpty)
        #expect(visits.heard("3", text(PhoneMessage(.talk, on: true))) == [.hear("3", true), .talk(true)])
        #expect(visits.command(for: .hear("3", true), sealer: sealer) == .init(hear: .init(link: "3", on: true)))
        let sound = Data([0, 64]).base64EncodedString()
        #expect(visits.received(.init(sound: .init(link: "3", rate: 48_000, data: sound))) == [.sound(rate: 48_000, [0.5])])
        #expect(visits.received(.init(sound: .init(link: "4", rate: 48_000, data: sound))).isEmpty)
        #expect(visits.phones.devices?.map(\.name) == ["Safari on iPhone"] && visits.phones.devices?.first?.here == true)
    }

    @Test func aQuestionCarriesItsDetailAndItsOwnButtons() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        _ = opened(&visits, device, &phone, as: "9")
        let step = Data(SHA256.hash(data: Data("Send to Amy".utf8)))
        guard case .send(_, let message) = visits.ask("Send this to Amy in Messages?", detail: "Running ten minutes late.", choices: (no: "Don’t send", yes: "Send"), about: step, faceID: false).first
        else { throw SignIn.Problem.unknownChallenge }
        #expect(message.text == "Send this to Amy in Messages?" && message.detail == "Running ten minutes late." && message.choices == ["Don’t send", "Send"])
        guard case .send(_, let plain) = visits.ask("Open it?", about: step, faceID: false).first else { throw SignIn.Problem.unknownChallenge }
        #expect(plain.detail == nil && plain.choices == ["No", "Yes"])
    }

    @Test func forgettingThePhoneInUseEndsItsVisit() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        _ = opened(&visits, device, &phone, as: "4")
        #expect(visits.heard("4", text(PhoneMessage(.forget, id: device.id.uuidString))) == [.save, .rooms, .send("4", .init(.signedOut, text: "This phone was forgotten.")), .close("4"), .left(device.id)])
        #expect(visits.signIn.devices.isEmpty && visits.rooms(sealer: sealer).isEmpty)
    }

    @Test func disconnectingAtTheMacEndsTheVisitAndSignsThePhoneOut() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        #expect(visits.disconnect().isEmpty)
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        _ = opened(&visits, device, &phone, as: "5")
        #expect(visits.disconnect() == [.send("5", .init(.signedOut, text: "Disconnected at the Mac.")), .close("5"), .left(device.id)])
        #expect(visits.visitor == nil && !visits.signIn.isSignedIn(device.id))
        #expect(visits.heard("5", text(.init(.ask, text: "Hi"))) == [.close("5")])
    }

    @Test func thePhoneTakesChargeAtItsFirstRequestAndHearsHerVoiceInNumberedPieces() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        _ = opened(&visits, device, &phone, as: "6")
        #expect(visits.heard("6", text(PhoneMessage(.screen, on: true))) == [.screen(true)])
        #expect(!visits.isInCharge)
        #expect(visits.heard("6", text(PhoneMessage(.talk, on: true))) == [.tookCharge, .hear("6", true), .talk(true)])
        #expect(visits.heard("6", text(PhoneMessage(.ask, text: "Open Safari"))) == [.ask("Open Safari")])
        #expect(visits.isInCharge)
        #expect(visits.voice(7, Data([1, 2])) == [.voice("6", Data([0, 0, 0, 7, 1, 2]))])
        #expect(visits.heard("6", text(PhoneMessage(.played, id: "7"))) == [.played(7)])
        #expect(visits.heard("6", text(PhoneMessage(.played, id: "seven"))).isEmpty)
        #expect(visits.heard("6", text(PhoneMessage(.signOut))) == [.close("6"), .left(device.id)])
        #expect(!visits.isInCharge && visits.voice(8, Data([1])).isEmpty)
        var edit = PhoneMessage(.edit, name: "Jarvis")
        edit.fields = ["Calls you": "Tony"]
        for first in [PhoneMessage(.setting, text: "Off", name: "General/Chimes"), edit] {
            _ = opened(&visits, device, &phone, as: "9")
            #expect(visits.heard("9", text(first)).first == .tookCharge)
            _ = visits.heard("9", text(PhoneMessage(.signOut)))
        }
    }

    @Test func herVoiceBeingPlayedIsNotUseSoTheVisitStillEndsAfterTenMinutes() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        let start = Date.now
        _ = opened(&visits, device, &phone, as: "7", now: start)
        #expect(visits.heard("7", text(PhoneMessage(.played, id: "1")), now: start + 590) == [.played(1)])
        #expect(visits.tick(now: start + 600) == [.send("7", .init(.signedOut, text: "Signed out after 10 minutes without use.")), .close("7"), .left(device.id)])
    }

    @Test func theHelpersEventsReachTheVisitAndItsEffectsBecomeTheHelpersCommands() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        let hello = PhoneMessage(.hello, name: "MacBook Pro", version: "1.6.0")
        #expect(visits.received(.init(open: .init(link: "7", room: Visits.invitationRoom))) == [.send("7", hello)])
        #expect(visits.received(.init(heard: .init(link: "7", text: "not a message"))) == [.close("7")])
        #expect(visits.received(.init(heard: .init(link: "8", text: text(.init(.ask, text: "Hi"))))) == [.close("8")])
        #expect(visits.received(.init(bytes: .init(link: "7", kind: 1, data: Data([1])))).isEmpty)
        #expect(visits.received(.init(closed: .init(link: "7"))).isEmpty)
        #expect(visits.command(for: .send("7", hello), sealer: sealer) == .init(send: .init(link: "7", text: text(hello))))
        #expect(visits.command(for: .picture("7", Data([1, 2])), sealer: sealer) == .init(send: .init(link: "7", kind: HelperWire.Message.picture, data: Data([1, 2]))))
        #expect(visits.command(for: .voice("7", Data([1, 2])), sealer: sealer) == .init(send: .init(link: "7", kind: HelperWire.Message.voice, data: Data([1, 2]))))
        #expect(visits.command(for: .close("7"), sealer: sealer) == .init(close: "7"))
        #expect(visits.command(for: .trust("7"), sealer: sealer) == .init(trust: "7"))
        _ = visits.invite()
        #expect(visits.command(for: .rooms, sealer: sealer) == .init(listen: visits.rooms(sealer: sealer)))
        #expect([Visits.Effect.save, .stop, .skip, .remoteOff, .screen(true), .ask("Hi"), .tookCharge, .played(1)].allSatisfy { visits.command(for: $0, sealer: sealer) == nil })
    }
}
