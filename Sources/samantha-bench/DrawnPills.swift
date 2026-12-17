import AppKit
import SamanthaApp
import SwiftUI

@MainActor
func drawPictures(to folder: URL) throws {
    let store = try Stage.store()
    for (name, scheme, look) in [("light", .light, .aqua), ("dark", .dark, .darkAqua)] as [(String, ColorScheme, NSAppearance.Name)] {
        NSApplication.shared.appearance = NSAppearance(named: look)
        func save(_ image: NSImage?, _ title: String) throws {
            guard let picture = image?.tiffRepresentation.flatMap(NSBitmapImageRep.init)?.representation(using: .png, properties: [:]) else {
                throw BenchError("Nothing was drawn")
            }
            try picture.write(to: folder.appending(path: "\(title)-\(name).png"))
        }
        for profile in store.profiles {
            var pills: NSImage?
            NSAppearance(named: look)!.performAsCurrentDrawingAppearance { pills = Pictures.pills(profile, scheme) }
            try save(pills, "pill-\(profile.id)")
            try save(Pictures.marks(profile, scheme), "marks-\(profile.id)")
        }
        for (title, image) in Pictures.windows(store, scheme) { try save(image, title) }
    }
}
