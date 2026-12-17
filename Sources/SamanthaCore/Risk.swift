import Foundation

/// What could go wrong with an action. Each of these needs the user's yes.
public enum Risk: Equatable, Sendable {
    /// A message or a form goes out. The user's own words can allow this one.
    case send
    /// Anything else that reaches other people: publishing, sharing, calling.
    case share
    case erase, pay
    /// A password, or something else that protects an account or this Mac.
    case password
    /// An app quits, or a window closes with unsaved work.
    case quit
    /// Something runs: a command, a script, an unknown program.
    case command
    /// Nothing says what it would do.
    case unclear
    /// No risk at all, but the user wants to be asked every time.
    case anything

    /// Only a click or a key press counts as a yes. A voice on the radio must not be able to delete anything.
    public var needsHand: Bool { self == .erase || self == .pay || self == .password }

    /// The worse of the two.
    static func worst(_ a: Risk?, _ b: Risk?) -> Risk? { order.first { $0 == a || $0 == b } }
    static let order: [Risk] = [.password, .pay, .erase, .command, .quit, .share, .send, .unclear, .anything]
}

extension Risk {
    /// What a button, link or menu item does, judged by its own words. Nil is harmless.
    /// `nearby` is the text around it: "OK" says nothing until you read the question above it.
    /// `further` is the text beyond that, where the total of an order can be. `isCut` says that some of it is missing.
    static func of(label: String, nearby: String, further: String = "", isCut: Bool = false, mayBeTitle: Bool = false) -> Risk? {
        let isLatin = isLatin(label)
        if symbols.contains(label.trimmingCharacters(in: .whitespaces)) { return nil }
        let hasPrice = label.contains(price)
        var words = split(label)
        for phrase in harmless { words = removing(phrase, from: words) }
        guard !words.isEmpty || split(label).isEmpty else { return nil }
        // "Amazon, your order has shipped" is something to read. "Delete this order" isn't.
        if mayBeTitle, isLatin, words.count > 5, !answers.contains(words[0]), find(vague, in: [words[0]]) == nil {
            if questions.contains(words[0]), !label.contains("?") { return nil }
            if let risk = find([actions[0]], in: words) ?? find(unmistakable, in: words) { return risk }
            // "Want to leave? Delete your account"
            for sentence in label.split(whereSeparator: { ".?!:;—".contains($0) }) {
                let start = Array(split(String(sentence)).drop { openers.contains($0) })
                if let risk = find(actions, in: start, atStart: true) ?? find(openings, in: start, atStart: true) { return risk }
            }
            return nil
        }
        // A price on its own is a button. "Desk lamp €29" is a link to a lamp.
        if hasPrice, !mayBeTitle || words.allSatisfy({ $0.allSatisfy(\.isNumber) }) { return .pay }
        let own = find(actions, in: words) ?? find(openings, in: words, atStart: true) ?? exact[words.joined(separator: " ")]
        if own == .send, nearby.contains(price), find(transfers, in: split(nearby)) != nil { return .pay }
        if let own { return own }
        if backingOut.contains(words.joined(separator: " ")) { return nil }
        let around = split(nearby), isReadable = isLatin && !words.isEmpty
        let warning = find(warnings, in: around), isVague = !isReadable || find(vague, in: words) != nil || words == ["get"]
        // "Are you sure you want to delete it?" warns, and also says what OK does.
        if let warning { return isVague ? worst(warning, find(actions, in: around)) : warning }
        guard isVague else { return nil }
        if let risk = find(actions, in: around) ?? find(hints, in: around + words) { return risk }
        if !isReadable || !mild.contains(words[0]) {
            let beyond = split(further)
            if let warning = find(warnings, in: beyond) { return worst(warning, find(actions, in: beyond)) }
            if further.contains(price), find(hints, in: beyond) == .pay { return .pay }
            if isCut { return .unclear }
        }
        // Without any text around them, "Next" and "Save" are still clear enough. "OK" isn't.
        return isReadable && (!around.isEmpty || mild.contains(words[0])) ? nil : .unclear
    }

    private nonisolated(unsafe) static let price = /[$€£¥]\s?\d|\d\s?[$€£¥]/

    /// Lowercased words without accents. Also takes names like `sendButton` and `trash.fill` apart.
    static func split(_ text: String) -> [String] {
        // "MacBook Pro" is a name. `sendButton` is one word that starts small, or ends in what it is.
        let isCode = !text.contains(" ") && (text.first?.isLowercase == true || text.hasSuffix("Button") || text.hasSuffix("Icon"))
        var spaced = ""
        for scalar in text.precomposedStringWithCompatibilityMapping.unicodeScalars where !scalar.properties.isDefaultIgnorableCodePoint {
            if isCode, scalar.properties.isUppercase, let last = spaced.unicodeScalars.last, last.properties.isLowercase { spaced += " " }
            spaced.unicodeScalars.append(scalar)
        }
        return Words.normalized(spaced.folding(options: .diacriticInsensitive, locale: nil))
    }

    /// A Cyrillic "е" in "Delеte" looks the same and reads differently.
    private static func isLatin(_ text: String) -> Bool {
        text.precomposedStringWithCompatibilityMapping.unicodeScalars
            .allSatisfy { !$0.properties.isAlphabetic || $0.value < 0x250 || (0x1E00...0x1EFF).contains($0.value) }
    }

    private static func removing(_ phrase: [String], from words: [String]) -> [String] {
        guard let start = words.indices.first(where: { words[$0...].starts(with: phrase) }) else { return words }
        return Array(words[..<start] + words[(start + phrase.count)...])
    }

    private typealias Table = [(risk: Risk, phrases: [[String]])]

    private static func find(_ table: Table, in words: [String], atStart: Bool = false) -> Risk? {
        table.first { entry in
            entry.phrases.contains { phrase in
                atStart ? words.starts(with: phrase) : words.indices.contains { words[$0...].starts(with: phrase) }
            }
        }?.risk
    }

    private static func table(_ entries: [(Risk, [String])]) -> Table {
        entries.map { ($0.0, phrases($0.1)) }
    }
    private static func phrases(_ list: [String]) -> [[String]] { list.map { $0.split(separator: " ").map(String.init) } }

    // MARK: - Words

    // Samantha understands English only, but websites come in every language. The words for sending, paying and
    // deleting are here in Portuguese, Spanish, French, German and Italian as well.

    /// What buttons and menu items say. The worst comes first: whatever protects an account.
    private static let actions = table([
        (.password, [
            "password", "passwords", "passcode", "passphrase", "passkey", "passkeys", "two factor", "2fa", "two step", "2 step", "security key",
            "security keys", "recovery key", "recovery code", "recovery codes", "recovery email", "recovery phone", "ssh key", "api key",
            "token", "access key", "private key", "remote login", "remote management", "screen sharing", "filevault", "firewall", "gatekeeper",
            "palavra passe", "senha", "contrasena", "mot de passe", "passwort",
        ]),
        (.pay, [
            "pay", "payer", "pagar", "paga", "buy", "purchase", "checkout", "check out", "subscribe", "donate", "transfer", "withdraw", "top up",
            "bid", "bet", "reserve", "sell", "invest", "trade", "redeem", "send money", "rent", "upgrade", "place order", "place your order",
            "order now", "book now", "start trial", "free trial", "start subscription", "start your subscription",
            "make payment", "make a payment", "complete payment", "submit payment", "confirm payment", "send payment", "add payment",
            "complete booking", "complete order", "complete purchase", "complete your", "confirm booking", "confirm order", "confirm purchase",
            "confirm and pay", "add funds", "add money", "comprar", "encomendar", "transferir", "subscrever", "suscribirse", "acheter", "commander", "virer", "reserver",
            "bezahlen", "kaufen", "bestellen", "uberweisen", "buchen", "acquista", "ordina", "prenota",
            "compra", "finalizar pedido", "fazer pedido", "hacer pedido", "realizar pedido", "tramitar pedido", "passer commande", "passer la commande",
            "valider la commande", "zahlen", "kasse", "kauf", "kostenpflichtig", "acquisto", "doar", "donar", "spenden", "faire un don", "dona ora",
            "assinar", "s'abonner", "abonnieren", "abbonati",
        ]),
        (.erase, [
            "delete", "erase", "remove", "trash", "bin", "discard", "wipe", "reset", "uninstall", "overwrite", "replace", "revert", "purge",
            "destroy", "deactivate", "terminate", "revoke", "unlink", "leave", "cut and", "don't save", "dont save", "without saving", "clear", "empty",
            "close account", "close my account", "cancel subscription", "cancel plan", "cancel order", "cancel booking", "cancel reservation",
            "cancel membership", "cancel account", "cancel my", "cancel your", "end subscription", "drop table", "drop database", "force push",
            "apagar", "eliminar", "excluir", "remover", "borrar", "supprimer", "effacer", "loschen", "entfernen", "elimina", "cancella", "rimuovi",
            "deletar", "esvaziar", "vaciar", "vider", "leeren", "svuota",
        ]),
        (.command, ["execute", "run anyway", "open anyway", "keep anyway", "install anyway", "allow anyway"]),
        (.quit, ["quit", "log out", "logout", "log off", "logoff", "sign out", "sign off", "shut down", "restart",
            "terminar sessao", "cerrar sesion", "se deconnecter", "abmelden", "disconnetti"]),
        (.share, [
            "publish", "merge", "deploy", "go live", "collaborator", "collaborators", "close issue", "close pull request", "sign in with", "start broadcast", "facetime", "invite", "create pull request", "push origin", "make public",
            "repository public", "visibility", "anyone with the link", "repost", "retweet", "adopt and sign", "sign and", "upload", "grant access",
            "give access", "apply now", "sign up", "register", "rsvp", "unsubscribe", "unfriend", "share",
            "publicar", "partilhar", "compartilhar", "publier", "partager", "veroffentlichen", "teilen", "pubblica", "condividi",
        ]),
        (.send, [
            "send", "submit", "tweet", "enviar", "submeter", "responder", "envoyer", "repondre", "soumettre", "senden", "absenden", "antworten",
            "invia", "rispondi",
        ]),
    ])

    /// Words that are an action only when the label starts with them. "Morning Run" is a song, "Books" is an app.
    private static let openings = table([
        (.pay, ["book", "order"]),
        (.command, ["run"]),
        (.quit, ["exit"]),
        (.share, ["call", "dial", "block", "sign here", "sign now", "sign document", "sign petition", "sign contract", "sign agreement", "sign the", "sign this", "sign it", "create release", "push to"]),
        (.send, ["post", "reply", "comment"]),
    ])

    /// Words that are an action only when they are the whole label. "Release v1.2" is a title.
    private static let exact: [String: Risk] = ["release": .share, "push": .share, "public": .share, "sign": .share]

    /// These mean the same in the middle of a long label.
    private static let unmistakable = table([
        (.pay, ["pay now", "buy now", "checkout", "place order", "place your order", "order now", "book now", "confirm payment", "confirm purchase"]),
        (.erase, ["delete my", "delete your", "delete this", "delete all", "erase all"]),
    ])

    /// "You send €20" makes "Send" a payment.
    private static let transfers = table([(.pay, ["you send", "you'll send", "you pay", "amount", "fee", "fees", "gets", "receives", "balance", "transfer", "total"])])

    /// Text in a dialog that makes every button in it worth a question, whatever the button says.
    private static let warnings = table([
        (.pay, ["will be charged", "you'll be charged", "amount due", "total due"]),
        (.erase, [
            "undone", "permanently", "will be lost", "will lose", "will erase", "will delete", "will remove", "will be deleted", "will be erased",
            "will be removed", "will be replaced",
        ]),
        (.unclear, ["are you sure", "downloaded from the internet", "can't be opened", "can't verify", "malware", "control your computer", "record your screen",
            "full disk access", "allow the applications", "allow the apps"]),
    ])

    /// Labels that only make sense with the text around them.
    private static let vague = table([(.unclear, [
        "ok", "okay", "yes", "no", "continue", "confirm", "next", "proceed", "go", "finish", "done", "apply", "save", "update", "change",
        "accept", "agree", "allow", "authorize", "authorise", "approve", "grant", "enable", "disable", "turn off", "install", "trust",
        "restore", "got it",
        "sim", "si", "oui", "ja", "continuar", "confirmar", "seguinte", "siguiente", "continuer", "confirmer", "suivant", "weiter",
        "bestatigen", "continua", "conferma", "avanti", "aceitar", "aceptar", "accepter", "akzeptieren", "accetta", "valider",
    ])])

    /// What the text above "OK" and "Continue" says.
    private static let hints = table([
        (.pay, ["payment", "total", "price", "card", "billing", "bought", "charged", "pagamento", "pago", "paiement", "zahlung"]),
        (.erase, ["unsaved", "lost", "deleted", "erased", "removed", "replaced", "already exists", "save the changes", "save your changes"]),
        (.send, ["recipient", "recipients", "message", "sent"]),
        (.unclear, [
            "allow", "authorize", "authorise", "permission", "permissions", "access", "grant", "install", "trust", "agree", "accept", "enable",
            "disable", "turn off", "restore",
        ]),
    ])

    /// Taken out of a label before it is read.
    private static let harmless = phrases([
        "release notes", "exit full screen", "reset zoom", "find and replace", "address book", "order by", "sort order", "clear search",
        "clear filter", "clear filters", "clear selection", "clear formatting", "reply in thread", "leave a", "remove filter", "remove filters", "reset filter", "reset filters", "undo delete",
        "undo remove", "block quote", "merge cells", "merge all windows", "merge windows",
    ])
    /// The way out of a question.
    private static let backingOut: Set<String> = ["cancel", "back", "go back", "close", "dismiss", "not now", "don't allow", "keep", "keep editing", "later"]
    private static let symbols: Set<String> = ["+", "<", ">", "‹", "›", "«", "»", "…", "⋯", "...", "•••", "☰", "?", "ⓘ"]

    private static let mild: Set<String> = ["next", "done", "save"]
    private static let questions: Set<String> = ["how", "why", "what", "when", "where", "who", "which", "should"]
    /// "Yes, I want to delete my account" is a button, however long it is.
    private static let answers: Set<String> = ["i", "i'm"]
    private static let openers: Set<String> = ["please", "permanently", "click", "tap", "press", "here", "to", "now"]
}
