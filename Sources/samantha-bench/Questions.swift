/// Thirty spoken questions for the conversation tests.
enum Questions {
    struct Question: Sendable {
        let text: String
        /// 16 kHz, cut right after the last sound.
        let samples: [Float]
    }

    static let texts = [
        "What's the capital of Australia?",
        "How long should I boil an egg if I like it soft?",
        "Who wrote Pride and Prejudice?",
        "What's a good name for a goldfish?",
        "Why is the sky blue?",
        "How many minutes are there in a day?",
        "What should I cook tonight with eggs and potatoes?",
        "Is it better to run in the morning or in the evening?",
        "What's the difference between a crocodile and an alligator?",
        "Can you give me a word that means very tired?",
        "What year did people first land on the moon?",
        "I can't decide between tea and coffee. What do you think?",
        "How do you say thank you in Japanese?",
        "What's seventeen times six?",
        "Why do cats purr?",
        "What's a polite way to say no to a meeting?",
        "How far away is the sun?",
        "Who painted the Mona Lisa?",
        "I'm feeling a bit nervous about a presentation tomorrow.",
        "What's the tallest mountain in Europe?",
        "How much water should I drink in a day?",
        "What's a good film for a rainy evening?",
        "Why do leaves change colour in autumn?",
        "What does the word serendipity mean?",
        "How many strings does a violin have?",
        "Tell me something interesting about octopuses.",
        "What's the best way to remember people's names?",
        "Is a tomato a fruit or a vegetable?",
        "How long does it take to learn to play the guitar?",
        "What should I do with bananas that are going brown?",
    ]

    static func load() async throws -> [Question] {
        let items = texts.enumerated().map { Recordings.Item(text: $1, voice: Recordings.voices[$0 % 4]) }
        return zip(texts, try await Recordings.load("questions", items)).map(Question.init)
    }
}
