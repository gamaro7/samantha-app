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
            guard let png = AppIconArt.png(pixels: points * scale) else { throw BenchError("The icon wasn't drawn") }
            try png.write(to: folder.appending(path: "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
        }
    }
}

@MainActor
func drawReadmePictures(to folder: URL) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    guard let samantha = try Stage.store().profiles.first(where: { $0.name == "Samantha" }), let showcase = Pictures.showcase(samantha) else {
        throw BenchError("The pictures weren't drawn")
    }
    try showcase.write(to: folder.appending(path: "asks-before-sending.png"))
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
            context.fill(Path(area), with: .color(Her.ember))
            let phase = seconds / Self.period * 2 * .pi
            let pose = Loop.Pose(turn: phase - 0.35 * sin(2 * phase), tilt: 0.36)
            let loop = CGRect(x: area.midX - 90, y: area.midY - 34, width: 180, height: 68)
            Loop.draw(in: context, pose, area: loop, width: 6.5, gap: 3.5, count: 360, colors: (Her.line, Her.fadedLine))
        }
        .foregroundStyle(Her.line)
        .frame(width: Self.size.width, height: Self.size.height)
    }

    static let period = 2.4
    static let frames = 48
}

@MainActor
private func drawBanner(to file: URL) throws {
    guard let gif = CGImageDestinationCreateWithURL(file as CFURL, "com.compuserve.gif" as CFString, Banner.frames, nil) else {
        throw BenchError("The animation wasn't started")
    }
    CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    let delay = Banner.period / Double(Banner.frames)
    for frame in 0..<Banner.frames {
        let renderer = ImageRenderer(content: Banner(seconds: Double(frame) * delay))
        renderer.scale = 1
        guard let image = renderer.cgImage else { throw BenchError("A frame wasn't drawn") }
        CGImageDestinationAddImage(gif, image, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay, kCGImagePropertyGIFUnclampedDelayTime: delay]] as CFDictionary)
    }
    guard CGImageDestinationFinalize(gif) else { throw BenchError("The animation wasn't written") }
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
