import Foundation

struct SearchTarget {
    enum Start {
        case box(query: String, submits: Bool)
        case link(String)
        case address(String)
    }

    let app: String, name: String, start: Start, home: String?, isKeptOut: Bool

    init(_ app: String, _ name: String, _ start: Start, home: String? = nil, keptOut: Bool = false) {
        (self.app, self.name, self.start, self.home, isKeptOut) = (app, name, start, home, keptOut)
    }

    static let browsers = ["Google Chrome", "Brave Browser", "Firefox", "Safari"]
    var isPage: Bool { Self.browsers.contains(app) }

    static let unseen = [
        SearchTarget("Font Book", "fonts", .box(query: "Helvetica", submits: false), keptOut: true),
        SearchTarget("Activity Monitor", "processes", .box(query: "kernel", submits: false), keptOut: true),
        SearchTarget("Weather", "cities", .box(query: "Tokyo", submits: false), keptOut: true),
        SearchTarget("Stocks", "companies", .box(query: "Toyota", submits: false), keptOut: true),
        SearchTarget("Google Chrome", "BBC", .address("https://www.bbc.co.uk/search?q=whale"), keptOut: true),
        SearchTarget("Google Chrome", "Open Library", .address("https://openlibrary.org/search?q=ocean"), keptOut: true),
        SearchTarget("Brave Browser", "arXiv", .address("https://arxiv.org/search/?query=whale&searchtype=all"), keptOut: true),
        SearchTarget("Firefox", "German Wikipedia", .address("https://de.wikipedia.org/w/index.php?search=Blauwal&ns0=1&fulltext=1"), keptOut: true),
        SearchTarget("Safari", "Python docs, built on the page", .address("https://docs.python.org/3/search.html?q=async"), keptOut: true),
        SearchTarget("Safari", "crates.io", .address("https://crates.io/search?q=parser"), keptOut: true),
        SearchTarget("Music", "songs", .box(query: "jazz", submits: true), keptOut: true),
        SearchTarget("Shortcuts", "shortcuts", .box(query: "photo", submits: false), keptOut: true),
        SearchTarget("Google Chrome", "PyPI", .address("https://pypi.org/search/?q=parser"), keptOut: true),
        SearchTarget("Google Chrome", "Rust docs, built on the page", .address("https://doc.rust-lang.org/std/?search=vector"), keptOut: true),
        SearchTarget("Brave Browser", "Lobsters", .address("https://lobste.rs/search?q=compiler&what=stories&order=newest"), keptOut: true),
        SearchTarget("Firefox", "PubMed", .address("https://pubmed.ncbi.nlm.nih.gov/?term=whale"), keptOut: true),
    ]

    static let all = [
        SearchTarget("System Settings", "settings", .box(query: "wallpaper", submits: false)),
        SearchTarget("Dictionary", "words", .box(query: "ocean", submits: false)),
        SearchTarget("App Store", "apps", .box(query: "chess", submits: true)),
        SearchTarget("Maps", "places", .box(query: "Eiffel Tower", submits: true)),
        SearchTarget("Podcasts", "shows", .link("podcasts://podcasts.apple.com/search?term=history"), keptOut: true),
        SearchTarget("Finder", "a folder", .link("/System/Applications"), home: "/System/Library"),
        SearchTarget("Google Chrome", "Wikipedia", .link("https://en.wikipedia.org/w/index.php?search=blue+whale&ns0=1&fulltext=1")),
        SearchTarget("Google Chrome", "GitHub", .link("https://github.com/search?q=swift+parser&type=repositories")),
        SearchTarget("Google Chrome", "Google Maps", .link("https://www.google.com/maps/search/museums+in+Paris")),
        SearchTarget("Google Chrome", "Hacker News, as you type", .box(query: "compiler", submits: false), home: "https://hn.algolia.com/"),
        SearchTarget("Brave Browser", "YouTube", .link("https://www.youtube.com/results?search_query=blender+open+movie")),
        SearchTarget("Brave Browser", "Stack Overflow", .link("https://stackoverflow.com/questions/tagged/swift"), keptOut: true),
        SearchTarget("Firefox", "npm", .link("https://www.npmjs.com/search?q=parser"), keptOut: true),
        SearchTarget("Safari", "Apple", .link("https://www.apple.com/us/search/keyboard?src=globalnav"), keptOut: true),
        SearchTarget("Safari", "MDN", .link("https://developer.mozilla.org/en-US/search?q=fetch")),
    ]
}
