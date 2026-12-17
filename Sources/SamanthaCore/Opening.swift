import Foundation

/// What "open" would open. The gate judges this, and the same value is then opened, so both always mean the same thing.
public enum Opening: Equatable, Sendable {
    case app(String)
    case folder(URL)
    case document(URL)
    case website(URL)
    /// A file that could run something, or an app from outside the Applications folders.
    case program(URL)
    /// An address that makes an app do something, such as `shortcuts://run-shortcut`.
    case link(URL)

    /// Nil when there is nothing there to open.
    public init?(_ name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        if name.hasPrefix("/") || name.hasPrefix("~") {
            self.init(file: URL(filePath: (name as NSString).expandingTildeInPath))
        } else if name.lowercased().hasSuffix(".app"), !name.contains("/") {
            self = .app(String(name.dropLast(4)))
        } else if !name.contains("/"), Self.documents.contains((name as NSString).pathExtension.lowercased()) {
            // `invoice.zip` is the name of a file, although `.zip` websites exist.
            return nil
        } else if name.wholeMatch(of: /(localhost|([A-Za-z0-9\-]+\.)+[A-Za-z]{2,})(:\d+)?([\/?#]\S*)?/) != nil {
            guard let url = URL(string: (name.hasPrefix("localhost") ? "http://" : "https://") + name) else { return nil }
            self = .website(url)
        } else if name.prefixMatch(of: /[A-Za-z][A-Za-z0-9+.\-]*:/) != nil {
            guard let url = URL(string: name), let scheme = url.scheme?.lowercased() else { return nil }
            switch scheme {
            case "http", "https":
                guard url.host() != nil else { return nil }
                self = .website(url)
            case "file": self.init(file: url)
            default: self = .link(url)
            }
        } else {
            self = .app(name)
        }
    }

    /// What a name means on this Mac: an app that is there, one of the user's own folders, or a well-known site.
    /// Nil when it is none of them.
    public init?(_ name: String, apps: [String], home: URL) {
        guard let opening = Opening(name) else { return nil }
        guard case .app(let wanted) = opening else { self = opening; return }
        let folders = ["downloads", "documents", "desktop", "pictures", "movies", "music", "public", "library"], word = Words.normalized(wanted)
        if let app = NamedApp.match(wanted, in: apps) { self = .app(app) } else if word == ["home"] { self = .folder(home) } else if
            word.count == 1, folders.contains(word[0]) { self = .folder(home.appending(path: word[0].capitalized, directoryHint: .isDirectory)) } else if
            let site = Website.address(named: wanted) { self = .website(site) } else { return nil }
    }

    /// Anything that isn't known to be a document counts as a program. macOS runs a file without an ending in Terminal.
    private static let documents: Set<String> = [
        "pdf", "txt", "md", "rtf", "rtfd", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key", "csv", "tsv", "json", "xml",
        "yaml", "yml", "toml", "log", "png", "jpg", "jpeg", "heic", "gif", "tif", "tiff", "webp", "svg", "bmp", "psd", "sketch", "fig", "mp3", "m4a",
        "wav", "aac", "aiff", "flac", "mp4", "mov", "m4v", "mkv", "avi", "epub", "html", "htm", "css", "swift", "c", "h", "cpp", "rs", "go", "java",
        "ts", "tsx", "zip", "eml", "srt",
    ]

    public init?(file: URL) {
        var file = file.standardizedFileURL.resolvingSymlinksInPath()
        let facts: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .isAliasFileKey]
        guard var found = try? file.resourceValues(forKeys: facts) else { return nil }
        if found.isAliasFile == true {
            // It can be called `Report.pdf` and point to a script. What counts is what it points to.
            guard let real = (try? URL(resolvingAliasFileAt: file, options: [.withoutUI, .withoutMounting]))?.standardizedFileURL.resolvingSymlinksInPath(),
                let values = try? real.resourceValues(forKeys: facts), values.isAliasFile != true
            else { self = .program(file); return }
            (file, found) = (real, values)
        }
        let ending = file.pathExtension.lowercased()
        if ending == "app" {
            let places = ["/Applications/", "/System/Applications/", "/System/Library/CoreServices/", NSHomeDirectory() + "/Applications/"]
            self = places.contains { file.path.hasPrefix($0) } ? .app(file.deletingPathExtension().lastPathComponent) : .program(file)
        } else if Self.documents.contains(ending) {
            self = .document(file)
        } else {
            self = found.isDirectory == true && found.isPackage != true ? .folder(file) : .program(file)
        }
    }
}
