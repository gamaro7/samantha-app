import os

extension Logger {
    public static func samantha(_ category: String) -> Logger {
        Logger(subsystem: "app.samantha.mac", category: category)
    }
}
