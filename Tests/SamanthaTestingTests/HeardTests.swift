import Testing
@testable import SamanthaTesting

@Suite struct HeardTests {
    @Test func wordsAreWholeWords() {
        #expect(!Heard("I know").says("no"))
        #expect(!Heard("It was 16 degrees").says("6"))
        #expect(!Heard("Yesterday, at noon").says("yes"))
        #expect(!Heard("anyway, see you").says("way"))
        #expect(Heard("No, not yet").says("no"))
    }

    @Test func phrasesAreWordsInARow() {
        #expect(Heard("Tell her I'm on my way!").says("on my way"))
        #expect(!Heard("my way is on").says("on my way"))
        #expect(Heard("The train leaves at 7:05").says("7:05"))
        #expect(Heard("It leaves at 7.05").says("7:05"))
    }

    @Test func curlyAndStraightApostrophesAreTheSame() {
        #expect(Heard("You didn’t message him").says("didn't"))
        #expect(Heard("You didn't message him").says("didn’t"))
    }

    @Test func theFirstPlaceOfAWordIsFound() {
        #expect(Heard("The evening one, not the morning").first("evening") == 1)
        #expect(Heard("nothing here").first("evening") == nil)
    }
}
