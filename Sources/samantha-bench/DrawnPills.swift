import AppKit
import ImageIO
import SamanthaApp
import SwiftUI

@MainActor
private func inEachLook(_ draw: (_ name: String, _ scheme: ColorScheme, _ look: NSAppearance.Name) throws -> Void) throws {
    for (name, scheme, look) in [("light", .light, .aqua), ("dark", .dark, .darkAqua)] as [(String, ColorScheme, NSAppearance.Name)] {
        NSApplication.shared.appearance = NSAppearance(named: look)
        try draw(name, scheme, look)
    }
}

@MainActor
private func save(_ image: NSImage?, to file: URL) throws {
    guard let picture = image?.tiffRepresentation.flatMap(NSBitmapImageRep.init)?.representation(using: .png, properties: [:]) else {
        throw BenchError("Nothing was drawn")
    }
    try picture.write(to: file)
}

@MainActor
func drawPictures(to folder: URL) throws {
    let store = try Stage.store()
    try inEachLook { name, scheme, look in
        for profile in store.profiles {
            var pills: NSImage?
            NSAppearance(named: look)!.performAsCurrentDrawingAppearance { pills = Pictures.pills(profile, scheme) }
            try save(pills, to: folder.appending(path: "pill-\(profile.id)-\(name).png"))
            try save(Pictures.marks(profile, scheme), to: folder.appending(path: "marks-\(profile.id)-\(name).png"))
        }
        for (title, image) in Pictures.windows(store, scheme) { try save(image, to: folder.appending(path: "\(title)-\(name).png")) }
    }
}

@MainActor
func drawIcon(to folder: URL) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for points in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            guard let png = Pictures.png(AppIconArt(pixels: Double(points * scale)), scale: 1) else { throw BenchError("The icon wasn't drawn") }
            try png.write(to: folder.appending(path: "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
        }
    }
}

@MainActor
func drawReadmePictures(to folder: URL) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    guard let samantha = try Stage.store().profiles.first(where: { $0.name == "Samantha" }), let showcase = Pictures.showcase(samantha),
        let places = Pictures.places(samantha), let menuBar = Pictures.menuBarOnly(samantha)
    else {
        throw BenchError("The pictures weren't drawn")
    }
    try showcase.write(to: folder.appending(path: "asks-before-sending.png"))
    try places.write(to: folder.appending(path: "places.png"))
    try menuBar.write(to: folder.appending(path: "menu-bar.png"))
    guard let states = Diagrams.states(), let flow = Diagrams.howItWorks() else { throw BenchError("The diagrams weren't drawn") }
    try states.write(to: folder.appending(path: "states.png"))
    try flow.write(to: folder.appending(path: "how-it-works.png"))
    try drawBanner(to: folder.appending(path: "samantha.gif"))
    let shown = ["setup-1": "characters", "settings-learned": "learned"], store = try Stage.store()
    try inEachLook { name, scheme, _ in
        for (title, image) in Pictures.windows(store, scheme) {
            if let kept = shown[title] { try save(image, to: folder.appending(path: "\(kept)-\(name).png")) }
        }
    }
}

private struct Banner: View {
    static let size = CGSize(width: 1_280, height: 720)
    let seconds: Double

    var body: some View {
        Canvas { context, size in
            let area = CGRect(origin: .zero, size: size)
            context.fill(Path(area), with: .color(Her.film))
            let width = size.width * 0.096, scale = width / 185
            let look = Ribbon.Look(thin: 1.2 * scale, thick: 4 * scale, glow: scale)
            Ribbon.draw(in: context, at: seconds, in: area.insetBy(dx: (size.width - width) / 2 - Ribbon.reach(look), dy: 0), look: look, ink: Her.cream, ground: Her.film)
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    static let frames = 24
}

@MainActor
private func drawBanner(to file: URL) throws {
    guard let gif = CGImageDestinationCreateWithURL(file as CFURL, "com.compuserve.gif" as CFString, Banner.frames, nil) else {
        throw BenchError("The animation wasn't started")
    }
    CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    let delay = Ribbon.turn / Double(Banner.frames)
    for frame in 0..<Banner.frames {
        let renderer = ImageRenderer(content: Banner(seconds: Double(frame) * delay))
        renderer.scale = 1
        guard let image = renderer.cgImage else { throw BenchError("A frame wasn't drawn") }
        CGImageDestinationAddImage(gif, image, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay, kCGImagePropertyGIFUnclampedDelayTime: delay]] as CFDictionary)
    }
    guard CGImageDestinationFinalize(gif) else { throw BenchError("The animation wasn't written") }
}
