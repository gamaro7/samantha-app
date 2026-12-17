import Testing
@testable import SamanthaCore

@Suite struct AssistantTests {
    private let before = """
        ✻ Welcome to Claude Code!

        ⏺ The last test still fails.

        ╭──────────────────────────────────────────╮
        │ >                                        │
        ╰──────────────────────────────────────────╯
          ? for shortcuts
        """.split(separator: "\n").map(String.init)

    @Test func onlyTheAnswerIsLeft() {
        let now = """
            ✻ Welcome to Claude Code!

            ⏺ The last test still fails.

            > Fix the failing test in the date
              parser and tell me what was wrong

            ⏺ The parser read the month first. I fixed that, and all
              12 tests pass now.

            ╭──────────────────────────────────────────╮
            │ >                                        │
            ╰──────────────────────────────────────────╯
              ? for shortcuts
            """.split(separator: "\n").map(String.init)
        let message = "Fix the failing test in the date parser, and tell me what was wrong."
        #expect(Assistant.answer(in: now, since: before, to: message) == "The parser read the month first. I fixed that, and all\n12 tests pass now.")
        #expect(Assistant.answer(in: before, since: before, to: message).isEmpty)
        #expect(!Assistant.isWorking(now))
    }

    @Test func aRepeatedAnswerCountsAgain() {
        #expect(Assistant.answer(in: ["Done.", "> again", "Done."], since: ["Done."], to: "again") == "Done.")
    }

    @Test func itIsStillWorking() {
        for line in ["✶ Brewing… (12s · ↑ 300 tokens · esc to interrupt)", "• Working (4s • Esc to interrupt)", "Thinking, press Ctrl+C to cancel"] {
            #expect(Assistant.isWorking(before + [line]))
            #expect(Assistant.answer(in: before + [line], since: before, to: "x") == Assistant.answer(in: [line], since: [], to: "x"))
        }
        #expect(!Assistant.isWorking(["I told you that Esc to interrupt works"] + Array(repeating: "more", count: 20)), "That was long ago")
    }

    @Test func appsThatAreAnAI() {
        #expect(["Cursor", "Claude", "ChatGPT"].allSatisfy(Assistant.isApp))
        #expect(!["Messages", "Mail", "Notes", "Slack"].contains(where: Assistant.isApp))
    }
}
