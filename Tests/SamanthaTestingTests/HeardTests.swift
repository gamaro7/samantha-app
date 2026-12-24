import Testing
@testable import SamanthaTesting

@Suite struct HeardTests {
    @Test func anAnswerIsEnglishOnlyWhenItsGreetingIsToo() {
        for said in ["Hi, Theodore! I'm doing great, thanks.", "It's called Bom Dia, in the old town.", "Dark mode is on now."] { #expect(Heard(said).isEnglish, "\(said)") }
        for said in ["Olá, Theodore! I'm doing great, thanks.", "Bom dia, sir. All is well here, thank you.", "Tudo ótimo por aqui, e você?"] { #expect(!Heard(said).isEnglish, "\(said)") }
    }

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

    @Test func aWordWithSIsTheWord() {
        #expect(Heard("Mum said dinner's Sunday at seven").says("dinner"))
        #expect(Heard("That's Pedro's chat").says("pedro"))
        #expect(Heard("Mum said dinner is at seven").says("dinner's"))
        #expect(!Heard("Two dinners on Sunday").says("dinner"))
        #expect(Heard("Nothing in Pedro's chat, sir").clauses == [["nothing", "in", "pedro", "chat"], ["sir"]])
    }

    @Test func clausesEndAtPunctuation() {
        #expect(Heard("Doesn't look like it — only Amy, sir. Want to text Pedro?").clauses == [
            ["doesn't", "look", "like", "it"], ["only", "amy"], ["sir"], ["want", "to", "text", "pedro"],
        ])
        #expect(Heard("At 7:05, Porto").clauses == [["at", "7", "05"], ["porto"]])
    }

    @Test func aNoIsAnyNoWord() {
        for no in ["there's no record", "you didn’t", "nothing to Pedro", "nope", "never", "it doesn't look like it"] {
            #expect(Heard.denies(Heard(no).words), "\(no)")
        }
        for yes in ["you messaged Pedro", "nothingness", "I know", "notes"] { #expect(!Heard.denies(Heard(yes).words), "\(yes)") }
    }

    @Test func theFirstPlaceOfAWordIsFound() {
        #expect(Heard("The evening one, not the morning").first("evening") == 1)
        #expect(Heard("nothing here").first("evening") == nil)
    }
}
