import Foundation
import os

public enum Samantha {
    public static let identifier = "app.samantha.mac"
    public static let setupWindow = "Set up Samantha"
    public static var folder: URL { URL.applicationSupportDirectory.appending(path: "Samantha", directoryHint: .isDirectory) }
}

extension Logger {
    public static func samantha(_ category: String) -> Logger {
        Logger(subsystem: Samantha.identifier, category: category)
    }
}
