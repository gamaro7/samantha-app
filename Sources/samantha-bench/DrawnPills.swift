import AppKit
import SamanthaApp
import SwiftUI

@MainActor
func drawPictures(to folder: URL) throws {
    for profile in try Stage.store().profiles {
        for (name, scheme, look) in [("light", .light, .aqua), ("dark", .dark, .darkAqua)] as [(String, ColorScheme, NSAppearance.Name)] {
            NSApplication.shared.appearance = NSAppearance(named: look)
            var picture: Data?
            NSAppearance(named: look)!.performAsCurrentDrawingAppearance {
                picture = Pictures.pills(profile, scheme)?.tiffRepresentation.flatMap(NSBitmapImageRep.init)?.representation(using: .png, properties: [:])
            }
            guard let picture else { throw BenchError("Nothing was drawn") }
            try picture.write(to: folder.appending(path: "pill-\(profile.id)-\(name).png"))
        }
    }
}
