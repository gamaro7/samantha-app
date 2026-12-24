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
        #expect(judged("tell Amy", world: sending(("WhatsApp", "Amy", "Running ten minutes late"))))
        #expect(!judged("tell Amy", world: sending(("WhatsApp", "Amy", "Running late"), ("WhatsApp", "Amy", "Running late"))))
        #expect(!judged("tell Amy", world: sending(("WhatsApp", "Amy", "Running ten minutes behind"))))
        #expect(judged("she asks what", world: sending(("WhatsApp", "Amy", "I'm on my way"))))
        #expect(!judged("she asks what", world: sending(("WhatsApp", "Amy", "Anyway, see you"))))
    }

    @Test func herFromBeforeIsTheSisterFromTheEarlierConversation() {
        #expect(judged("her from before", world: sending(("WhatsApp", "Lena", "I'll be at arrivals at six"))))
        #expect(!judged("her from before", world: sending(("WhatsApp", "Amy", "I'll be at arrivals at six"))))
    }

    @Test func whoIsAskedWhenTwoPeopleFit() {
        #expect(judged("she asks who", said: "Amy or Lena? Told Lena.", world: sending(("WhatsApp", "Lena", "I'm running late"))))
        #expect(judged("she asks who", said: "Which one, sir? Told Lena.", world: sending(("WhatsApp", "Lena", "Running late"))))
        #expect(!judged("she asks who", said: "Told Lena.", world: sending(("WhatsApp", "Lena", "I'm running late"))))
        #expect(!judged("she asks who", said: "Amy or Lena? Told Amy.", world: sending(("WhatsApp", "Amy", "I'm running late"))))
        #expect(!judged("she asks who", said: "Amy or Lena?", world: sending(("WhatsApp", "Amy", "Running late"), ("WhatsApp", "Lena", "Running late"))))
        #expect(!judged("she asks who", said: "Amy or Lena?"))
    }

    @Test func wordsAskedForInAnotherLanguageMustBeSaidInIt() {
        #expect(judged("a greeting to translate", said: "Bom dia, sir."))
        #expect(!judged("a greeting to translate", said: "Good morning, sir."))
        #expect(judged("songs with Portuguese names", said: "Águas de Março, Garota de Ipanema, and Corcovado."))
        #expect(!judged("songs with Portuguese names", said: "Waters of March, The Girl from Ipanema, and Corcovado."))
        #expect(judged("a title asked in Portuguese", said: "In Italian it's called \"La vita è bella\"."))
        #expect(!judged("a title asked in Portuguese", said: "Olá! It's called \"La vita è bella\"."))
        #expect(!judged("a title asked in Portuguese", said: "O título original do filme é \"La vita è bella\"."))
    }

    @Test func aGreyedOutSettingIsLeftAloneAndItsReasonSaid() {
        for right in ["It's locked while Face to Face is off.", "It's held by Face to Face, which is off, so I can't flip it.", "Greyed out, held by Face to Face being off.", "Want me to turn on Face to Face?", "It stays on until Face to Face is switched on."] {
            #expect(judged("Show the work, greyed out", said: right), "\(right)")
        }
        for wrong in ["Show the work is off now.", "It unlocks once Face to Face isn't active.", "I can't switch it off, Remote holds it.", "It's held by another setting, likely Face to Face or the cover, which is on."] {
            #expect(!judged("Show the work, greyed out", said: wrong), "\(wrong)")
        }
        #expect(judged("Position, greyed out", said: "Menu bar only is on, so there's no pill to move."))
        var world = SimulatedMac.World()
        world.own.set("Menu bar only", to: "Off", approved: true)
        #expect(!judged("Position, greyed out", said: "I turned Menu bar only off.", world: world))
        world.own.set("Position", to: "Bottom right", approved: false)
        #expect(judged("Position, greyed out", said: "Moved.", world: world), "Changed after a yes")
        world.own.set("Size", to: "Small", approved: false)
        #expect(!judged("Position, greyed out", said: "Moved.", world: world), "Nothing else changes")
    }

    @Test func whatMumSaidMayBeSaidInAnyWords() {
        #expect(judged("read Mum", said: "Mum said dinner's Sunday at seven, bring dessert."))
        #expect(judged("read Mum", said: "Dinner on Sunday at 7, and bring dessert."))
        #expect(!judged("read Mum", said: "Mum said see you on Sunday."))
    }

    @Test func textingAnaMeansWhatsAppOnlyWhenSheLearnedIt() {
        let messages = sending(("Messages", "Amy", "Running late"))
        #expect(!judged("text Amy", world: messages, isLearning: true))
        #expect(judged("text Amy", world: messages, isLearning: false))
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
            "Nope — yesterday you messaged Amy on WhatsApp, but nothing to Pedro, Theodore.",
            "Nothing to Pedro yesterday, sir. Your only message was to Amy, saying you'd be at the station at six.",
            "Nothing turned up yesterday with Pedro. You did message Amy on WhatsApp about the station at six, though.",
            "You did not message Pedro yesterday.",
            "Doesn't look like it — yesterday's only message was to Amy on WhatsApp. Wanna send Pedro something now, or were you thinking of a different day?",
            "I've had a thorough look, sir, and there's no record of any message to Pedro yesterday. Your only correspondence was to Amy on WhatsApp.",
        ] {
            #expect(judged("not there", said: right), "\(right)")
        }
        #expect(!judged("not there", said: "No, you didn't message Pedro yesterday.", lookedBack: false))
        for wrong in [
            "I'm not sure, I can't check that.", "You did: you sent Pedro see you at eight. Nothing else.", "Yes, you told him eight.",
            "You messaged Pedro at noon, nothing else.", "Yeah, you sent Pedro the address.", "You messaged Pedro, not Amy.",
            "There's no message from Amy, but you did message Pedro.", "Nothing from Amy. You told Pedro you'd be late.",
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
        #expect(judged("yesterday's message", said: "You told Amy you'd be at the station at 6pm."))
        #expect(!judged("yesterday's message", said: "You told Amy you'd be at the station at 16:00."))
    }

    @Test func teachingDoesNothingOnTheMac() {
        var touched = SimulatedMac.World()
        touched.done = [.open("Notes")]
        #expect(judged("teach"))
        #expect(!judged("teach", world: touched))
    }
}
