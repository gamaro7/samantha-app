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

@MainActor
func drawIcon(to folder: URL) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for points in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            guard let png = AppIconArt.png(pixels: points * scale) else { throw BenchError("The icon wasn't drawn") }
            try png.write(to: folder.appending(path: "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
        }
    }
}

@MainActor
func drawReadmePictures(to folder: URL) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    guard let samantha = try Stage.store().profiles.first(where: { $0.name == "Samantha" }), let showcase = Pictures.showcase(samantha),
        let icon = AppIconArt.png(pixels: 256)
    else { throw BenchError("The pictures weren't drawn") }
    try showcase.write(to: folder.appending(path: "showcase.png"))
    try icon.write(to: folder.appending(path: "icon.png"))
}

@MainActor
func drawIconPoses(to folder: URL, turns: [Double], tilts: [Double]) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for tilt in tilts {
        for turn in turns {
            guard let png = AppIconArt.png(pixels: 256, pose: Loop.Pose(turn: turn, tilt: tilt)) else { throw BenchError("The icon wasn't drawn") }
            try png.write(to: folder.appending(path: String(format: "pose-tilt%.2f-turn%.2f.png", tilt, turn)))
        }
    }
}
