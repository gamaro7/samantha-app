import CryptoKit
import Foundation
import SamanthaCore
import Synchronization
import SamanthaTesting
import Testing

@testable import SamanthaRemote

private let site = "example.github.io", origin = "https://example.github.io"
private let numbers = Atomic<Int>(0)

@Suite final class VisitsTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "samantha-visits-\(UUID().uuidString)", directoryHint: .isDirectory)
    deinit { try? FileManager.default.removeItem(at: folder) }
    private var sealer: Sealer { Sealer(file: folder.appending(path: "Seal"), chip: .software) }
    private let link = Data((0..<32).map { _ in UInt8.random(in: 0...255) })

    private func text(_ message: PhoneMessage) -> String { text(message, number: numbers.add(1, ordering: .relaxed).newValue) }

    private func text(_ message: PhoneMessage, number: Int) -> String {
        var numbered = message
        numbered.number = number
        return numbered.json
    }

    private func told(_ message: PhoneMessage, _ number: Int) -> PhoneMessage {
        var numbered = message
        numbered.number = number
        return numbered
    }

    private func bytes(_ number: Int) -> Data { Data([0, 0, UInt8(number >> 8), UInt8(number & 255)]) }

    private func resume(_ token: String?, last: Int) -> String {
        var message = PhoneMessage(.resume)
        (message.token, message.last) = (token, last)
        return message.json
    }

    private func token(_ effects: [Visits.Effect]) -> String? {
        effects.lazy.compactMap { effect -> String? in
            guard case .send(_, let message) = effect, [.signedIn, .resumed].contains(message.type) else { return nil }
            return message.token
        }.first
    }

    private func signed(_ type: PhoneMessage.Kind, _ answer: (clientData: Data, authenticatorData: Data, signature: Data), by phone: SoftPasskey, name: String? = nil, id: String? = nil, yes: Bool? = nil) -> String {
        var message = PhoneMessage(type, name: name, id: id, yes: yes)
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
        #expect(Array(effects.dropLast()) == [.trust(link), .send(link, .init(.offered))] && pending.name == "Safari on iPhone" && pending.code == SignIn.code(secret, phone.id))
        let done = visits.pair(sealer: sealer)
        guard let device = visits.signIn.devices.last else { throw SignIn.Problem.nothingToPair }
        #expect(done == [.send(link, .init(.paired)), .save, .rooms])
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

    @Test func aPasskeyUsedInAnotherBrowserShowsThatBrowserOnlyOnceItIsChecked() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro"), phone = SoftPasskey(site: site, origin: origin), stranger = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        _ = visits.opened("2", room: device.id.uuidString)
        _ = visits.heard("2", signed(.open, stranger.sign(SoftPasskey.opening(at: .now)), by: stranger, name: "Edge on Windows"))
        #expect(visits.signIn.devices.map(\.name) == ["Safari on iPhone"])
        _ = visits.opened("3", room: device.id.uuidString)
        let effects = visits.heard("3", signed(.open, phone.sign(SoftPasskey.opening(at: .now)), by: phone, name: "Chrome <b>on</b> Mac"))
        #expect(visits.signIn.devices.map(\.name) == ["Chrome b on b Mac"] && effects.last == .save)
        #expect(visits.phones.devices?.map(\.name) == ["Chrome b on b Mac"])
    }

    @Test func untilSheIsReadyOnlySettingsChangeAndTheMacIsNotCovered() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro"), phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        visits.notReady = "Samantha is getting ready"
        #expect(opened(&visits, device, &phone, as: "2").contains(.visit(device.id)))
        var edit = PhoneMessage(.edit, name: "Jarvis")
        edit.fields = ["Voice": "George, British"]
        #expect(visits.heard("2", text(PhoneMessage(.setting, text: "Off", name: "General/Chimes"))) == [.setting("General/Chimes", "Off")])
        #expect(visits.heard("2", text(edit)) == [.edit("Jarvis", ["Voice": "George, British"])])
        for request in [PhoneMessage(.ask, text: "Open Safari"), PhoneMessage(.talk, on: true)] {
            let effects = visits.heard("2", text(request))
            guard case .send("2", let answer) = effects.first, effects.count == 1 else { Issue.record("\(request.type): \(effects)"); continue }
            #expect(answer.type == .said && answer.text == "Samantha is getting ready" && answer.name == "step")
        }
        visits.notReady = nil
        #expect(visits.heard("2", text(PhoneMessage(.ask, text: "Open Safari"))) == [.tookCharge, .ask("Open Safari")])
    }

    @Test func aPhoneTheChipCannotSealIsNotPairedAndBothSidesAreTold() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        let secret = visits.invite()
        _ = visits.opened("1", room: Visits.invitationRoom)
        let made = SoftPasskey(site: site, origin: origin).register(SignIn.Invitation(secret: secret, expires: .now).challenge)
        var message = PhoneMessage(.pair, name: "Device")
        (message.clientData, message.attestation, message.link) = (made.clientData.base64URL, made.attestation.base64URL, link.base64URL)
        _ = visits.heard("1", text(message))
        let effects = visits.pair(sealer: Sealer(file: folder.appending(path: "none/Seal"), chip: .missing))
        guard case .failed(let why) = effects.first else { Issue.record("No failure"); return }
        #expect(why.hasPrefix("The device couldn’t be paired: ") && why.count > 35, "\(why)")
        #expect(Array(effects.dropFirst()) == [.send("1", .init(.declined)), .close("1"), .rooms] && visits.signIn.devices.isEmpty)
        #expect(visits.pair(sealer: sealer).isEmpty)
    }

    @Test func aVisitStartsOnlyWithFaceIDAndCarriesRequests() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        _ = visits.opened("5", room: device.id.uuidString)
        #expect(visits.heard("5", text(PhoneMessage(.ask, text: "Open Safari"))) == [.close("5")])
        #expect(visits.heard("5", "not json") == [.close("5")])
        let effects = opened(&visits, device, &phone, as: "6")
        var signedIn = PhoneMessage(.signedIn, name: "Safari on iPhone")
        signedIn.token = token(effects)
        #expect(effects == [.trust("6"), .send("6", signedIn), .visit(device.id), .save])
        #expect(signedIn.token.flatMap(Data.init(base64URL:))?.count == 32)
        #expect(visits.visitor == device.id)
        #expect(visits.heard("6", text(PhoneMessage(.ask, text: "Open Safari"))) == [.tookCharge, .ask("Open Safari")])
        #expect(visits.heard("6", text(PhoneMessage(.stop))) == [.stop])
        #expect(visits.heard("6", text(PhoneMessage(.screen, on: true))) == [.screen(true)])
        #expect(visits.heard("6", text(PhoneMessage(.remoteOff))) == [.remoteOff])
        #expect(visits.tell(.init(.said, text: "Done")) == [.send("6", told(.init(.said, text: "Done"), 1))])
        #expect(visits.show(Data([1, 2])) == [.picture("6", bytes(2) + Data([1, 2]))])
        #expect(visits.heard("6", text(PhoneMessage(.signOut))) == [.send("6", .init(.signedOut, text: "You signed out.")), .close("6"), .left(device.id)])
        #expect(visits.visitor == nil && visits.tell(.init(.said, text: "Done")).isEmpty && visits.show(Data([1])).isEmpty)
    }

    @Test func theScreenIsSentOnceItChangedAndTheLastPictureArrived() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro"), phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        #expect(!visits.awaitsPicture)
        _ = opened(&visits, device, &phone, as: "6")
        let arrived = PhoneMessage(.played, id: "picture")
        #expect(visits.awaitsPicture)
        #expect(visits.showChange(Data([1])) == [.picture("6", bytes(1) + Data([1]))])
        #expect(!visits.awaitsPicture && visits.showChange(Data([2])).isEmpty)
        #expect(visits.heard("6", text(arrived)).isEmpty)
        #expect(visits.awaitsPicture && visits.showChange(Data([1])).isEmpty)
        #expect(visits.showChange(Data([2])) == [.picture("6", bytes(2) + Data([2]))])
        #expect(visits.show(Data([2])) == [.picture("6", bytes(3) + Data([2]))])
        #expect(visits.heard("6", text(arrived)).isEmpty && visits.awaitsPicture)
        #expect(visits.heard("6", text(.init(.screen, on: true))) == [.screen(true)])
        #expect(visits.showChange(Data([2])) == [.picture("6", bytes(4) + Data([2]))])
        _ = visits.heard("6", text(arrived))
        _ = visits.closed("6")
        #expect(!visits.awaitsPicture)
    }

    @Test func soundStillOnItsWayIsDroppedOnceTheMicrophoneIsOff() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro"), phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone), piece = HelperWire.Event(sound: .init(link: "6", rate: 48_000, data: Data([0, 64]).base64EncodedString()))
        _ = opened(&visits, device, &phone, as: "6")
        #expect(visits.received(piece).isEmpty)
        _ = visits.heard("6", text(.init(.talk, on: true)))
        #expect(visits.received(piece) == [.sound(rate: 48_000, [0.5])])
        #expect(visits.heard("6", text(.init(.talk, on: false))) == [.hear("6", false), .talk(false)])
        #expect(visits.received(piece).isEmpty)
    }

    @Test func picturesDontKeepAForgottenDeviceSignedIn() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro"), phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone), start = Date.now
        _ = opened(&visits, device, &phone, as: "6", now: start)
        for second in stride(from: 1.0, to: SignIn.idle, by: 60) {
            _ = visits.showChange(Data([UInt8(second / 60)]))
            _ = visits.heard("6", text(.init(.played, id: "picture")), now: start + second)
            #expect(visits.awaitsPicture)
        }
        #expect(visits.tick(now: start + SignIn.idle + 1).contains(.left(device.id)))
    }

    @Test func oneVisitAtATimeAndTenMinutesIdleEndsIt() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin), other = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone), second = try paired(&visits, other)
        let start = Date.now
        _ = opened(&visits, device, &phone, as: "7", now: start)
        let taken = opened(&visits, second, &other, as: "8", now: start)
        #expect(taken.contains(.send("7", .init(.signedOut, text: "Another device signed in."))) && taken.contains(.close("7")) && taken.contains(.left(device.id)))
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
        #expect(visits.heard("3", text(PhoneMessage(.setting, text: "Off", name: "General/Chimes"))) == [.setting("General/Chimes", "Off")], "A tap in Settings covers nothing")
        #expect(visits.heard("3", text(PhoneMessage(.setting, text: "Off"))).isEmpty)
        var edit = PhoneMessage(.edit, name: "Jarvis")
        edit.fields = ["Calls you": "Tony"]
        #expect(visits.heard("3", text(edit)) == [.edit("Jarvis", ["Calls you": "Tony"])])
        edit.fields = [:]
        #expect(visits.heard("3", text(edit)).isEmpty)
        #expect(visits.heard("3", text(PhoneMessage(.talk, on: true))) == [.tookCharge, .hear("3", true), .talk(true)])
        #expect(visits.command(for: .hear("3", true), sealer: sealer) == .init(hear: .init(link: "3", on: true)))
        let sound = Data([0, 64]).base64EncodedString()
        #expect(visits.received(.init(sound: .init(link: "3", rate: 48_000, data: sound))) == [.sound(rate: 48_000, [0.5])])
        #expect(visits.received(.init(sound: .init(link: "4", rate: 48_000, data: sound))).isEmpty)
        #expect(visits.phones.devices?.map(\.name) == ["Safari on iPhone"] && visits.phones.devices?.first?.here == true)
    }

    @Test func aLockedMacIsUnlockedOnlyByFaceIDOnItsOwnChallengeAndThenThePhoneTakesCharge() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        #expect(visits.askToUnlock("Samantha can unlock it").isEmpty)
        _ = opened(&visits, device, &phone, as: "8")
        func asked(now: Date = .now) throws -> (id: String, challenge: Data) {
            guard case .send("8", let message) = visits.askToUnlock("Samantha can unlock it", now: now).first, message.type == .locked, message.on == true, message.text == "Samantha can unlock it",
                let id = message.id, let challenge = message.challenge.flatMap(Data.init(base64URL:))
            else { throw SignIn.Problem.unknownChallenge }
            return (id, challenge)
        }
        let first = try asked(), second = try asked()
        #expect(visits.heard("8", text(PhoneMessage(.answer, id: first.id, yes: true))) == [.unlock(false)])
        #expect(visits.heard("8", signed(.answer, phone.sign(first.challenge), by: phone, id: second.id, yes: true)) == [.unlock(false)])
        #expect(!visits.isInCharge)
        let third = try asked(), answer = phone.sign(third.challenge)
        #expect(visits.heard("8", signed(.answer, answer, by: phone, id: third.id, yes: true)) == [.tookCharge, .unlock(true)])
        #expect(visits.isInCharge)
        #expect(visits.heard("8", signed(.answer, answer, by: phone, id: third.id, yes: true)).isEmpty)
        let late = try asked()
        #expect(visits.heard("8", signed(.answer, phone.sign(late.challenge), by: phone, id: late.id, yes: true), now: .now + 121) == [.unlock(false)])
        guard case .send(_, let question) = visits.ask("Delete “Budget.xlsx”?", about: Data([1]), faceID: true).first, let id = question.id, let challenge = question.challenge.flatMap(Data.init(base64URL:)) else {
            throw SignIn.Problem.unknownChallenge
        }
        let unlocking = try asked()
        #expect(visits.heard("8", signed(.answer, phone.sign(challenge), by: phone, id: unlocking.id, yes: true)) == [.unlock(false)])
        #expect(visits.heard("8", signed(.answer, phone.sign(unlocking.challenge), by: phone, id: id, yes: true)) == [.answer(id, yes: false, faceID: false)])
    }

    @Test func aTouchAtTheMacKeepsThePhoneSignedInButOnlyFaceIDPutsItInChargeAgain() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        #expect(visits.shutOut().isEmpty)
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        _ = opened(&visits, device, &phone, as: "8")
        #expect(visits.shutOut().isEmpty)
        #expect(visits.heard("8", text(PhoneMessage(.talk, on: true))) == [.tookCharge, .hear("8", true), .talk(true)])
        guard case .send(_, let question) = visits.ask("Delete “Budget.xlsx”?", about: Data([1]), faceID: false).first, let id = question.id else { throw SignIn.Problem.unknownChallenge }
        #expect(visits.shutOut() == [.hear("8", false), .talk(false), .leftCharge])
        #expect(visits.shutOut().isEmpty)
        #expect(visits.visitor == device.id && visits.signIn.isSignedIn(device.id) && !visits.isInCharge)
        #expect(visits.heard("8", text(PhoneMessage(.ask, text: "Open Safari"))) == [.shutOut])
        #expect(visits.heard("8", text(PhoneMessage(.talk, on: true))) == [.shutOut])
        #expect(visits.heard("8", text(PhoneMessage(.answer, id: id, yes: true))).isEmpty)
        #expect(visits.heard("8", text(PhoneMessage(.screen, on: true))) == [.screen(true)])
        #expect(!visits.isInCharge)
        guard case .send("8", let locked) = visits.askToUnlock("Someone touched this Mac, so it locked.").first, let unlock = locked.id, let challenge = locked.challenge.flatMap(Data.init(base64URL:)) else {
            throw SignIn.Problem.unknownChallenge
        }
        #expect(visits.heard("8", signed(.answer, phone.sign(challenge), by: phone, id: unlock, yes: true)) == [.tookCharge, .unlock(true)])
        #expect(visits.heard("8", text(PhoneMessage(.ask, text: "Open Safari"))) == [.ask("Open Safari")])
    }

    @Test func unlockingAtTheMacLetsAPhoneThatWasShutOutBackIn() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        let given = token(opened(&visits, device, &phone, as: "8"))
        _ = visits.heard("8", text(PhoneMessage(.ask, text: "Hi")))
        _ = visits.closed("8")
        #expect(visits.shutOut() == [.leftCharge])
        #expect(visits.visitor == device.id)
        _ = visits.opened("9", room: device.id.uuidString)
        #expect(token(visits.heard("9", resume(given, last: 0))) != nil)
        #expect(visits.heard("9", text(PhoneMessage(.ask, text: "Open Safari"))) == [.shutOut])
        visits.letIn()
        #expect(visits.heard("9", text(PhoneMessage(.ask, text: "Open Safari"))) == [.tookCharge, .ask("Open Safari")])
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

    @Test func aCardThatEndedAtTheMacLeavesTheDeviceAndTakesNoAnswer() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        _ = opened(&visits, device, &phone, as: "9")
        guard case .send(_, let first) = visits.ask("Quit Pages?", about: Data([1]), faceID: false).first, let ended = first.id,
            case .send(_, let second) = visits.ask("Send this to Amy?", about: Data([2]), faceID: false).first, let open = second.id
        else { throw SignIn.Problem.unknownChallenge }
        guard case .send("9", let message) = visits.close(ended).first else { throw SignIn.Problem.unknownChallenge }
        #expect(message.type == .answered && message.id == ended)
        #expect(visits.close(ended).isEmpty, "It is taken away once")
        #expect(visits.heard("9", text(PhoneMessage(.answer, id: ended, yes: true))).isEmpty)
        #expect(visits.heard("9", text(PhoneMessage(.answer, id: open, yes: true))) == [.answer(open, yes: true, faceID: false)])
        #expect(visits.close(open).isEmpty, "The device answered it itself")
    }

    @Test func forgettingThePhoneInUseEndsItsVisit() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        _ = opened(&visits, device, &phone, as: "4")
        #expect(visits.heard("4", text(PhoneMessage(.forget, id: device.id.uuidString))) == [.save, .rooms, .send("4", .init(.signedOut, text: "This device was forgotten.")), .close("4"), .left(device.id)])
        #expect(visits.signIn.devices.isEmpty && visits.rooms(sealer: sealer).isEmpty)
    }

    @Test func disconnectingAtTheMacEndsTheVisitAndSignsThePhoneOut() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        #expect(visits.disconnect(saying: "Disconnected at the Mac.").isEmpty)
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        _ = opened(&visits, device, &phone, as: "5")
        #expect(visits.disconnect(saying: "Disconnected at the Mac.") == [.send("5", .init(.signedOut, text: "Disconnected at the Mac.")), .close("5"), .left(device.id)])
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
        #expect(visits.voice(7, Data([1, 2])) == [.voice("6", bytes(1) + Data([0, 0, 0, 7, 1, 2]))])
        #expect(visits.heard("6", text(PhoneMessage(.played, id: "7"))) == [.played(7)])
        #expect(visits.heard("6", text(PhoneMessage(.played, id: "seven"))).isEmpty)
        #expect(visits.heard("6", text(PhoneMessage(.signOut))) == [.send("6", .init(.signedOut, text: "You signed out.")), .close("6"), .left(device.id)])
        #expect(!visits.isInCharge && visits.voice(8, Data([1])) == [.unheard], "Her voice waits for nobody")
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
        #expect(visits.command(for: .send("7", hello), sealer: sealer) == .init(send: .init(link: "7", text: hello.json)))
        #expect(visits.command(for: .picture("7", Data([1, 2])), sealer: sealer) == .init(send: .init(link: "7", kind: HelperWire.Message.picture, data: Data([1, 2]))))
        #expect(visits.command(for: .voice("7", Data([1, 2])), sealer: sealer) == .init(send: .init(link: "7", kind: HelperWire.Message.voice, data: Data([1, 2]))))
        #expect(visits.command(for: .close("7"), sealer: sealer) == .init(close: "7"))
        #expect(visits.command(for: .trust("7"), sealer: sealer) == .init(trust: "7"))
        _ = visits.invite()
        #expect(visits.command(for: .rooms, sealer: sealer) == .init(listen: visits.rooms(sealer: sealer)))
        #expect([Visits.Effect.save, .stop, .remoteOff, .screen(true), .ask("Hi"), .tookCharge, .played(1)].allSatisfy { visits.command(for: $0, sealer: sealer) == nil })
    }

    @Test func aDroppedLinkResumesWithItsTokenAndNothingIsLostOrDoneTwice() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        let start = Date.now
        let first = token(opened(&visits, device, &phone, as: "6", now: start))
        #expect(visits.tell(.init(.said, text: "One")) == [.send("6", told(.init(.said, text: "One"), 1))])
        #expect(visits.heard("6", text(.init(.ask, text: "Hi"), number: 10), now: start) == [.tookCharge, .ask("Hi")])
        #expect(visits.heard("6", text(.init(.ask, text: "Hi"), number: 10), now: start).isEmpty)
        #expect(visits.heard("6", text(.init(.stop), number: 9), now: start).isEmpty)
        #expect(visits.heard("6", text(.init(.talk, on: true), number: 11), now: start) == [.hear("6", true), .talk(true)])

        #expect(visits.closed("6", now: start) == [.talk(false)])
        #expect(visits.visitor == device.id && visits.isInCharge)
        #expect(visits.tell(.init(.said, text: "Two")).isEmpty)
        #expect(visits.voice(3, Data([9])).isEmpty)
        #expect(visits.show(Data([1])).isEmpty && visits.show(Data([2])).isEmpty)
        #expect(visits.received(.init(sound: .init(link: "6", rate: 48_000, data: Data([0, 64]).base64EncodedString()))).isEmpty)

        _ = visits.opened("7", room: device.id.uuidString)
        #expect(visits.heard("7", text(.init(.ask, text: "Hi"), number: 12)) == [.close("7")])
        _ = visits.opened("8", room: device.id.uuidString)
        let refused: [Visits.Effect] = [.send("8", .init(.signedOut, text: "The link to your Mac closed.")), .close("8")]
        #expect(visits.heard("8", resume(Data(repeating: 1, count: 32).base64URL, last: 1), now: start + 5) == refused)
        #expect(visits.heard("8", resume(first, last: 9), now: start + 5) == refused)
        _ = visits.opened("9", room: device.id.uuidString)
        let back = visits.heard("9", resume(first, last: 1), now: start + 5)
        var resumed = PhoneMessage(.resumed)
        (resumed.token, resumed.last) = (token(back), 11)
        #expect(back == [.trust("9"), .send("9", resumed), .send("9", told(.init(.said, text: "Two"), 2)), .voice("9", bytes(3) + Data([0, 0, 0, 3, 9])), .picture("9", bytes(5) + Data([2]))])
        #expect(resumed.token != first && resumed.token.flatMap(Data.init(base64URL:))?.count == 32)
        #expect(visits.heard("9", text(.init(.talk, on: true), number: 11), now: start + 5).isEmpty)
        #expect(visits.heard("9", text(.init(.ask, text: "Still there?"), number: 12), now: start + 5) == [.ask("Still there?")])
        #expect(visits.tell(.init(.said, text: "Three")) == [.send("9", told(.init(.said, text: "Three"), 6))])

        _ = visits.closed("9", now: start + 6)
        _ = visits.opened("10", room: device.id.uuidString)
        #expect(visits.heard("10", resume(first, last: 6), now: start + 7).first == .send("10", .init(.signedOut, text: "The link to your Mac closed.")))
    }

    @Test func aResumeWhoseAnswerNeverArrivedCanBeTriedAgain() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        let first = token(opened(&visits, device, &phone, as: "6"))
        for link in ["7", "8"] {
            _ = visits.closed(link)
            _ = visits.opened(link, room: device.id.uuidString)
            #expect(visits.heard(link, resume(first, last: 0)).first != .send(link, .init(.signedOut, text: "The link to your Mac closed.")), "\(link)")
            _ = visits.closed(link)
        }
        _ = visits.opened("9", room: device.id.uuidString)
        let last = token(visits.heard("9", resume(first, last: 0)))
        #expect(visits.heard("9", text(.init(.ask, text: "Hi"), number: 1)) == [.tookCharge, .ask("Hi")])
        _ = visits.closed("9")
        _ = visits.opened("10", room: device.id.uuidString)
        #expect(visits.heard("10", resume(first, last: 0)).last == .close("10"))
        _ = visits.opened("11", room: device.id.uuidString)
        #expect(visits.heard("11", resume(last, last: 0)).first == .trust("11"))
    }

    @Test func aPhoneAwayForAMinuteHasLeftAndMustSignInAgain() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        let start = Date.now
        let first = token(opened(&visits, device, &phone, as: "6", now: start))
        #expect(visits.closed("6", now: start).isEmpty)
        #expect(visits.tick(now: start + 59).isEmpty)
        #expect(visits.tick(now: start + 60) == [.left(device.id)])
        #expect(visits.visitor == nil && !visits.isInCharge)
        _ = visits.opened("7", room: device.id.uuidString)
        #expect(visits.heard("7", resume(first, last: 0), now: start + 61) == [.send("7", .init(.signedOut, text: "The link to your Mac closed.")), .close("7")])

        let again = token(opened(&visits, device, &phone, as: "8", now: start + 62))
        _ = visits.closed("8", now: start + 63)
        #expect(visits.disconnect(saying: "Disconnected at the Mac.") == [.left(device.id)])
        _ = visits.opened("9", room: device.id.uuidString)
        #expect(visits.heard("9", resume(again, last: 0), now: start + 64).last == .close("9"))

        _ = opened(&visits, device, &phone, as: "10", now: start + 65)
        _ = visits.closed("10", now: start + 66)
        let replaced = opened(&visits, device, &phone, as: "11", now: start + 67)
        #expect(!replaced.contains(.left(device.id)) && !replaced.contains(.close("10")) && visits.visitor == device.id)
    }

    @Test func aTaskKeepsTheVisitAndTheTenMinutesStartWhenItEnds() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro"), phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone), start = Date.now
        _ = opened(&visits, device, &phone, as: "6", now: start)
        for second in stride(from: 5.0, through: 1_800, by: 5) { #expect(visits.tick(isAtWork: true, now: start + second).isEmpty) }
        #expect(visits.tick(now: start + 1_800 + 599).isEmpty)
        #expect(visits.tick(now: start + 1_800 + 600) == [.send("6", .init(.signedOut, text: "Signed out after 10 minutes without use.")), .close("6"), .left(device.id)])
    }

    @Test func aTaskGoesOnWithoutTheDeviceAndTheVisitEndsAMinuteAfterIt() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro"), phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone), start = Date.now
        let given = token(opened(&visits, device, &phone, as: "6", now: start))
        _ = visits.heard("6", text(.init(.ask, text: "Tidy my notes")), now: start)
        _ = visits.closed("6", now: start)
        #expect(visits.tick(isAtWork: true, now: start + 59).isEmpty)
        #expect(visits.tick(isAtWork: true, now: start + 60) == [.unheard], "Her voice waits for nobody")
        #expect(visits.tick(isAtWork: true, now: start + 65).isEmpty)
        #expect(visits.voice(4, Data([1])) == [.unheard] && visits.show(Data([2])).isEmpty && !visits.awaitsPicture)
        _ = visits.opened("7", room: device.id.uuidString)
        #expect(visits.heard("7", resume(given, last: 0), now: start + 66).last == .close("7"), "After a minute away, only Face ID gets back in")
        for second in stride(from: 70.0, through: 1_200, by: 5) { #expect(visits.tick(isAtWork: true, now: start + second).isEmpty) }
        #expect(visits.isInCharge && visits.visitor == device.id)
        #expect(visits.tick(now: start + 1_259).isEmpty)
        #expect(visits.tick(now: start + 1_260) == [.left(device.id)])
    }

    @Test func signingInAgainTakesTheRunningVisitOverAndShowsWhatWasSaid() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro"), phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone), start = Date.now
        _ = opened(&visits, device, &phone, as: "6", now: start)
        _ = visits.heard("6", text(.init(.ask, text: "Tidy my notes")), now: start)
        _ = visits.tell(.init(.said, text: "On it.", name: "her"))
        guard case .send(_, let question) = visits.ask("Delete the old note?", about: Data([1]), faceID: false).first, let id = question.id else { throw SignIn.Problem.unknownChallenge }
        _ = visits.closed("6", now: start)
        _ = visits.tick(isAtWork: true, now: start + 60)
        #expect(visits.tell(.init(.said, text: "Moved a note", name: "step")).isEmpty)
        let back = opened(&visits, device, &phone, as: "7", now: start + 300)
        #expect(!back.contains(.left(device.id)) && back.contains(.visit(device.id)) && back.contains(.unheard) && visits.isInCharge)
        let said = [Visits.Effect.send("7", told(.init(.said, text: "On it.", name: "her"), 1)), .send("7", told(.init(.said, text: "Moved a note", name: "step"), 2))]
        #expect(Array(back.suffix(4)) == said + [.visit(device.id), .save])
        #expect(visits.heard("7", text(.init(.answer, id: id, yes: true)), now: start + 301).isEmpty, "An old question can’t be answered any more")
        #expect(visits.heard("7", text(.init(.ask, text: "Go on")), now: start + 302) == [.ask("Go on")])
    }

    @Test func whatSheSaidWithoutTheDeviceWaitsForItsNextSignInOnly() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin), other = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone), second = try paired(&visits, other), start = Date.now
        func said(_ effects: [Visits.Effect]) -> [String] {
            effects.compactMap { if case .send(_, let message) = $0, message.type == .said { message.text } else { nil } }
        }
        func work(from begun: Date) {
            _ = visits.closed("6", now: begun)
            _ = visits.tick(isAtWork: true, now: begun + 60)
            _ = visits.tell(.init(.said, text: "Your notes are tidy.", name: "her"))
            #expect(visits.tick(now: begun + 120) == [.left(device.id)])
        }
        _ = opened(&visits, device, &phone, as: "6", now: start)
        work(from: start)
        #expect(said(opened(&visits, second, &other, as: "7", now: start + 130)).isEmpty)
        #expect(said(opened(&visits, device, &phone, as: "8", now: start + 140)) == ["Your notes are tidy."])
        _ = visits.heard("8", text(.init(.signOut)), now: start + 141)
        #expect(said(opened(&visits, device, &phone, as: "6", now: start + 150)).isEmpty, "Shown once")
        _ = visits.tell(.init(.said, text: "Hi.", name: "her"))
        _ = visits.closed("6", now: start + 151)
        #expect(visits.tick(now: start + 211) == [.left(device.id)])
        #expect(said(opened(&visits, device, &phone, as: "9", now: start + 220)).isEmpty, "She did nothing without the device")
    }

    @Test func aTaskKeepsNobodyInWhoWasSentAwayOrIsNotTheDevice() throws {
        var phone = SoftPasskey(site: site, origin: origin), other = SoftPasskey(site: site, origin: origin)
        func atWork(_ visits: inout Visits) throws -> (PairedDevice, PairedDevice, Date) {
            visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
            (phone, other) = (SoftPasskey(site: site, origin: origin), SoftPasskey(site: site, origin: origin))
            let device = try paired(&visits, phone), second = try paired(&visits, other), start = Date.now
            _ = opened(&visits, device, &phone, as: "6", now: start)
            _ = visits.heard("6", text(.init(.ask, text: "Tidy my notes")), now: start)
            _ = visits.closed("6", now: start)
            _ = visits.tick(isAtWork: true, now: start + 60)
            return (device, second, start + 61)
        }
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var (device, second, now) = try atWork(&visits)
        _ = visits.opened("7", room: device.id.uuidString)
        let wrong = visits.heard("7", signed(.open, other.sign(SoftPasskey.opening(at: now)), by: other), now: now)
        #expect(wrong.last == .close("7") && !wrong.contains(.visit(device.id)) && visits.isInCharge)
        let taken = opened(&visits, second, &other, as: "8", now: now)
        #expect(taken.contains(.left(device.id)) && !visits.isInCharge && visits.visitor == second.id)

        (device, second, now) = try atWork(&visits)
        #expect(visits.disconnect(saying: "Disconnected at the Mac.") == [.left(device.id)])
        #expect(visits.tick(isAtWork: true, now: now).isEmpty && visits.visitor == nil)

        (device, second, now) = try atWork(&visits)
        #expect(visits.forget(device.id) == [.save, .rooms, .left(device.id)])

        (device, second, now) = try atWork(&visits)
        #expect(visits.shutOut() == [.leftCharge])
        _ = opened(&visits, device, &phone, as: "9", now: now)
        #expect(visits.heard("9", text(.init(.ask, text: "Go on")), now: now) == [.shutOut], "A touch at the Mac still needs the unlock")
        #expect(!visits.isInCharge)
    }

    @Test func onlyTheNewestPictureWaitsAndTooMuchWhileAwayMeansSigningInAgain() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        let first = token(opened(&visits, device, &phone, as: "6"))
        _ = visits.closed("6")
        let piece = Data(count: Visits.keptBytes / 2 + 1)
        _ = visits.voice(1, piece)
        _ = visits.voice(2, piece)
        _ = visits.opened("7", room: device.id.uuidString)
        #expect(visits.heard("7", resume(first, last: 0)).last == .close("7"))
        _ = visits.opened("8", room: device.id.uuidString)
        let back = visits.heard("8", resume(first, last: 1))
        #expect(back.count == 3 && back.last == .voice("8", bytes(2) + Data([0, 0, 0, 2]) + piece))
    }

    @Test func aResumeReplacesALinkTheMacHasNotSeenDrop() throws {
        var visits = Visits(signIn: SignIn(origin: origin, site: site), version: "1.6.0", mac: "MacBook Pro")
        var phone = SoftPasskey(site: site, origin: origin)
        let device = try paired(&visits, phone)
        let first = token(opened(&visits, device, &phone, as: "6"))
        #expect(visits.heard("6", text(.init(.talk, on: true), number: 1)) == [.tookCharge, .hear("6", true), .talk(true)])
        #expect(visits.tell(.init(.said, text: "One")) == [.send("6", told(.init(.said, text: "One"), 1))])
        _ = visits.opened("7", room: device.id.uuidString)
        let back = visits.heard("7", resume(first, last: 0))
        var resumed = PhoneMessage(.resumed)
        (resumed.token, resumed.last) = (token(back), 1)
        #expect(back == [.close("6"), .talk(false), .trust("7"), .send("7", resumed), .send("7", told(.init(.said, text: "One"), 1))])
        #expect(visits.closed("6").isEmpty && visits.visitor == device.id)
        #expect(visits.heard("7", text(.init(.ask, text: "Hi"), number: 2)) == [.ask("Hi")])
        _ = visits.opened("8", room: device.id.uuidString)
        #expect(visits.heard("8", resume(first, last: 1)).last == .close("8"))
        #expect(visits.heard("7", resume(token(back), last: 1)).last == .close("7"))
    }
}

