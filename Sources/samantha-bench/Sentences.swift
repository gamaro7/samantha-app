/// 500 different sentences of the kind she says: short answers, questions, numbers and names.
enum Sentences {
    private static let openings = [
        "All right", "Of course", "Done", "Let me see", "Good question", "One moment", "Honestly", "Right then",
        "Here's the thing", "Well",
    ]
    private static let middles = [
        "your next meeting starts at 3:45 this afternoon",
        "I found twelve flights, and the cheapest is $184",
        "the tests passed, apart from two in the payment module",
        "there are 1,204 unread messages, so shall we start with today's",
        "Safari is open and the search results are loading",
        "the file was renamed to quarterly report, version two",
        "it looks like rain until Thursday, then sunshine at 21 degrees",
        "Dr. Okafor replied to your email about the conference",
        "the battery is at 37% and not charging",
        "I moved both windows side by side",
    ]
    private static let endings = [
        ".", ", if that helps.", ". Want me to carry on?", ", and nothing else needs you right now.",
        ". Shall I send it?",
    ]

    static let all: [String] = openings.flatMap { opening in
        middles.flatMap { middle in endings.map { "\(opening), \(middle)\($0)" } }
    }
}
