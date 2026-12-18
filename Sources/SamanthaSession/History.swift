import Foundation

public struct Moment: Codable, Equatable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case you, her, did, failed, question }

    public var id = UUID()
    public let at: Date
    public let kind: Kind
    public let text: String
    public var detail: String?

    public init(_ kind: Kind, _ text: String, detail: String? = nil, at: Date = .now) {
        (self.kind, self.text, self.detail, self.at) = (kind, text, detail, at)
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
    private let encoder = JSONEncoder(), decoder = JSONDecoder()

    public init(folder: URL, calendar: Calendar = .current) {
        (self.folder, self.calendar) = (folder, calendar)
        (encoder.dateEncodingStrategy, decoder.dateDecodingStrategy) = (.iso8601, .iso8601)
    }

    public func add(_ moment: Moment) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let file = self.file(for: moment.at), path = file.path(percentEncoded: false)
        if !manager.fileExists(atPath: path) { manager.createFile(atPath: path, contents: nil, attributes: [.posixPermissions: 0o600]) }
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: encoder.encode(moment) + Data("\n".utf8))
    }

    public func days(matching search: String = "", limit: Int = .max) -> [Day] {
        let words = search.lowercased().split(separator: " ")
        var found: [Day] = []
        for (file, date) in files() where found.count < limit {
            let moments = read(file).filter { moment in
                let text = "\(moment.text) \(moment.detail ?? "")".lowercased()
                return words.allSatisfy { text.contains($0) }
            }
            if !moments.isEmpty { found.append(Day(date: date, moments: moments)) }
        }
        return found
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
        return data.split(separator: UInt8(ascii: "\n")).compactMap { try? decoder.decode(Moment.self, from: Data($0)) }.reversed()
    }
}
