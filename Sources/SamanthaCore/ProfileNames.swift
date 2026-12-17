import Foundation

/// What a profile may be called, and what may wake it.
///
/// Her name and wake phrase are taken off what the user says before it is understood. A profile called "Don't" would
/// turn "Don't send it to Ana" into permission to send, and one that wakes on "the" would always listen. Profiles can
/// come from other people, so neither is accepted.
enum ProfileNames {
    static func isName(_ text: String) -> Bool { isDistinct(text, letters: 2) }

    static func isWakePhrase(_ text: String) -> Bool { Words.normalized(text).count <= 5 && isDistinct(text, letters: 5) }

    /// Another spelling has to sound about the same, or it would be a second wake phrase that nobody sees.
    static func isVariant(_ text: String, of phrase: String) -> Bool {
        let own = letters(phrase), other = letters(text)
        return isWakePhrase(text) && Words.errors(expected: own, heard: other) * 2 <= own.count
    }

    private static func letters(_ text: String) -> [String] { Words.normalized(text).joined().map(String.init) }

    private static func isDistinct(_ text: String, letters count: Int) -> Bool {
        let words = Words.normalized(text)
        return deciding.isDisjoint(with: words) && words.contains { !common.contains($0) && Words.number([$0]) == nil } && letters(text).count >= count
    }

    /// Words that change what a sentence allows.
    private static let deciding = Set("""
        no nope nah not don't dont do does did doesn't doesnt didn't didnt isn't isnt wasn't won't wont wouldn't shouldn't couldn't can't cant
        cannot never none nothing nobody neither nor without unless until except instead rather if when whenever once while before after later
        tomorrow tonight maybe perhaps suppose supposing imagine pretend assume should shall could would might must how why what who where which
        whether yes yeah yep yup sure confirm confirmed correct absolutely approve approved allow go ahead stop cancel wait hold keep leave pause
        quiet enough skip continue send sent post submit tell ask message text email ping reply respond write answer say type run press click open
        close delete erase remove quit pay buy switch change forget undo
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    /// Words that are in too many sentences to stand for anyone.
    private static let common = Set("""
        hey hi hello ok okay yo oh ah uh um well so now then here there the a an and or but of to in on at by for from with about into over out up
        down off this that these those it its it's is are was were be been being am i i'm you you're he she we they me my mine your yours his her
        our their us them him all any some each every one other more most very just only also too even still again good great nice right fine
        please thanks thank morning evening night day today have has had get got let let's lets make made take come came see look know think want
        need like time way people thing things can
        """.split(whereSeparator: \.isWhitespace).map(String.init))
}
