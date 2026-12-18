import Foundation

public enum Secret {
    public enum Asked: Int, Comparable, Sendable {
        case code, secret
        public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    static let words = [
        "password", "passcode", "passphrase", "cvv", "cvc", "senha", "contrasena", "passwort", "kennwort", "mot de passe", "palavra passe",
    ]
    static let spoken = words + [
        "passwords", "pin code", "pin number", "pin is", "my pin", "the pin", "your pin", "security code", "verification code", "one time code",
        "recovery code", "card number",
    ]
    static let codes = ["pin", "code", "codes", "otp", "2fa"]
    static let apps = [["claude", "code"], ["vs", "code"], ["visual", "studio", "code"]]
    public static let notKept = "Not kept, because it mentioned a password or code."

    static func said(_ text: String) -> [String] {
        var words = Risk.split(text), index = 0
        while index < words.count {
            if let app = apps.first(where: { words[index...].starts(with: $0) }) { words.removeSubrange(index..<index + app.count) } else { index += 1 }
        }
        return words
    }

    static func mentions(_ phrases: [String], in text: String) -> Bool {
        let said = said(text)
        return phrases.contains { Words.appears($0.split(separator: " ").map(String.init), in: said) }
    }

    static func hasNumber(_ text: String) -> Bool {
        var digits = 0
        for word in Words.normalized(text) {
            digits = word.allSatisfy(\.isNumber) ? digits + word.count : Words.digit(word) == nil ? 0 : digits + 1
            if digits >= 3 { return true }
        }
        return false
    }

    public static func isMentioned(in text: String) -> Bool { mentions(spoken, in: text) || hasNumber(text) && mentions(codes, in: text) }

    public static func asks(_ sentence: String) -> Asked? {
        if mentions(spoken, in: sentence) { return .secret }
        return mentions(codes, in: sentence) ? .code : nil
    }

    public static func answers(_ text: String, _ asked: Asked) -> Bool { asked == .secret || hasNumber(text) }

    public static func hasCard(_ text: String) -> Bool { hidingCards(text) != text }

    public static func isPrivate(_ text: String) -> Bool { isMentioned(in: text) || hasCard(text) }

    public static func kept(_ text: String, isSaid: Bool) -> String { isSaid && isMentioned(in: text) ? notKept : hidingCards(text) }

    static func hidingCards(_ text: String) -> String {
        text.replacing(/\+?\d+(?:[ -]\d+)*/) { found in isCard(found.output) ? "•••" : String(found.output) }
    }

    static func isCard(_ run: Substring) -> Bool {
        guard !run.hasPrefix("+") else { return false }
        var digits: [Int] = []
        for group in run.split(whereSeparator: { !$0.isNumber }) {
            digits += group.compactMap(\.wholeNumberValue)
            if (13...19).contains(digits.count), isCardStart(digits), isLuhn(digits) { return true }
        }
        return false
    }

    static func isCardStart(_ digits: [Int]) -> Bool {
        let two = digits[0] * 10 + digits[1], three = two * 10 + digits[2], four = three * 10 + digits[3]
        return digits[0] == 4 || (51...55).contains(two) || [34, 36, 37, 38, 62, 65].contains(two) || (300...305).contains(three)
            || (644...649).contains(three) || four == 6011 || (2221...2720).contains(four) || (3528...3589).contains(four)
    }

    static func isLuhn(_ digits: [Int]) -> Bool {
        let sum = digits.reversed().enumerated().reduce(0) { total, next in
            let doubled = next.offset % 2 == 1 ? next.element * 2 : next.element
            return total + (doubled > 9 ? doubled - 9 : doubled)
        }
        return sum % 10 == 0
    }
}
