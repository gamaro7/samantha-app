import Foundation

public enum LocalTime {
    public static func span(from: String, to: String, calendar: Calendar = .current) -> Range<Date>? {
        guard let start = read(from, calendar), let end = read(to, calendar) else { return nil }
        let until = end.hasTime ? end.date.addingTimeInterval(60) : calendar.date(byAdding: .day, value: 1, to: end.date)
        guard let until, start.date < until else { return nil }
        return start.date..<until
    }

    public static func now(_ date: Date = .now, calendar: Calendar = .current) -> String { written(date, "EEEE yyyy-MM-dd HH:mm", calendar) }

    public static func short(_ date: Date, calendar: Calendar = .current) -> String { written(date, "yyyy-MM-dd HH:mm", calendar) }

    private static func read(_ text: String, _ calendar: Calendar) -> (date: Date, hasTime: Bool)? {
        guard let match = text.wholeMatch(of: #/(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2}))?/#),
            let year = Int(match.1), let month = Int(match.2), let day = Int(match.3)
        else { return nil }
        let hour = match.4.flatMap { Int($0) } ?? 0, minute = match.5.flatMap { Int($0) } ?? 0
        let parts = DateComponents(calendar: calendar, timeZone: calendar.timeZone, year: year, month: month, day: day, hour: hour, minute: minute)
        guard hour < 24, minute < 60, parts.isValidDate, let date = calendar.date(from: parts) else { return nil }
        return (date, match.4 != nil)
    }

    private static func written(_ date: Date, _ format: String, _ calendar: Calendar) -> String {
        let formatter = DateFormatter()
        (formatter.locale, formatter.calendar, formatter.timeZone, formatter.dateFormat) = (Locale(identifier: "en_US_POSIX"), calendar, calendar.timeZone, format)
        return formatter.string(from: date)
    }
}
