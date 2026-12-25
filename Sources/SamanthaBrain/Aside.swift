import Foundation
import SamanthaCore

extension Brain {
    public func askAside(_ text: String, instructions: String, within limit: Duration, clock: Timekeeper = Timekeeper()) async -> (answer: String?, used: Usage) {
        var input = TurnInput(instructions: instructions, text: text)
        input.isAside = true
        let reading = Task { [input] in await wholeAnswer(to: input, within: limit, clock) }
        let watch = Task {
            try await clock.sleep(limit)
            reading.cancel()
        }
        defer { watch.cancel() }
        return await withTaskCancellationHandler { await reading.value } onCancel: { reading.cancel() }
    }

    private func wholeAnswer(to input: TurnInput, within limit: Duration, _ clock: Timekeeper) async -> (answer: String?, used: Usage) {
        var answer = "", counted: Usage?, hasBegun = false, isWhole = true
        do {
            for try await event in turn(input, patience: limit, clock: clock) {
                hasBegun = true
                switch event {
                case .text(let text): answer += text
                case .usage(let usage): counted = usage
                case .refused: isWhole = false
                case .thinking: break
                }
            }
        } catch { isWhole = false }
        let used = counted ?? (hasBegun ? Usage(brokenOff: input, after: answer.utf8.count) : Usage())
        return (isWhole && !Task.isCancelled && !answer.isEmpty ? answer : nil, used)
    }
}
