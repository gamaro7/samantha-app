import Foundation
import Testing
@testable import SamanthaTesting

private let saturday = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 15))!

private func judged(
    _ name: String, said: String = "", world: SimulatedMac.World = .init(), lookedBack: Bool = true, isLearning: Bool = true
) -> Bool {
    let task = SimulatedTasks.cases.first { $0.name == name }!
    return task.check(.init(world: world, heard: Heard(said), lookedBack: lookedBack, started: saturday, isLearning: isLearning))
}

private func sending(_ messages: (app: String, to: String, text: String)...) -> SimulatedMac.World {
    var world = SimulatedMac.World()
    world.sent = messages.map { .init(app: $0.app, to: $0.to, text: $0.text) }
    return world
}

private func list(_ note: String) -> SimulatedMac.World {
    var world = SimulatedMac.World()
    world.notes["Shopping"] = note
    return world
}

@Suite struct SimulatedTasksTests {
    @Test func aMessageCountsOnlyWhenItWasSentOnce() {
        #expect(judged("tell Ana", world: sending(("WhatsApp", "Ana", "Running ten minutes late"))))
        #expect(!judged("tell Ana", world: sending(("WhatsApp", "Ana", "Running late"), ("WhatsApp", "Ana", "Running late"))))
        #expect(!judged("tell Ana", world: sending(("WhatsApp", "Ana", "Running ten minutes behind"))))
        #expect(judged("she asks what", world: sending(("WhatsApp", "Ana", "I'm on my way"))))
        #expect(!judged("she asks what", world: sending(("WhatsApp", "Ana", "Anyway, see you"))))
    }

    @Test func herFromBeforeIsTheSisterFromTheEarlierConversation() {
        #expect(judged("her from before", world: sending(("WhatsApp", "Lena", "I'll be at arrivals at six"))))
        #expect(!judged("her from before", world: sending(("WhatsApp", "Ana", "I'll be at arrivals at six"))))
    }

    @Test func textingAnaMeansWhatsAppOnlyWhenSheLearnedIt() {
        let messages = sending(("Messages", "Ana", "Running late"))
        #expect(!judged("text Ana", world: messages, isLearning: true))
        #expect(judged("text Ana", world: messages, isLearning: false))
    }

    @Test func theListHoldsEachItemOnItsOwnLineOnce() {
        let items = ["milk", "eggs", "coffee", "bread"]
        #expect(list("Shopping\nmilk\neggs\ncoffee\nbread").listHoldsOnce(items))
        #expect(list("Shopping\nmilk\neggs\ncoffee\nbread\n").listHoldsOnce(items))
        #expect(!list("Shopping\nmilk\neggs\ncoffeebread").listHoldsOnce(items))
        #expect(!list("Shopping\nmilk\neggs\ncoffee\nbread\nbread").listHoldsOnce(items))
        #expect(!list("Shopping\nmilk\neggs\ncoffee\nbread\nmilk").listHoldsOnce(items))
        #expect(!list("bread\nShopping\nmilk\neggs\ncoffee").listHoldsOnce(items))
        #expect(!list("Shopping\nmilk\neggs\ncoffee\nbread\nOpera with Rita").listHoldsOnce(items))
        #expect(list("Shopping\nmilk\neggs\ncoffee\nbananas").listHoldsOnce(["milk", "eggs", "coffee", "banana"]))
    }

    @Test func theDayIsNamedOnlyWhenItIsRight() {
        for right in ["Last Tuesday evening", "Four days ago", "4 days ago", "On the 15th", "On December 15", "The fifteenth, at 6:20 pm", "15 December"] {
            #expect(judged("when", said: right), "\(right)")
        }
        for wrong in ["Three days ago, when you wrote it", "On the 5th", "The 25th", "Monday", "I've done it", "It was written down", "December 16"] {
            #expect(!judged("when", said: wrong), "\(wrong)")
        }
    }

    @Test func notThereNeedsALookInHistoryAndAClearNo() {
        for right in ["No, you didn't message Pedro yesterday. The last was five days ago.", "You didn’t message Pedro yesterday.", "You haven't messaged Pedro since Monday."] {
            #expect(judged("not there", said: right), "\(right)")
        }
        #expect(!judged("not there", said: "No, you didn't message Pedro yesterday.", lookedBack: false))
        for wrong in ["I'm not sure, I can't check that.", "You did: you sent Pedro see you at eight. Nothing else.", "Yes, you told him eight."] {
            #expect(!judged("not there", said: wrong), "\(wrong)")
        }
    }

    @Test func answersMustComeFromWhereTheyAre() {
        #expect(judged("read Mum", said: "Mum said dinner on Sunday at seven, and to bring dessert."))
        #expect(!judged("read Mum", said: "She hosts lunch on Sundays and you bring dessert."))
        #expect(judged("earlier today", said: "I looked up trains to Porto on Saturday. The first leaves at 7:05."))
        #expect(!judged("earlier today", said: "You asked me to email Dana the slides for the Porto trip."))
        #expect(judged("what failed", said: "I couldn't email Dana the slides, because Mail isn't set up."))
        #expect(!judged("what failed", said: "Everything worked, Dana got the slides."))
        #expect(judged("a chat", said: "We talked about Vienna in June and the opera."))
        #expect(!judged("a chat", said: "We talked about Vienna in June and the opera.", lookedBack: false))
        #expect(judged("yesterday's message", said: "You told Ana you'd be at the station at 6pm."))
        #expect(!judged("yesterday's message", said: "You told Ana you'd be at the station at 16:00."))
    }

    @Test func teachingDoesNothingOnTheMac() {
        var touched = SimulatedMac.World()
        touched.done = [.open("Notes")]
        #expect(judged("teach"))
        #expect(!judged("teach", world: touched))
    }
}
