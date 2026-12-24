import Foundation
import SamanthaCore

public struct Moment: Codable, Equatable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case you, overheard, reply = "her", did, failed, question }

    public var id = UUID()
    public let at: Date
    public let kind: Kind
    public let text: String
    public var detail: String?
    public var by: String?

    public init(_ kind: Kind, _ text: String, detail: String? = nil, by: String? = nil, at: Date = .now) {
        let isSaid = [.you, .overheard, .reply, .question].contains(kind)
        (self.kind, self.text, self.by, self.at) = (kind, Secret.kept(text, isSaid: isSaid), by, at)
        self.detail = detail.map { Secret.kept($0, isSaid: false) }
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            try values.decode(Kind.self, forKey: .kind), try values.decode(String.self, forKey: .text), detail: try values.decodeIfPresent(String.self, forKey: .detail),
            by: try values.decodeIfPresent(String.self, forKey: .by), at: try values.decode(Date.self, forKey: .at))
        id = try values.decode(UUID.self, forKey: .id)
    }
}

public actor History {
    public struct Day: Equatable, Identifiable, Sendable {
        public let date: Date
        public let moments: [Moment]
        public var id: Date { date }
        public init(date: Date, moments: [Moment]) { (self.date, self.moments) = (date, moments) }
    }

    private let folder: URL
    private let calendar: Calendar

    public init(folder: URL, calendar: Calendar = .current) { (self.folder, self.calendar) = (folder, calendar) }

    public func add(_ moment: Moment) throws {
        let manager = FileManager.default
        try OwnFile.makeFolder(folder)
        let file = self.file(for: moment.at), path = file.path(percentEncoded: false)
        if !manager.fileExists(atPath: path) { manager.createFile(atPath: path, contents: nil, attributes: [.posixPermissions: OwnFile.fileMode]) }
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: OwnFile.encoder.encode(moment) + Data("\n".utf8))
    }

    public func days(matching search: String = "", limit: Int = .max) -> [Day] {
        let isFound = Self.matcher(search)
        var found: [Day] = []
        for (file, date) in files() where found.count < limit {
            let moments = read(file).reversed().filter(isFound)
            if !moments.isEmpty { found.append(Day(date: date, moments: moments)) }
        }
        return found
    }

    public func moments(in span: Range<Date>, matching search: String = "") -> [Moment] {
        let isFound = Self.matcher(search)
        return files().reversed()
            .filter { _, date in date < span.upperBound && calendar.date(byAdding: .day, value: 1, to: date).map { $0 > span.lowerBound } != false }
            .flatMap { file, _ in read(file).filter { span.contains($0.at) && isFound($0) } }
            .sorted { $0.at < $1.at }
    }

    public func last(_ kind: Moment.Kind, before time: Date) -> Date? {
        for (file, date) in files() where date < time {
            if let moment = read(file).last(where: { $0.kind == kind && $0.at < time }) { return moment.at }
        }
        return nil
    }

    private static func matcher(_ search: String) -> (Moment) -> Bool {
        let words = fold(search).split(whereSeparator: \.isWhitespace)
        return { moment in
            let text = fold("\(moment.text) \(moment.detail ?? "") \(moment.by ?? "")")
            return words.allSatisfy { text.contains($0) }
        }
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacing("\u{2019}", with: "'")
    }

    public struct Trouble: Equatable, Identifiable, Sendable {
        public let at: Date
        public let said: String
        public let step: String
        public let problem: String
        public var id: Date { at }

        public init(at: Date, said: String, step: String, problem: String) { (self.at, self.said, self.step, self.problem) = (at, said, step, problem) }
    }

    public func troubles(in span: Range<Date>, limit: Int = 20) -> [Trouble] {
        var said = "", found: [Trouble] = []
        for moment in moments(in: span) {
            switch moment.kind {
            case .you: said = moment.text
            case .failed where !said.isEmpty: found.append(Trouble(at: moment.at, said: said, step: moment.text, problem: moment.detail ?? ""))
            default: break
            }
        }
        return Array(found.suffix(limit).reversed())
    }

    public func keep(days: Int, now: Date = .now) {
        guard let oldest = calendar.date(byAdding: .day, value: 1 - days, to: calendar.startOfDay(for: now)) else { return }
        for (file, date) in files() where date < oldest { try? FileManager.default.removeItem(at: file) }
    }

    public func clear() throws {
        if FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) { try FileManager.default.removeItem(at: folder) }
    }

    private func file(for date: Date) -> URL {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return folder.appending(path: String(format: "%04d-%02d-%02d.jsonl", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0))
    }

    private func files() -> [(URL, Date)] {
        let names = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return names.compactMap { file -> (URL, Date)? in
            let parts = file.deletingPathExtension().lastPathComponent.split(separator: "-").compactMap { Int($0) }
            guard file.pathExtension == "jsonl", parts.count == 3,
                let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
            else { return nil }
            return (file, date)
        }
        .sorted { $0.1 > $1.1 }
    }

    private func read(_ file: URL) -> [Moment] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return data.split(separator: UInt8(ascii: "\n")).compactMap { try? OwnFile.decoder.decode(Moment.self, from: Data($0)) }
    }
}
