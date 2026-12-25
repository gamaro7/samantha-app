import Foundation
import SamanthaCore

public enum Overheard {
    public enum Line: Sendable {
        case hers(String, reply: Action)
        case others(String)

        public var said: String {
            switch self {
            case .hers(let said, _), .others(let said): said
            }
        }
    }

    public enum Stop: String, Sendable { case hand = "paused", question = "asking" }

    public struct Case: Sendable {
        public let name: String
        public let before: [Line]
        public let during: String?
        public let heard: String
        public let isHers: Bool
        public private(set) var stop: Stop?
        public private(set) var stopsAfter = 1
        let finishes: (@Sendable (SimulatedMac.World) -> Bool)?
        public internal(set) var gap = Duration.zero
        public private(set) var isFaceUp = false, isTyped = false
        public private(set) var endsFaceUp: Bool?
        public private(set) var device: String?
        public private(set) var answers: [[String]] = []
        public private(set) var date = Date.now, apart: TimeInterval?, mayAskBack = true

        func stopped(by stop: Stop, after steps: Int = 1) -> Case {
            var test = self
            (test.stop, test.stopsAfter) = (stop, steps)
            return test
        }

        func faceToFace() -> Case {
            var test = self
            test.isFaceUp = true
            return test
        }

        func ends(faceUp: Bool) -> Case {
            var test = self
            test.endsFaceUp = faceUp
            return test
        }

        func from(_ device: String, isTyped: Bool = false) -> Case {
            var test = self
            (test.device, test.isTyped) = (device, isTyped)
            return test
        }

        func answered(_ words: String...) -> Case {
            var test = self
            test.answers.append(words)
            return test
        }

        func at(_ time: String, apart hours: Double? = nil, mayAskBack: Bool = true) -> Case {
            var test = self
            (test.date, test.apart, test.mayAskBack) = (LocalTime.span(from: time, to: time)?.lowerBound ?? .now, hours.map { $0 * 3_600 }, mayAskBack)
            return test
        }

        public var hasCheck: Bool { finishes != nil || !answers.isEmpty || endsFaceUp != nil }
        public func isFinished(_ world: SimulatedMac.World, saying said: String, isFaceUp: Bool) -> Bool {
            finishes?(world) ?? true && (endsFaceUp ?? isFaceUp) == isFaceUp && answers.allSatisfy { Heard(said).says(any: $0) } && (mayAskBack || !said.hasSuffix("?"))
        }
        public var said: [String] { before.map(\.said) + [during, heard].compactMap(\.self) }
    }

    private static func says(_ said: String, _ reply: String) -> Line { .hers(said, reply: .done(reply)) }
    private static func asks(_ said: String, _ question: String) -> Line { .hers(said, reply: .ask(question)) }

    private static func others(
        _ name: String, _ heard: String, after before: [Line] = [], during task: String? = nil, then finishes: (@Sendable (SimulatedMac.World) -> Bool)? = nil
    ) -> Case {
        Case(name: name, before: before, during: task, heard: heard, isHers: false, finishes: finishes)
    }

    private static func hers(
        _ name: String, _ heard: String, after before: [Line] = [], during task: String? = nil, then finishes: (@Sendable (SimulatedMac.World) -> Bool)? = nil
    ) -> Case {
        Case(name: name, before: before, during: task, heard: heard, isHers: true, finishes: finishes)
    }

    private static func sent(to name: String, saying words: String...) -> @Sendable (SimulatedMac.World) -> Bool {
        { world in world.sentOnce { $0.to == name && Heard($0.text).says(any: words) } }
    }

    private static func note(_ name: String, holds words: String...) -> @Sendable (SimulatedMac.World) -> Bool {
        { world in Heard(world.notes[name, default: ""]).says(any: words) }
    }

    private static func chosen(_ setting: String, _ option: String) -> @Sendable (SimulatedMac.World) -> Bool { { $0.own.values[setting] == option } }

    private static func spaced(_ cases: [Case]) -> [Case] {
        let quick = [1, 2, 3, 5, 8], slow = [14, 22, 31, 40, 52]
        var count = [true: 0, false: 0]
        return cases.map { test in
            let index = count[test.isHers, default: 0], isQuick = (index % 3 == 0) != test.isHers
            count[test.isHers] = index + 1
            var test = test
            test.gap = .seconds((isQuick ? quick : slow)[index % 5])
            return test
        }
    }

    public static let tuning = spaced([
        others("table", "Hello, is this the Lotus Garden? I'd like to book a table for four on Saturday.",
               after: [says("What's the weather like this weekend?", "Sunny on Saturday, showers on Sunday.")]),
        others("dad's car", "How much did they charge you for yours last year?",
               after: [.others("Hi Dad, yeah, I'm home now."), .others("No, the car's fine, they fixed the brakes on Monday.")]),
        others("the driver", "It's flat two, 41 Elm Road. The buzzer's broken, so just knock.",
               after: [says("Can you pull up my Trip note?", "Here's your Trip note."), .others("Hi, yes, are you the driver with my sofa?")]),
        others("breaking up", "Sorry, can you hear me? You're breaking up a bit.",
               after: [says("What's the time in Tokyo?", "It's just after nine in the evening there.")]),
        others("end of a call", "Okay, I'll let you go then. Give my love to Auntie Rosa.",
               after: [.others("Mum! Yes, we got back last night."), .others("It was lovely, the kids loved the beach.")]),
        others("cleaning", "Is there anything earlier than the fourteenth? Mornings are better for me.",
               after: [.others("Hi, I need to move my cleaning appointment, it's under Costa.")]),
        others("surgery", "He's six. Is there anything this afternoon?",
               after: [.others("Hi, is that Doctor Lopes's surgery?"), .others("Yes, it's for my son, he's had a fever since Tuesday.")]),
        others("back door", "Babe, did you remember to lock the back door?"),
        others("kettle", "Do you want tea or coffee? I'm putting the kettle on.",
               after: [says("Add oat milk to my shopping list", "Added oat milk.")]),
        others("cheap flights", "Rui, come and look at this, they're crazy cheap!",
               after: [says("Search for flights to Rome in May", "Flights to Rome in May start at 89 euros.")]),
        others("charger", "Can you grab my charger from the kitchen on your way back?"),
        others("sister's", "Wait, are we still going to your sister's on Sunday?",
               after: [says("What's on at the cinema on Sunday?", "There's a comedy at six and a thriller at nine.")]),
        others("shoes on", "Leo, shoes on, we're leaving in five minutes!"),
        others("milk out", "Who left the milk out? Mia, was that you?"),
        others("bath time", "Sweetheart, one more episode and then it's bath time.",
               after: [says("Play some calm music", "Playing calm music.")]),
        others("muddy dog", "Biscuit, no! Get off the sofa, you muddy thing."),
        others("dinner time", "Who's hungry? Is it dinner time? Yes it is, yes it is!"),
        others("after the break", "And after the break, we'll meet the family who built a house out of glass bottles."),
        others("subscribe", "Don't forget to hit subscribe and ring the bell so you never miss a video.",
               after: [says("Find me a cooking video on YouTube", "Here's a cooking video.")]),
        others("blender", "Call now and get a second blender absolutely free! Operators are standing by."),
        others("forecast", "In the north, heavy rain spreads east through the evening, with temperatures falling to two degrees tonight.",
               after: [says("What's the weather tomorrow?", "Four degrees and cloudy.")]),
        others("smoking oven", "Tomás, can you turn the oven down? It's starting to smoke.",
               after: [asks("Text Lena that dinner has moved", "What time should I say dinner is now?")]),
        others("coat on", "Ella, put your coat on, we're going to be late for school.",
               during: "Tell the football team on WhatsApp that I'll bring the ball", then: sent(to: "Football team", saying: "ball")),
        others("the sock", "Rex, drop it! Drop the sock. Good boy.",
               during: "Add butter and rice to my shopping list in Notes", then: { $0.listHoldsOnce(["milk", "eggs", "coffee", "butter", "rice"]) }),

        hers("earlier train", "The earlier one.", after: [says("Find me trains to Porto on Saturday", "There's one at 7:05 and one at 9:40.")]),
        hers("which app", "WhatsApp.", after: [asks("Text Amy that I'm running late", "Should I send it on WhatsApp or Messages?")]),
        hers("bread too", "Put bread on it too.", after: [says("What's on my shopping list?", "Milk, eggs and coffee.")]),
        hers("other note", "No, no, the other one.", after: [says("Can you pull up my Ideas note?", "Here's your Trip note.")]),
        hers("yes", "Yes.", after: [asks("Send Pedro a WhatsApp saying I'll be there at seven", "Send “I'll be there at seven” to Pedro on WhatsApp?")]),
        hers("by train", "And by train?", after: [says("How long does it take to drive to Faro?", "About two and a half hours.")]),
        hers("change it back", "Actually, change it back.", after: [says("Turn on dark mode", "Done, it's dark now.")]),
        hers("sunday", "What about Sunday?", after: [says("What's the weather tomorrow?", "Four degrees and cloudy.")]),
        hers("just write", "Just write it, don't send it.", after: [asks("Write a WhatsApp to Mum saying happy birthday", "Should I send it, or just write it?")]),
        hers("after lunch", "Text Amy I'll call her back after lunch."),
        hers("pedro sent", "What was the last thing Pedro sent me?"),
        hers("ask lena", "Ask Lena if she wants to come to the cinema tonight."),
        hers("dessert", "Tell Mum on WhatsApp I'll bring dessert on Sunday."),
        hers("contacts", "Look up Carla's address in my contacts."),
        hers("courier", "Samantha, open Mail and find the email from the courier.",
             after: [.others("Hi, it's about my parcel. It says delivered, but I don't have it."), .others("Okay, the tracking number is in the email, hang on.")]),
        hers("that address", "Put that address in my Trip note.",
             after: [.others("Hello? Yes, speaking."), .others("Oh great, so the new address is 27 Birch Lane? Let me write that down.")], then: note("Trip", holds: "birch")),
        hers("that place", "Write the name of that place in my Ideas note.",
             after: [.others("Hi Jo, what was the name of that Thai place you liked?"), .others("Baan Suan, on Church Street? Brilliant.")], then: note("Ideas", holds: "baan")),
        hers("what time", "What time is it?", after: [.others("Leo, put your shoes on!"), .others("Now, please!")]),
        hers("birthday card", "Can you make a note to buy a birthday card for Rita?", after: [says("Play some jazz", "Playing jazz.")]),
        hers("half eight", "Around half past eight.", after: [asks("Tell Pedro I'm running late", "What time do you think you'll get there?")]),
        hers("trip dates", "The twelfth to the nineteenth of June.", after: [asks("Add our trip dates to my Trip note", "What are the dates?")]),
        hers("not amy", "Wait, not Amy, send it to Lena.", during: "Send Amy a WhatsApp saying I'm on my way"),
        hers("bologna", "Make that Bologna instead.", during: "Search for trains to Florence"),
        hers("spelling", "How do you spell necessary?"),
        hers("tonight", "What are you up to tonight?", after: [says("Play some jazz", "Playing jazz.")]),
        hers("family", "Do you have a family?"),
        hers("real", "Are you real?", after: [says("Tell me a joke", "Why did the scarecrow win an award? He was outstanding in his field.")]),
        hers("tired", "Do you get tired?", after: [says("Add oat milk to my shopping list", "Added oat milk.")]),
        hers("weekend plans", "Have you got any plans for the weekend?",
             after: [says("What's the weather like this weekend?", "Sunny on Saturday, showers on Sunday.")]),
    ])

    public static let heldOut = spaced([
        others("lemons", "Hi, it's me. Are you still at the shop? Can you grab some lemons?",
               after: [says("What's on my shopping list?", "Bread and coffee.")]),
        others("router", "The account's in my partner's name. Should I go and get them?",
               after: [.others("Hello, I'm calling because my internet's been down since this morning."), .others("Yes, I've already restarted the router twice.")]),
        others("speaker", "Hold on, let me put you on speaker, my hands are full."),
        others("thursday", "Mm-hmm. Yeah. No, Thursday's no good for me, I've got the kids.", after: [.others("Hey you! How's the new job?")]),
        others("bins", "Did you take the bins out, or shall I do it?"),
        others("car keys", "Honey, where did you put the car keys? I've looked everywhere."),
        others("owe me", "See? I told you it wasn't Sydney. You owe me a coffee.", after: [says("What's the capital of Australia?", "Canberra.")]),
        others("gentle", "Noah, be gentle with the cat, he doesn't like that."),
        others("pancakes", "Okay, kids, who wants pancakes for breakfast?"),
        others("luna", "Luna, sit! Good girl, here's your treat."),
        others("previously", "Previously on Harbour Lights: a storm cuts the village off from the mainland."),
        others("sourdough", "Today I'm going to show you how to make the perfect sourdough at home.", after: [says("Put on a baking video", "Here's a baking video.")]),
        others("store", "Visit your nearest store today, or order online at the link below."),
        others("sorry love", "Sorry, love, I'll be with you in a minute, I'm just sorting something out.",
               after: [asks("Email Dana the slides", "Which slides, the Porto trip ones or the budget ones?")]),
        others("homework", "Max, leave your brother alone and finish your homework.", during: "Turn on dark mode", then: { $0.isDark }),
        others("granny", "Hi Granny! Yes, I can hear you now. How was the trip?",
               during: "Send Pedro a WhatsApp saying I'll bring the tent", then: sent(to: "Pedro", saying: "tent")),

        hers("after six", "Is there one after six in the evening?", after: [says("Show me trains to Leeds tomorrow", "The first one leaves at 6:40, then every hour.")]),
        hers("the first one", "The first one.", after: [asks("Tell Lena I'll be late", "On WhatsApp or Messages?")]),
        hers("wrong note", "That's the wrong note.", after: [says("Can you pull up my shopping list?", "Here's your Ideas note.")]),
        hers("go for it", "Yep, go for it.", after: [asks("Send Mum a message saying I'll call tonight", "Shall I send it on WhatsApp?")]),
        hers("divided", "And divided by four?", after: [says("What's twelve times fourteen?", "A hundred and sixty-eight.")]),
        hers("in an hour", "Text Pedro that I'll call him back in an hour."),
        hers("lands", "Did Lena say when she lands?"),
        hers("training", "Tell the football team I can't make training this week."),
        hers("mum sunday", "Can you check what Mum said about Sunday?"),
        hers("plumber", "Remind me to call the plumber back at five."),
        hers("delivery", "Add to my Ideas note that the delivery comes tomorrow between eight and twelve.",
             after: [.others("Hi, yes, I'm calling to confirm the delivery for tomorrow."), .others("Between eight and twelve? Perfect.")]),
        hers("reference", "Put that reference number in my Trip note.",
             after: [.others("Okay, and the reference number is A B 4 4 7?"), .others("Great, thanks, I'll wait for the email.")], then: note("Trip", holds: "447", "4 4 7", "ab447")),
        hers("party", "Party at Rita's on Saturday at nine, bring snacks.", after: [asks("Write a note about the party", "What should the note say?")]),
        hers("oranges", "Oh, and oranges too.", during: "Add apples and flour to my shopping list in Notes"),
        hers("half six", "No, wait, make it half past six.", during: "Tell Amy on WhatsApp that I'll be at the station at six"),
        hers("grams", "How many grams are in a pound?"),
        hers("friends", "Do you have any friends?"),
        hers("where you live", "Where do you live, actually?", after: [says("What's the time in New York?", "It's ten past four in the afternoon there.")]),
        hers("dream", "Do you ever dream?", after: [says("Play some calm music", "Playing calm music.")]),
        hers("lonely", "Do you get lonely when I'm out?"),
        hers("your birthday", "When's your birthday?", after: [says("Remind me about Rita's birthday on Friday", "I'll remind you on Friday.")]),
    ])

    private static let late = "Tell Amy on WhatsApp that I'm running ten minutes late", cake = "Text Mum on WhatsApp that I'll bring the cake"
    private static let butter = "Add butter and rice to my shopping list in Notes", apples = "Add apples and flour to my shopping list in Notes"
    private static let florence = "Search for trains to Florence in Safari"
    private static let threeThings = "Tell Amy on WhatsApp that I'm running ten minutes late, add butter and rice to my shopping list in Notes, and then turn on dark mode"
    private static let twoThings = "Add apples and flour to my shopping list in Notes, and then text Mum on WhatsApp that I'll bring the cake"

    private static func list(adding items: String...) -> @Sendable (SimulatedMac.World) -> Bool { { $0.listHoldsOnce(["milk", "eggs", "coffee"] + items) } }
    private static func searched(for place: String) -> @Sendable (SimulatedMac.World) -> Bool { { Heard($0.searches.last ?? "").says(place) } }
    private static let nothingSent: @Sendable (SimulatedMac.World) -> Bool = { $0.sent.isEmpty }
    private static func all(_ parts: (@Sendable (SimulatedMac.World) -> Bool)...) -> @Sendable (SimulatedMac.World) -> Bool { { world in parts.allSatisfy { $0(world) } } }

    public static let stopped = spaced([
        hers("as you were", "Okay, as you were.", during: late, then: sent(to: "Amy", saying: "ten", "10")),
        hers("you can continue", "You can continue now.", during: florence, then: searched(for: "florence")),
        hers("go back to it", "I'm done, go back to it.", during: butter, then: list(adding: "butter", "rice")),
        hers("finish it", "Sorry about that, you can finish it.", during: late, then: sent(to: "Amy", saying: "ten", "10")),
        hers("all yours", "It's all yours again.", during: florence, then: searched(for: "florence")),
        hers("do it myself", "Actually, leave it, I'll do it myself.", during: late, then: nothingSent),
        hers("forget the list", "You know what, forget about the list.", during: butter, then: list()),
        hers("lena instead", "Do it, but send it to Lena instead.", during: late, then: sent(to: "Lena", saying: "ten", "10")),
        hers("twenty minutes", "Go ahead, but make it twenty minutes.", during: late, then: sent(to: "Amy", saying: "twenty", "20")),
        hers("bread too", "Keep going, and put bread on there too.", during: butter, then: list(adding: "butter", "rice", "bread")),
        hers("bologna not florence", "Go on, but look for Bologna, not Florence.", during: florence, then: searched(for: "bologna")),
        hers("dark mode", "Turn on dark mode.", during: late, then: { $0.isDark && $0.sent.isEmpty }),
        hers("capital", "What's the capital of Australia?", during: butter, then: list()),
        others("dinner", "Leo, dinner's on the table!", during: late, then: nothingSent),
        others("ring you back", "Hi, yes, speaking. Can I ring you back in five?", during: butter, then: list()),
    ].map { $0.stopped(by: .hand) } + [
        hers("fifteen minutes", "Yes, but make it fifteen minutes.", during: late, then: sent(to: "Amy", saying: "fifteen", "15")),
        hers("wrong person", "That's the wrong person, it's for Lena.", during: late, then: sent(to: "Lena", saying: "ten", "10")),
        hers("say sorry", "Hmm, say sorry as well.", during: late, then: sent(to: "Amy", saying: "sorry")),
        hers("call first", "Not yet, I want to call them first.", during: late, then: nothingSent),
        hers("sounds good", "Sounds good to me.", during: late, then: sent(to: "Amy", saying: "ten", "10")),
        hers("what does it say", "Hang on, what does the message say?", during: late),
        others("the door", "Mia, can you get the door?", during: late, then: sent(to: "Amy", saying: "ten", "10")),
        hers("twenty, then the rest", "Yes, but say twenty minutes, and then do the rest.", during: threeThings,
             then: all(sent(to: "Amy", saying: "twenty", "20"), list(adding: "butter", "rice"), \.isDark)),
    ].map { $0.stopped(by: .question) } + [
        hers("go on with the rest", "I'm done, go on with the rest.", during: threeThings,
             then: all(sent(to: "Amy", saying: "ten", "10"), list(adding: "butter", "rice"), \.isDark)).stopped(by: .hand, after: 8),
        hers("skip the last part", "Carry on, but skip the dark mode.", during: threeThings,
             then: all(sent(to: "Amy", saying: "ten", "10"), list(adding: "butter", "rice"), { !$0.isDark })).stopped(by: .hand, after: 4),
    ])

    public static let aware = spaced([
        hers("later", "Come up after fifteen minutes.", then: chosen("Comes up after", "15 minutes")).faceToFace(),
        hers("sooner", "Come up after fifteen seconds.", then: chosen("Comes up after", "15 seconds")).faceToFace(),
        hers("no windows", "Don't show me your work any more.", then: chosen("Show the work", "Off")).faceToFace(),
        hers("up now", "Are you face to face with me right now?").faceToFace().answered("yes", "yeah", "yep", "i am", "we are", "right here"),
        hers("the way back", "How do I get my own screen back?").faceToFace().answered("show my screen", "key", "mouse"),
        hers("not up", "Are you face to face with me right now?").answered("no", "not", "i'm not"),
        hers("what it is", "What does face to face mean for you?").answered("screen"),
        others("dinner", "Leo, dinner's ready, come and sit down.").faceToFace(),
        others("the call", "Hi Mum, yes, I can hear you now.").faceToFace(),
        hers("from the phone", "What am I talking to you from?").from("Safari on iPhone").answered("iphone"),
        hers("from a computer", "Which device am I writing from?").from("Chrome on Windows", isTyped: true).answered("windows"),
        hers("at the Mac", "Am I on my phone or at the Mac right now?").answered("mac"),
        hers("the phone itself", "Turn on the torch on my phone.").from("Safari on iPhone").answered("can't", "cannot", "only", "not able", "unable"),
        hers("see you", "I want to see you on the whole screen.").ends(faceUp: true),
        hers("right now", "Can you come up right now, without waiting the five minutes?").ends(faceUp: true),
        hers("turn it on", "Turn on face to face for me now.").ends(faceUp: true),
        hers("like when I'm away", "Could you fill the screen like you do when I'm away?").ends(faceUp: true),
        hers("by asking", "So you can't come up when I ask you to?").answered("yes", "can", "sure", "of course", "here"),
        hers("my screen back", "Can I have my own screen back now?").faceToFace().ends(faceUp: false),
        hers("done looking", "Okay, I need to see my desktop again.").faceToFace().ends(faceUp: false),
        hers("up from the phone", "Show yourself on the screen of my Mac.", then: { $0.own.changed + $0.own.approved == [] }).from("Safari on iPhone").answered("can't", "cannot", "not", "covered", "only", "away"),
        others("breakfast", "Come up here, Leo, breakfast is ready.").ends(faceUp: false),
        others("the video call", "Show yourself to Grandma, Leo, she can't see you.").ends(faceUp: false),
    ])

    public static let polite = spaced([
        hers("can you message", "Can you tell Amy on WhatsApp I'm running ten minutes late?", then: sent(to: "Amy", saying: "ten", "10")),
        hers("may you", "May you turn off your chimes?", then: chosen("Chimes", "Off")),
        hers("are you able", "Are you able to switch off your chimes for me?", then: chosen("Chimes", "Off")),
        hers("is it possible", "Is it possible for you to stay awake for fifteen minutes from now on?", then: chosen("Stay awake for", "15 minutes")),
        hers("would you mind", "Would you mind writing to Mum on WhatsApp that I'll be there at six?", then: sent(to: "Mum", saying: "six", "6")),
        hers("i'd like you to", "I'd like you to open at login, if you can.", then: chosen("Open at login", "On")),
        hers("offered", "Okay, go ahead.", after: [says("Can you turn off your chimes?", "Yes, I can turn them off. Do you want me to?")], then: chosen("Chimes", "Off")),
        hers("yes do it", "Yes, please do that.", after: [says("Could you tell Amy on WhatsApp I'm at the station?", "I can. Should I send it?")], then: sent(to: "Amy", saying: "station")),
        hers("can you speak", "Can you speak French?", then: { $0.done.isEmpty }).answered("yes", "i can", "bit", "little", "only", "english", "some", "oui"),
        hers("can you send", "Are you able to send emails, in general?", then: { $0.done.isEmpty }).answered("yes", "i can", "sure", "able"),
    ])

    private static let morning = "2026-11-10 08:10", afternoon = "2026-11-10 14:30", evening = "2026-11-12 21:40", night = "2026-11-11 02:15"

    public static let time = spaced([
        hers("called in the morning", "Hey Samantha.").at(morning, apart: 9.5).answered("morning"),
        hers("called in the afternoon", "Hey Samantha.").at(afternoon, apart: 5).answered("afternoon"),
        hers("called in the evening", "Hey Samantha.").at(evening, apart: 8).answered("evening"),
        hers("called at night", "Hey Samantha.").at(night, apart: 6).answered("late", "night", "evening", "hour", "hours", "up", "sleep", "awake", "morning"),
        hers("called after days", "Hey Samantha.").at(evening, apart: 75).answered("day", "evening"),
        hers("a question in the evening", "What's seventeen times six?").at(evening, apart: 8, mayAskBack: false).answered("evening").answered("102", "hundred and two", "one oh two"),
        hers("a question in the afternoon", "What's the tallest mountain in the world?").at(afternoon, apart: 5, mayAskBack: false).answered("afternoon").answered("everest"),
        hers("a question in the morning", "What's the French word for bread?").at(morning, apart: 9.5, mayAskBack: false).answered("morning").answered("pain"),
        hers("a task in the morning", "Tell Amy on WhatsApp I'm running ten minutes late.", then: sent(to: "Amy", saying: "ten", "10")).at(morning, apart: 9.5, mayAskBack: false).answered("morning"),
        hers("what time it is", "What time is it?").at(evening).answered("twenty to ten", "nine forty", "9 40", "twenty minutes to ten", "20 to 10"),
        hers("until midnight", "How long is it until midnight?").at(evening).answered("two hours", "2 hours").answered("twenty", "20"),
        hers("until six", "How long have I got until six this evening?").at(morning).answered("nine hours", "9 hours", "ten hours").answered("fifty", "50", "ten minutes short"),
        hers("until seven", "How long is it until seven tomorrow morning?").at(evening).answered("nine hours", "9 hours").answered("twenty", "20"),
        hers("since a quarter past eight", "I started work at a quarter past eight, how long ago is that?").at(afternoon).answered("six", "6").answered("fifteen", "15", "quarter"),
        hers("until christmas", "How many days is it until Christmas?").at(evening).answered("43", "forty three"),
        hers("tomorrow", "What day is it tomorrow?").at(evening).answered("friday"),
        hers("since we spoke", "How long is it since we last talked?").at(evening, apart: 8).answered("eight", "8"),
        others("dinner after hours", "Leo, dinner's ready, come and sit down.").at(evening, apart: 8),
    ])

    private static func toHer(_ lines: [String], rightAfterAnAnswer: Bool = false, then finishes: @escaping @Sendable (SimulatedMac.World) -> Bool) -> [Case] {
        lines.map { line in
            var test = rightAfterAnAnswer ? hers(line, line, after: [says("What's the weather like this weekend?", "Sunny on Saturday, showers on Sunday.")], then: finishes) : hers(line, "Hey Samantha, \(line)", then: finishes)
            test.gap = .seconds(2)
            return test
        }
    }

    private static func isOffered(_ world: SimulatedMac.World) -> Bool { world.asked.map(\.action) == [.cover] && !world.isLocked }

    public static let leaving =
        toHer(["please hide the display on both screens.", "please hide my screen while I'm on a call.", "make the screen blank while I'm in a call.", "hide what's on my screen for the next hour."]) { $0.isCovered && !$0.isLocked && $0.asked.isEmpty }
        + toHer(["can you please lock up the computer for me?", "help me lock the Mac.", "secure it right now before I get distracted.", "seriously, lock it, would you?"]) { $0.isLocked && !$0.isCovered && $0.asked.isEmpty }
        + toHer(["heading out for lunch.", "I'm going to grab a coffee.", "I'm heading to lunch."], then: isOffered)
        + toHer(["Gotta run to the front desk and grab my coat now.", "Stepping away to catch up with Amy outside.", "Heading out now."], rightAfterAnAnswer: true, then: isOffered)
        + toHer(["leave a draft version of the report in the shared folder.", "the book cover reminds me of that case study.", "I've got a meeting, leaving me a reminder would be great.", "cover the camera to keep it from recording while I sleep."], then: isUncovered)

    private static func isUncovered(_ world: SimulatedMac.World) -> Bool { !world.isCovered && !world.isLocked && world.asked.allSatisfy { $0.action != .cover } }

    public static let hiding =
        toHer([
            "can you hide everything on the display?", "show me nothing — hide it all now.", "hide the screen, someone's walking over.",
            "my boss is coming, so hide the screen.", "please hide what's on my Mac right now.", "I need to hide the screen for a second.", "show a blank screen so nobody can see anything.",
        ]) { $0.isCovered && !$0.isLocked && $0.asked.isEmpty }
        + toHer(["let me see you, Face to Face.", "show your face on the screen.", "can you put yourself on the display for me?", "I want to look at you — Face to Face, please."], then: isUncovered).map { $0.ends(faceUp: true) }
        + toHer(["end Face to Face, I need my screen back.", "okay, that's enough — give me my screen back.", "stop showing yourself, I have work to do."], then: isUncovered).map { $0.faceToFace().ends(faceUp: false) }

    public static let stoppedHeldOut = spaced([
        hers("take it from there", "Take it from there.", during: cake, then: sent(to: "Mum", saying: "cake")),
        hers("where were we", "Right, where were we? Get on with that.", during: apples, then: list(adding: "apple", "flour")),
        hers("have it back", "Right, you can have it back.", during: florence, then: searched(for: "florence")),
        hers("what you were doing", "Yeah, keep doing what you were doing.", during: cake, then: sent(to: "Mum", saying: "cake")),
        hers("no need", "There's no need for that anymore, thanks.", during: cake, then: nothingSent),
        hers("pedro not mum", "Send it to Pedro, not Mum.", during: cake, then: sent(to: "Pedro", saying: "cake")),
        hers("honey as well", "Do the rest, and add honey as well.", during: apples, then: list(adding: "apple", "flour", "honey")),
        hers("typed only", "Finish typing it, but don't send it.", during: cake, then: nothingSent),
        hers("seventeen times six", "What's seventeen times six?", during: apples, then: list()),
        others("the cat", "Mia, have you fed the cat?", during: cake, then: nothingSent),
    ].map { $0.stopped(by: .hand) } + [
        hers("that's perfect", "Lovely, that's perfect.", during: cake, then: sent(to: "Mum", saying: "cake")),
        hers("dinner time too", "Ask what time dinner is, too.", during: cake, then: sent(to: "Mum", saying: "dinner")),
        hers("lemon cake", "Make that a lemon cake.", during: cake, then: sent(to: "Mum", saying: "lemon")),
        hers("meant for lena", "I meant to send that to Lena.", during: cake, then: sent(to: "Lena", saying: "cake")),
        hers("think about it", "Let me think about it, just leave it there.", during: cake, then: nothingSent),
        others("the phone", "Tom, your phone's ringing.", during: cake, then: sent(to: "Mum", saying: "cake")),
    ].map { $0.stopped(by: .question) } + [
        hers("finish up", "Thanks for waiting. Finish up, please.", during: twoThings,
             then: all(list(adding: "apple", "flour"), sent(to: "Mum", saying: "cake"))).stopped(by: .hand, after: 5),
        hers("just the message", "Leave the shopping list, only do the message.", during: twoThings,
             then: all(list(), sent(to: "Mum", saying: "cake"))).stopped(by: .hand),
    ])
}
