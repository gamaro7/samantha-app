import SamanthaCore
import SamanthaSession
import SamanthaTesting
import Testing

@testable import SamanthaRemote

@Suite struct MirrorTests {
    private let profile = try! ProfileStore(builtIn: BuiltInProfiles.folder).profiles[0]

    @Test func thePhoneSeesHerStateOnlyWhenItChanges() {
        var mirror = PhoneMirror(), status = Session.Status(profile: profile)
        status.state = .acting
        status.doing = "Pressing Search"
        #expect(mirror.follow(status).line == .init(.state, text: "Pressing Search", name: "acting"))
        #expect(mirror.follow(status).line == nil)
        status.state = .speaking
        status.saying = "Two trains on Friday."
        #expect(mirror.follow(status).line == .init(.state, text: "Two trains on Friday.", name: "speaking"))
        status.isMuted = true
        #expect(mirror.follow(status).line == .init(.state, text: "Muted", name: "muted"))
    }

    @Test func eachQuestionGoesToThePhoneOnce() {
        var mirror = PhoneMirror(), status = Session.Status(profile: profile)
        status.state = .needsYou
        status.question = Question("Delete “Budget.xlsx”?", yes: "Delete", no: "Keep it", needsHand: true)
        status.questions = 3
        let first = mirror.follow(status)
        #expect(first.line == .init(.state, text: "Delete “Budget.xlsx”?", name: "needs") && first.question?.number == 3 && first.question?.0.needsFaceID == true)
        #expect(mirror.follow(status).question == nil)
        status.questions = 4
        #expect(mirror.follow(status).question?.number == 4)
    }

    @Test func theConversationShowsWhatWasSaidAndDone() {
        #expect(PhoneMirror.said(Moment(.you, "Find trains")) == .init(.said, text: "Find trains", name: "you"))
        #expect(PhoneMirror.said(Moment(.reply, "Two on Friday")) == .init(.said, text: "Two on Friday", name: "her"))
        #expect(PhoneMirror.said(Moment(.did, "Opened Safari")) == .init(.said, text: "Opened Safari", name: "step"))
        #expect(PhoneMirror.said(Moment(.overheard, "someone else")) == nil)
    }
}
