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

    public static func apart(_ one: Date, _ other: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.day, .hour, .minute], from: min(one, other), to: max(one, other))
        let named = [(parts.day, "day"), (parts.hour, "hour"), (parts.minute, "minute")].compactMap { count, unit in count.flatMap { $0 > 0 ? counted($0, unit) : nil } }
        return named.isEmpty ? "less than a minute" : named.joined(separator: " ")
    }

    public static func until(_ text: String, now: Date = .now, calendar: Calendar = .current) -> String? {
        guard let time = read(text, calendar) else { return nil }
        let isFarMidnight = time.date == calendar.startOfDay(for: time.date) && abs(time.date.timeIntervalSince(now)) > 86_400, isDay = !time.hasTime || isFarMidnight
        let start = calendar.dateInterval(of: isDay ? .day : .minute, for: now)?.start ?? now
        guard time.date != start else { return isDay ? "today" : "now" }
        let apart = isDay ? counted(abs(calendar.dateComponents([.day], from: start, to: time.date).day ?? 0), "day") : apart(start, time.date, calendar: calendar)
        return time.date > start ? "\(apart) from now" : "\(apart) ago"
    }

    private static func counted(_ count: Int, _ unit: String) -> String { "\(count) \(unit)\(count == 1 ? "" : "s")" }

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
