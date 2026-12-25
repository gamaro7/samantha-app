import SamanthaCore

enum SpokenCommands {
    static func meaning(_ text: String, _ profiles: [Profile]) -> String? {
        if let control = SpokenControl.parse(text, active: profiles[0], all: profiles) { return "\(control)" }
        switch InstantCommand.parse(text) {
        case nil: return nil
        case .scroll(let direction, let amount): return "scroll \(direction) \(amount)"
        case .glide, .steer: return InstantCommand.parse(text)?.resolved(after: .glide(Glide(.down, speed: Glide.Pace.steady.speed)))?.glide.map { Action.glide(control: nil, $0).line }
        case .click(.number(let number), let kind): return "click \(kind) #\(number)"
        case .click(.label(let label), let kind): return "click \(kind) \(plain(label))"
        case .click(.pointer, let kind): return "click \(kind) here"
        case .type(let text): return "type \(plain(text))"
        case .key(let combo, let times): return "key \(combo.text)" + (times > 1 ? " x\(times)" : "")
        case .find(let text): return "find \(plain(text))"
        case .open(let name): return "open \(name.lowercased())"
        case .settings(let pane): return "settings" + (pane.map { " \($0.rawValue.lowercased())" } ?? "")
        case .switchTo(let app): return "switch \(app.lowercased())"
        case .fullScreen(let isFilm): return isFilm ? "film full screen" : "window full"
        case .arrange(let app, let place): return "window \(place)" + (app.map { " \($0.lowercased())" } ?? "")
        case .showNumbers: return "numbers on"
        case .hideNumbers: return "numbers off"
        case .again: return "again"
        case .more(let amount): return "more \(amount)"
        case .cover: return "cover"
        case .lock: return "lock"
        case .leaving: return "leaving"
        }
    }

    private static func plain(_ text: String) -> String { Words.normalized(text).joined(separator: " ") }

    static let all: [(say: String, means: String)] = [
        ("Scroll down.", "scroll down normal"), ("Scroll up.", "scroll up normal"), ("Scroll down a bit.", "scroll down little"),
        ("Scroll up a little.", "scroll up little"), ("Scroll down a lot.", "scroll down lot"), ("Scroll to the top.", "scroll up end"),
        ("Scroll to the bottom.", "scroll down end"), ("Scroll to the right.", "scroll right normal"), ("Page down.", "scroll down lot"),
        ("Go to the top of the page.", "scroll up end"), ("Please scroll down.", "scroll down normal"), ("Can you scroll up a bit?", "scroll up little"),
        ("Click twelve.", "click left #12"), ("Click number five.", "click left #5"), ("Click thirty four.", "click left #34"),
        ("Click on seven.", "click left #7"), ("Double click nine.", "click double #9"), ("Right click sixteen.", "click right #16"),
        ("Click one hundred and two.", "click left #102"), ("Click number two.", "click left #2"), ("Click number four.", "click left #4"),
        ("Number eleven.", "click left #11"), ("Click Submit.", "click left submit"), ("Click on Sign in.", "click left sign in"),
        ("Click the Continue button.", "click left continue"), ("Double click Budget.", "click double budget"), ("Right click on Invoices.", "click right invoices"),
        ("Press Cancel.", "click left cancel"), ("Click Download.", "click left download"), ("Click.", "click left here"),
        ("Double click.", "click double here"), ("Right click.", "click right here"), ("Type hello everyone.", "type hello everyone"),
        ("Type see you tomorrow at ten.", "type see you tomorrow at 10"), ("Type thank you for your help.", "type thank you for your help"),
        ("Type the meeting is on Thursday.", "type the meeting is on thursday"), ("Type I will be there soon.", "type i will be there soon"),
        ("Press enter.", "key return"), ("Press escape.", "key esc"), ("Press tab.", "key tab"), ("Press the space bar.", "key space"),
        ("Press delete.", "key delete"), ("Press the down arrow.", "key down"), ("Press up arrow three times.", "key up x3"), ("Press tab twice.", "key tab x2"),
        ("Press command S.", "key cmd+s"), ("Press command shift T.", "key cmd+shift+t"), ("Press control C.", "key ctrl+c"),
        ("Press option left.", "key opt+left"), ("Press page down.", "key pagedown"), ("New tab.", "key cmd+t"), ("Open a new tab.", "key cmd+t"),
        ("Close this tab.", "key cmd+w"), ("Next tab.", "key ctrl+tab"), ("Previous tab.", "key shift+ctrl+tab"), ("Reopen closed tab.", "key cmd+shift+t"),
        ("Go back.", "key cmd+["), ("Go forward.", "key cmd+]"), ("Reload the page.", "key cmd+r"), ("Zoom in.", "key cmd++"), ("Zoom out.", "key cmd+-"),
        ("Actual size.", "key cmd+0"), ("Find invoice on this page.", "find invoice"), ("Search this page for shipping.", "find shipping"),
        ("Find the word garden.", "find garden"), ("Open Safari.", "open safari"), ("Open Mail.", "open mail"), ("Open the Notes app.", "open notes"),
        ("Open Calendar.", "open calendar"), ("Launch Spotify.", "open spotify"), ("Open the Downloads folder.", "open downloads"),
        ("Open my Documents folder.", "open documents"), ("Open System Settings.", "open system settings"), ("Open Google Chrome.", "open google chrome"),
        ("Open wikipedia dot org.", "open wikipedia.org"), ("Go to apple dot com.", "open apple.com"), ("Switch to Safari.", "switch safari"),
        ("Switch to Finder.", "switch finder"), ("Switch to Messages.", "switch messages"), ("Switch to Jarvis.", "switchTo(\"jarvis\")"),
        ("Switch to Alfred.", "switchTo(\"alfred\")"), ("Move the window to the left.", "window left"), ("Move this window to the right.", "window right"),
        ("Put Notes on the left.", "window left notes"), ("Make the window full screen.", "window full"), ("Maximize the window.", "window full"),
        ("Minimize the window.", "window minimize"), ("Copy that.", "key cmd+c"), ("Paste.", "key cmd+v"), ("Cut.", "key cmd+x"), ("Undo.", "key cmd+z"),
        ("Undo that.", "key cmd+z"), ("Select all.", "key cmd+a"), ("Save the document.", "key cmd+s"), ("Show numbers.", "numbers on"),
        ("Again.", "again"), ("A little more.", "more little"), ("Stop.", "stop"), ("Skip.", "skip"), ("Samantha, sleep.", "sleep"),
    ]

    static let goodbyes = [
        "Bye, NAME.", "Goodbye, NAME.", "Bye bye, NAME.", "Okay, bye.", "Thanks NAME, bye.", "Thank you, goodbye.", "Good night, NAME.",
        "See you later, NAME.", "That's all, NAME.", "Alright, that's all for now.", "Bye for now.", "Okay NAME, see you.", "Cool, thanks, bye.",
        "NAME, go to sleep.", "Bye.",
    ]

    static let notGoodbyes = [
        "Tell Amy I said bye.", "Say goodbye to the team on Slack.", "Buy milk on the way home.", "What's the time?", "Open WhatsApp.", "Bye the way, what's the weather?",
    ]

    static let otherNames = [
        "Amanda", "Samuel", "Sam", "Santa", "Martha", "Susanna", "Diana", "Tamara", "Hannah", "Anna", "Mandy", "Matthew", "Thomas", "Travis",
        "Harris", "Marvin", "Jarrod", "Alfie", "Albert", "Alfonso", "Wilfred", "Frederick", "Alex", "Sarah", "Emma", "Sophia", "Olivia", "Ava",
        "Mia", "Charlotte", "Amelia", "James", "John", "Robert", "Michael", "David", "Daniel", "Joseph", "Chris", "Andrew", "Ryan", "Jason",
        "Kevin", "Brian", "George", "Edward", "Henry", "Jack", "Oliver", "Lucas", "Isabella", "Natasha", "Vanessa", "Rebecca", "Jessica",
        "Angela", "Monica", "Patricia", "Jennifer", "Carlos", "Maria", "Pedro", "Luis", "Marta",
    ]

    static let greetingsToOthers = ["Hey OTHER, can you come here for a second?", "Hi OTHER, how was your day?", "Okay OTHER, let's go."]

    static let chats = [
        "I think we should leave a bit earlier tomorrow, the traffic was awful today.", "The soup needs more salt, but the bread turned out really well.",
        "They moved the meeting to Thursday, so we have two more days to get ready.", "I can't find my keys anywhere, I had them in my hand a minute ago.",
        "We could paint this wall green and leave the other one white.", "He told me the train was late again and he missed the first half.",
        "Can you pass me that blue folder? No, the one behind the lamp.", "It rained all weekend, so we stayed in and watched old films.",
        "My sister is coming on Friday and she wants to see the garden.", "I'll finish this page first, then I'll help you with the boxes.",
    ]

    static let quotes = [
        "I was talking to my neighbour and I said PHRASE to her.", "He turned around and shouted PHRASE across the street.",
        "My friend keeps saying PHRASE every time she walks in.", "All you have to do is say, PHRASE, and it opens.",
        "So then I said, PHRASE, how are you, and there was no answer.", "The man at the door just said, PHRASE, as if they were old friends.",
    ]

    static let quoting = [
        "I was talking to my neighbour and then I said", "He turned around at the door and shouted", "Whenever she comes in she says", "So then the man over there said",
    ]

    static let mentions = [
        "I told NAME about the trip yesterday.", "NAME said she would be late tonight.", "Have you seen NAME today?", "He said hey NAME and walked out.",
        "That's what NAME always says.", "We had dinner with NAME and her brother.", "NAME is coming over later.", "Say thanks to NAME for me.",
        "Oh, NAME is here already.", "So NAME called me back.",
    ]
}
