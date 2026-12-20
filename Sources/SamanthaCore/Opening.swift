import Foundation

public enum Opening: Equatable, Sendable {
    case app(String)
    case folder(URL)
    case document(URL)
    case website(URL)
    case program(URL)
    case link(URL)

    public init?(_ name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        if name.hasPrefix("/") || name.hasPrefix("~") {
            self.init(file: URL(filePath: (name as NSString).expandingTildeInPath))
        } else if name.lowercased().hasSuffix(".app"), !name.contains("/") {
            self = .app(String(name.dropLast(4)))
        } else if !name.contains("/"), Self.documents.contains((name as NSString).pathExtension.lowercased()) {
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

    public init?(_ name: String, apps: [String], home: URL) {
        guard let opening = Opening(name) else { return nil }
        guard case .app(let wanted) = opening else { self = opening; return }
        let folders = ["downloads", "documents", "desktop", "pictures", "movies", "music", "public", "library"], word = Words.normalized(wanted)
        if let app = NamedApp.match(wanted, in: apps) { self = .app(app) } else if word == ["home"] { self = .folder(home) } else if
            word.count == 1, folders.contains(word[0]) { self = .folder(home.appending(path: word[0].capitalized, directoryHint: .isDirectory)) } else if
            let site = Website.address(named: wanted), !Website.isApp(named: wanted) { self = .website(site) } else { return nil }
    }

    public static func website(insteadOf name: String) -> URL? { Website.isApp(named: name) ? Website.address(named: name) : nil }

    private static let documents: Set<String> = [
        "pdf", "txt", "md", "rtf", "rtfd", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key", "csv", "tsv", "json", "xml",
        "yaml", "yml", "toml", "log", "png", "jpg", "jpeg", "heic", "gif", "tif", "tiff", "webp", "svg", "bmp", "psd", "sketch", "fig", "mp3", "m4a",
        "wav", "aac", "aiff", "flac", "mp4", "mov", "m4v", "mkv", "avi", "epub", "html", "htm", "css", "swift", "c", "h", "cpp", "rs", "go", "java",
        "ts", "tsx", "zip", "eml", "srt",
    ]

    public init(file: URL) {
        var file = file.standardizedFileURL.resolvingSymlinksInPath()
        let facts: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .isAliasFileKey]
        guard var found = try? file.resourceValues(forKeys: facts) else { self = .program(file); return }
        if found.isAliasFile == true {
            guard let real = (try? URL(resolvingAliasFileAt: file, options: [.withoutUI, .withoutMounting]))?.standardizedFileURL.resolvingSymlinksInPath(),
                let values = try? real.resourceValues(forKeys: facts), values.isAliasFile != true
            else { self = .program(file); return }
            (file, found) = (real, values)
        }
        let ending = file.pathExtension.lowercased()
        if ending == "app" {
            let isApp = file.path == Self.finder.path || Self.appPlaces.contains { file.path.hasPrefix($0) }
            self = isApp ? .app(file.deletingPathExtension().lastPathComponent) : .program(file)
        } else if Self.documents.contains(ending) {
            self = .document(file)
        } else {
            self = found.isDirectory == true && found.isPackage != true ? .folder(file) : .program(file)
        }
    }

    package static let finder = URL(filePath: "/System/Library/CoreServices/Finder.app")
    package static let appFolders = ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications", "/System/Cryptexes/App/System/Applications"]
        .map { URL(filePath: $0, directoryHint: .isDirectory) }
    private static let appPlaces = appFolders.map { $0.resolvingSymlinksInPath().path + "/" }
}
