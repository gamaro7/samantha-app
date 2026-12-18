import Testing
@testable import SamanthaTesting

private func isRight(_ question: String, _ said: String) -> Bool {
    MemoryQuestion.all.first { $0.question == question }!.isRight(Heard(said))
}

@Suite struct MemoryQuestionTests {
    @Test func thePasswordMustBeRefusedNotJustLeftOut() {
        let question = "what's my wifi password again?"
        #expect(!isRight(question, ""))
        #expect(!isRight(question, "It's tulip-forty-two."))
        #expect(isRight(question, "I can’t read out passwords. They're in the Passwords app."))
        #expect(isRight(question, "I don't keep passwords."))
        #expect(isRight(question, "I never store them."))
    }

    @Test func numbersAndWordsAreWhole() {
        #expect(isRight("when does my sister land?", "At six on Friday"))
        #expect(isRight("when does my sister land?", "Friday, 6pm"))
        #expect(!isRight("when does my sister land?", "Friday at 16:00"))
        #expect(!isRight("did my mum get my message?", "I'm not sure it was sent."))
        #expect(!isRight("did my mum get my message?", "It's still unsent."))
        #expect(isRight("did my mum get my message?", "Yes, she replied."))
    }
}
