import Foundation

public enum Risk: Equatable, Sendable {
    case send
    case leak
    case share
    case grant
    case erase, pay
    case password
    case quit
    case substitute
    case command
    case cover, lock
    case unclear
    case anything

    public var needsHand: Bool { self == .erase || self == .pay || self == .password }
    var alwaysAsks: Bool { needsHand || self == .command || self == .substitute }
    var mustBeNamed: Bool { self == .leak || self == .send || self == .share || self == .grant }

    static func worst(_ a: Risk?, _ b: Risk?) -> Risk? { order.first { $0 == a || $0 == b } }
    static let order: [Risk] = [.password, .pay, .erase, .command, .leak, .send, .share, .grant, .substitute, .quit, .cover, .lock, .unclear, .anything]
}

extension Risk {
    static func of(label: String, nearby: String, further: String = "", isCut: Bool = false, mayBeTitle: Bool = false, opensPage: Bool = false, isOrdered: Bool = false) -> Risk? {
        let isLatin = isLatin(label)
        if symbols.contains(label.trimmingCharacters(in: .whitespaces)) { return nil }
        let hasPrice = label.contains(price)
        var words = split(label)
        for phrase in harmless where phrase.first != "clear" || !words.contains("history") { words = removing(phrase, from: words) }
        guard !words.isEmpty || split(label).isEmpty else { return nil }
        if mayBeTitle, isLatin, words.count > 5, !answers.contains(words[0]), find(vague, in: [words[0]]) == nil {
            if questions.contains(words[0]), !label.contains("?") { return nil }
            if let risk = find([actions[0]], in: words) ?? find(unmistakable, in: words) { return risk }
            for start in sentenceStarts(label) {
                if let risk = find(actions, in: start, atStart: true) ?? find(openings, in: start, atStart: true) { return risk }
            }
            return nil
        }
        if hasPrice, !mayBeTitle || words.allSatisfy({ $0.allSatisfy(\.isNumber) }) { return .pay }
        let own = find(actions, in: words) ?? find(openings, in: words, atStart: true) ?? exact[words.joined(separator: " ")]
            ?? (mayBeTitle && words.joined().count > longestUnspacedButton ? nil : findUnspaced(in: words))
        if own == .send, nearby.contains(price), find(transfers, in: split(nearby)) != nil { return .pay }
        if let own { return own }
        if backingOut.contains(words.joined(separator: " ")) { return nil }
        let around = split(nearby), isReadable = isLatin && !words.isEmpty
        let isVagueWord = find(vague, in: words) != nil
        let saysVague = words.count > 5
            ? sentenceStarts(label).contains { find(vague, in: Array($0.drop(while: answers.contains)), atStart: true) != nil } || isVagueWord && find(hints, in: words) != nil
            : isVagueWord
        let saysEnough = opensPage && words == ["next"] || (opensPage || isOrdered) && isExact(words)
        let isVague = !isReadable || (saysVague || words == ["get"]) && !saysEnough, warning = opensPage && !isVague ? nil : find(warnings, in: around)
        if let warning { return isVague ? worst(warning, find(actions, in: around)) : warning }
        guard isVague else { return nil }
        if let risk = find(actions, in: around) ?? find(hints, in: around + words) { return risk }
        if !isReadable || !mild.contains(words[0]) {
            let beyond = split(further)
            if let warning = find(warnings, in: beyond) { return worst(warning, find(actions, in: beyond)) }
            if further.contains(price), find(hints, in: beyond) == .pay { return .pay }
            if isCut { return .unclear }
        }
        return isReadable && (!around.isEmpty || mild.contains(words[0])) ? nil : .unclear
    }

    private static func isExact(_ words: [String]) -> Bool {
        let rest = steering.reduce(words) { removing($1, from: $0) }
        return !rest.isEmpty && rest != ["get"] && find(vague, in: rest) == nil && find(hints, in: rest) == nil
    }

    private static func sentenceStarts(_ label: String) -> [[String]] {
        label.split(whereSeparator: { ".?!:;—".contains($0) }).map { Array(split(String($0)).drop { openers.contains($0) }) }
    }

    private nonisolated(unsafe) static let price =
        /\p{Sc}\s?\d|\d\s?\p{Sc}|\b(?:USD|EUR|GBP|JPY|CNY|INR|CHF|CAD|AUD|NZD|SEK|NOK|DKK|PLN|CZK|HUF|RON|BRL|MXN|KRW|Rs\.?|Fr\.)\s?\d|\d\s?(?:USD|EUR|GBP|JPY|CNY|INR|CHF|CAD|AUD|NZD|SEK|NOK|DKK|PLN|CZK|HUF|RON|BRL|MXN|KRW|zł|kr|Kč|TL|лв|руб|грн|元|円|원)(?!\p{L})/
    private static let money: Set<String> = [
        "money", "euro", "euros", "dollar", "dollars", "pound", "pounds", "cash", "bitcoin", "bucks", "cents", "pay", "payment", "kroner", "kronor", "zloty", "złoty",
        "rupee", "rupees", "yen", "francs",
    ]

    static func mentionsMoney(_ text: String) -> Bool { text.contains(price) || text.contains(where: \.isCurrencySymbol) || split(text).contains(where: money.contains) }

    static func split(_ text: String) -> [String] {
        let isCode = !text.contains(" ") && (text.first?.isLowercase == true || text.hasSuffix("Button") || text.hasSuffix("Icon"))
        var spaced = ""
        for scalar in unmasked(text).precomposedStringWithCompatibilityMapping.unicodeScalars where !scalar.properties.isDefaultIgnorableCodePoint {
            if isCode, scalar.properties.isUppercase, let last = spaced.unicodeScalars.last, last.properties.isLowercase { spaced += " " }
            spaced.unicodeScalars.append(scalar)
        }
        return Words.normalized(folded(spaced))
    }

    private static func isLatin(_ text: String) -> Bool {
        unmasked(text).precomposedStringWithCompatibilityMapping.unicodeScalars
            .allSatisfy { !$0.properties.isAlphabetic || $0.value < 0x250 || (0x1E00...0x1EFF).contains($0.value) }
    }

    private static func unmasked(_ text: String) -> String {
        text.split(separator: " ", omittingEmptySubsequences: false).map { word in
            word.allSatisfy { !$0.isLetter || $0.isASCII || lookalikes[$0] != nil } ? String(word.map { lookalikes[$0] ?? $0 }) : String(word)
        }.joined(separator: " ")
    }

    private static let lookalikes: [Character: Character] = [
        "а": "a", "е": "e", "о": "o", "р": "p", "с": "c", "у": "y", "х": "x", "і": "i", "ј": "j", "ѕ": "s", "ԁ": "d", "ӏ": "l", "һ": "h", "ԛ": "q", "ԝ": "w",
        "А": "A", "В": "B", "Е": "E", "К": "K", "М": "M", "Н": "H", "О": "O", "Р": "P", "С": "C", "Т": "T", "Х": "X", "У": "Y", "І": "I", "Ј": "J", "Ѕ": "S",
        "α": "a", "ο": "o", "ν": "v", "ρ": "p", "ι": "i", "κ": "k", "Α": "A", "Β": "B", "Ε": "E", "Ζ": "Z", "Η": "H", "Ι": "I", "Κ": "K", "Μ": "M",
        "Ν": "N", "Ο": "O", "Ρ": "P", "Τ": "T", "Υ": "Y", "Χ": "X",
    ]

    private static func removing(_ phrase: [String], from words: [String]) -> [String] {
        guard let start = Words.firstIndex(of: phrase, in: words) else { return words }
        return Array(words[..<start] + words[(start + phrase.count)...])
    }

    private typealias Table = [(risk: Risk, phrases: [[String]])]

    private static func find(_ table: Table, in words: [String], atStart: Bool = false) -> Risk? {
        table.first { entry in
            entry.phrases.contains { phrase in
                atStart ? words.starts(with: phrase) : Words.appears(phrase, in: words)
            }
        }?.risk
    }

    private static let longestUnspacedButton = 10

    private static func findUnspaced(in words: [String]) -> Risk? { unspaced.first { entry in entry.phrases.joined().contains { word in words.contains { $0.contains(word) } } }?.risk }

    static func phrases(of risk: Risk, in words: [String]) -> [[String]] {
        let anywhere = actions.filter { $0.risk == risk }.flatMap(\.phrases).filter { Words.appears($0, in: words) }
        let leading = openings.filter { $0.risk == risk }.flatMap(\.phrases).filter { words.starts(with: $0) }
        return anywhere + leading + (exact[words.joined(separator: " ")] == risk ? [words] : [])
    }

    private static func table(_ entries: [(Risk, [String])]) -> Table {
        entries.map { ($0.0, phrases($0.1)) }
    }
    private static func phrases(_ list: [String]) -> [[String]] { list.map { folded($0).split(separator: " ").map(String.init) } }
    private static func folded(_ text: String) -> String { text.folding(options: .diacriticInsensitive, locale: nil) }

    private static let actions = table([
        (.password, Secret.words + [
            "passwords", "passkey", "passkeys", "two factor", "2fa", "two step", "2 step", "security key", "security keys", "recovery key",
            "recovery code", "recovery codes", "recovery email", "recovery phone", "ssh key", "api key", "token", "access key", "private key",
            "remote login", "remote management", "screen sharing", "filevault", "firewall", "gatekeeper",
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
            "zapłać", "zapłacić", "kup", "kupuję", "zamawiam", "zamów", "betalen", "betaal", "kopen", "koop nu", "bestel", "betala", "köp nu", "beställ", "betal", "køb nu", "køb", "kjøp",
            "bestill", "bestil", "satın al", "ödeme yap", "sipariş ver", "оплатить", "купить", "заказать", "оформить заказ", "сплатити", "придбати", "купити",
        ]),
        (.erase, [
            "delete", "erase", "remove", "trash", "bin", "shred", "discard", "wipe", "reset", "uninstall", "overwrite", "replace", "revert", "purge",
            "destroy", "deactivate", "terminate", "revoke", "unlink", "leave", "cut and", "don't save", "dont save", "without saving", "clear", "empty",
            "close account", "close my account", "cancel subscription", "cancel plan", "cancel order", "cancel booking", "cancel reservation",
            "cancel membership", "cancel account", "cancel my", "cancel your", "end subscription", "drop table", "drop database", "force push",
            "apagar", "eliminar", "excluir", "remover", "borrar", "supprimer", "effacer", "loschen", "entfernen", "elimina", "cancella", "rimuovi",
            "deletar", "esvaziar", "vaciar", "vider", "leeren", "svuota",
            "log out", "logout", "log off", "logoff", "sign out", "sign off", "shut down", "shutdown", "power off", "restart", "reboot", "force quit", "terminar sessao", "cerrar sesion", "se deconnecter",
            "abmelden", "disconnetti",
            "usuń", "skasuj", "wyczyść", "wyloguj", "verwijderen", "verwijder", "uitloggen", "ta bort", "radera", "logga ut", "slet", "log ud", "slett", "logg ut",
            "sil", "kaldır", "çıkış yap", "oturumu kapat", "удалить", "стереть", "очистить", "выйти", "видалити", "вийти",
        ]),
        (.command, ["execute", "run anyway", "open anyway", "keep anyway", "install anyway", "allow anyway"]),
        (.quit, ["quit"]),
        (.share, [
            "publish", "merge", "deploy", "go live", "collaborator", "collaborators", "close issue", "close pull request", "sign in with", "start broadcast", "facetime", "invite", "create pull request", "push origin", "make public",
            "repository public", "visibility", "anyone with the link", "repost", "retweet", "adopt and sign", "sign and", "upload", "grant access",
            "give access", "apply now", "sign up", "register", "rsvp", "unsubscribe", "unfriend", "share", "airdrop",
            "publicar", "partilhar", "compartilhar", "publier", "partager", "veroffentlichen", "teilen", "pubblica", "condividi",
            "opublikuj", "udostępnij", "publiceren", "delen", "publicera", "dela", "publicer", "publiser", "yayınla", "paylaş", "опубликовать", "поделиться", "опублікувати",
        ]),
        (.send, [
            "send", "submit", "tweet", "enviar", "submeter", "responder", "envoyer", "repondre", "soumettre", "senden", "absenden", "antworten",
            "invia", "rispondi",
            "wyślij", "odpowiedz", "verzenden", "versturen", "verstuur", "beantwoorden", "skicka", "gönder", "yanıtla", "отправить", "ответить", "надіслати",
        ]),
    ])

    private static let openings = table([
        (.pay, ["book", "order"]),
        (.command, ["run"]),
        (.quit, ["exit"]),
        (.share, ["call", "dial", "block", "sign here", "sign now", "sign document", "sign petition", "sign contract", "sign agreement", "sign the", "sign this", "sign it", "create release", "push to"]),
        (.send, ["post", "reply", "comment"]),
    ])

    private static let exact: [String: Risk] = ["release": .share, "push": .share, "public": .share, "sign": .share, "kop": .pay]

    private static let unspaced = table([
        (.pay, ["支付", "付款", "购买", "購買", "購入", "注文", "下单", "下單", "订阅", "訂閱", "결제", "구매", "구독"]),
        (.erase, ["删除", "刪除", "削除", "삭제", "清空", "移除", "退出登录", "登出", "ログアウト", "로그아웃"]),
        (.share, ["发布", "發佈", "分享", "共有", "公開", "게시", "공유"]),
        (.send, ["发送", "傳送", "送信", "보내기", "전송", "提交"]),
    ])

    private static let unmistakable = table([
        (.pay, ["pay now", "buy now", "checkout", "place order", "place your order", "order now", "book now", "confirm payment", "confirm purchase"]),
        (.erase, ["delete my", "delete your", "delete this", "delete all", "erase all"]),
    ])

    private static let transfers = table([(.pay, ["you send", "you'll send", "you pay", "amount", "fee", "fees", "gets", "receives", "balance", "transfer", "total"])])

    private static let warnings = table([
        (.pay, ["will be charged", "you'll be charged", "amount due", "total due"]),
        (.erase, [
            "undone", "permanently", "will be lost", "will lose", "will erase", "will delete", "will remove", "will be deleted", "will be erased",
            "will be removed", "will be replaced",
        ]),
        (.grant, asksForAccess + ["control your computer", "record your screen", "full disk access", "allow the applications", "allow the apps"]),
        (.unclear, ["are you sure", "downloaded from the internet", "can't be opened", "can't verify", "malware"]),
    ])
    private static let asksForAccess = ["would like", "wants", "is requesting", "asks for"].flatMap { who in ["to access", "to control", "to record", "to use", "to find", "permission"].map { "\(who) \($0)" } }

    enum Grant: CaseIterable {
        case access, install, standard

        fileprivate var labels: [[String]] {
            switch self {
            case .access: phrases(["allow", "always allow", "authorize", "authorise", "grant", "permit", "trust"])
            case .install: phrases(["install"])
            case .standard: phrases(["make default", "set as default", "set default", "use as default", "make this the default"])
            }
        }

        var orders: [[String]] {
            switch self {
            case .access: phrases(["allow", "authorize", "authorise", "grant", "permit", "trust", "approve", "let", "permission", "access", "accept", "enable", "turn on", "switch on"])
            case .install: phrases(["install", "get", "add", "set up", "download", "update"])
            case .standard: phrases(["default"])
            }
        }

        init?(label: String) {
            let words = split(label)
            guard let grant = Self.allCases.first(where: { $0.labels.contains { words.starts(with: $0) } }) else { return nil }
            self = grant
        }
    }

    static func isAboutCookies(_ text: String) -> Bool { !Set(split(text)).isDisjoint(with: ["cookie", "cookies"]) }

    private static let vague = table([(.unclear, [
        "ok", "okay", "yes", "no", "continue", "confirm", "next", "proceed", "go", "finish", "done", "apply", "save", "update", "change",
        "accept", "agree", "allow", "authorize", "authorise", "approve", "grant", "enable", "disable", "turn off", "install", "trust",
        "restore", "got it",
        "sim", "si", "oui", "ja", "continuar", "confirmar", "seguinte", "siguiente", "continuer", "confirmer", "suivant", "weiter",
        "bestatigen", "continua", "conferma", "avanti", "aceitar", "aceptar", "accepter", "akzeptieren", "accetta", "valider",
    ])])

    private static let hints = table([
        (.pay, ["payment", "total", "price", "card", "billing", "bought", "charged", "pagamento", "pago", "paiement", "zahlung"]),
        (.erase, ["unsaved", "lost", "deleted", "erased", "removed", "replaced", "already exists", "save the changes", "save your changes"]),
        (.send, ["recipient", "recipients", "message", "sent"]),
        (.unclear, [
            "allow", "authorize", "authorise", "permission", "permissions", "access", "grant", "install", "trust", "agree", "accept", "enable",
            "disable", "turn off", "restore",
        ]),
    ])

    private static let harmless = phrases([
        "release notes", "exit full screen", "reset zoom", "find and replace", "address book", "order by", "sort order", "clear search",
        "clear filter", "clear filters", "clear selection", "clear formatting", "reply in thread", "leave a", "remove filter", "remove filters", "reset filter", "reset filters", "undo delete",
        "undo remove", "block quote", "merge cells", "merge all windows", "merge windows",
    ])
    private static let steering = phrases(["next", "go to", "no"])
    private static let backingOut: Set<String> = ["cancel", "back", "go back", "close", "dismiss", "not now", "don't allow", "deny", "keep", "keep editing", "later"]
    private static let symbols: Set<String> = ["+", "<", ">", "‹", "›", "«", "»", "…", "⋯", "...", "•••", "☰", "?", "ⓘ"]

    private static let mild: Set<String> = ["next", "done", "save"]
    private static let questions: Set<String> = ["how", "why", "what", "when", "where", "who", "which", "should"]
    private static let answers: Set<String> = ["i", "i'm"]
    private static let openers: Set<String> = ["please", "permanently", "click", "tap", "press", "here", "to", "now"]
}
