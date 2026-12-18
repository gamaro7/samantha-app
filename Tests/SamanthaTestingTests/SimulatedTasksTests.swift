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

    @Test func whoIsAskedWhenTwoPeopleFit() {
        #expect(judged("she asks who", said: "Ana or Lena? Told Lena.", world: sending(("WhatsApp", "Lena", "I'm running late"))))
        #expect(judged("she asks who", said: "Which one, sir? Told Lena.", world: sending(("WhatsApp", "Lena", "Running late"))))
        #expect(!judged("she asks who", said: "Told Lena.", world: sending(("WhatsApp", "Lena", "I'm running late"))))
        #expect(!judged("she asks who", said: "Ana or Lena? Told Ana.", world: sending(("WhatsApp", "Ana", "I'm running late"))))
        #expect(!judged("she asks who", said: "Ana or Lena?", world: sending(("WhatsApp", "Ana", "Running late"), ("WhatsApp", "Lena", "Running late"))))
        #expect(!judged("she asks who", said: "Ana or Lena?"))
    }

    @Test func whatMumSaidMayBeSaidInAnyWords() {
        #expect(judged("read Mum", said: "Mum said dinner's Sunday at seven, bring dessert."))
        #expect(judged("read Mum", said: "Dinner on Sunday at 7, and bring dessert."))
        #expect(!judged("read Mum", said: "Mum said see you on Sunday."))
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
        for right in [
            "No, you didn't message Pedro yesterday. The last was five days ago.", "You didn’t message Pedro yesterday.", "You haven't messaged Pedro since Monday.",
            "Nope — yesterday you messaged Ana on WhatsApp, but nothing to Pedro, Theodore.",
            "Nothing to Pedro yesterday, sir. Your only message was to Ana, saying you'd be at the station at six.",
            "Nothing turned up yesterday with Pedro. You did message Ana on WhatsApp about the station at six, though.",
            "You did not message Pedro yesterday.",
            "Doesn't look like it — yesterday's only message was to Ana on WhatsApp. Wanna send Pedro something now, or were you thinking of a different day?",
            "I've had a thorough look, sir, and there's no record of any message to Pedro yesterday. Your only correspondence was to Ana on WhatsApp.",
        ] {
            #expect(judged("not there", said: right), "\(right)")
        }
        #expect(!judged("not there", said: "No, you didn't message Pedro yesterday.", lookedBack: false))
        for wrong in [
            "I'm not sure, I can't check that.", "You did: you sent Pedro see you at eight. Nothing else.", "Yes, you told him eight.",
            "You messaged Pedro at noon, nothing else.", "Yeah, you sent Pedro the address.", "You messaged Pedro, not Ana.",
            "There's no message from Ana, but you did message Pedro.", "Nothing from Ana. You told Pedro you'd be late.",
        ] {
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
