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
    for profile in store.profiles {
        for (state, picture) in Pictures.faces(profile) { try picture?.write(to: folder.appending(path: "face-\(profile.id)-\(state).png")) }
    }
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
func drawTouchIcon(to file: URL) throws {
    let side = 180.0
    let filled = ZStack {
        AppIconArt(pixels: side * 1.5 * 1_024 / 824)
        AppIconArt(pixels: side * 1_024 / 824)
    }
    .frame(width: side, height: side)
    .clipped()
    guard let png = Pictures.png(filled, scale: 1) else { throw BenchError("The icon wasn't drawn") }
    try png.write(to: file)
}

@MainActor
func drawReadmePictures(to folder: URL) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    guard let samantha = try Stage.store().profiles.first(where: { $0.name == "Samantha" }), let places = Pictures.places(samantha),
        let menuBar = Pictures.menuBarOnly(samantha)
    else {
        throw BenchError("The pictures weren't drawn")
    }
    try places.write(to: folder.appending(path: "places.png"))
    try menuBar.write(to: folder.appending(path: "menu-bar.png"))
    guard let states = Diagrams.states(), let flow = Diagrams.howItWorks(), let seeing = Diagrams.howSheSees() else { throw BenchError("The diagrams weren't drawn") }
    try states.write(to: folder.appending(path: "states.png"))
    try flow.write(to: folder.appending(path: "how-it-works.png"))
    try seeing.write(to: folder.appending(path: "how-she-sees.png"))
    try drawBanner(to: folder.appending(path: "samantha.gif"))
    let shown = ["setup-1": "characters", "settings-learned": "learned"], store = try Stage.store()
    try inEachLook { name, scheme, _ in
        for (title, image) in Pictures.windows(store, scheme) {
            if let kept = shown[title] { try save(image, to: folder.appending(path: "\(kept)-\(name).png")) }
        }
    }
}

func drawDevicePictures(to folder: URL) async throws {
    let port = 8_767, work = FileManager.default.temporaryDirectory.appending(path: "samantha-picture-\(UUID().uuidString)", directoryHint: .isDirectory)
    let server = try await serveDocs(of: URL(filePath: FileManager.default.currentDirectoryPath), on: port)
    defer { end(server) }
    let website = try await ChromePhone(page: nil, address: "http://localhost:\(port)/index.html", folder: work)
    defer {
        website.stop()
        try? FileManager.default.removeItem(at: work)
    }
    try await website.when("document.querySelector('.away') && document.getElementById('hills')")
    _ = try await website.evaluate("(() => { for (const each of document.querySelector('.hero .loupe').getAnimations({subtree: true})) { each.pause(); each.currentTime = 4000 } return {} })()")
    try await website.picture(isDark: false, isWide: true, clip: ["x": 0, "y": 0, "width": 1_280, "height": 672, "scale": 0.5]).write(to: folder.appending(path: "share.png"))
    _ = try await website.command("Emulation.setDefaultBackgroundColorOverride", ["color": ["r": 0, "g": 0, "b": 0, "a": 0]])
    _ = try await website.evaluate(
        "(() => { const face = document.querySelector('.face').cloneNode(true), desk = face.querySelector('.desk'); face.id = 'shown'; desk.dataset.v = 'work'; for (const line of face.querySelectorAll('.strip, .her')) { line.querySelector('canvas').dataset.l = 'speaking'; line.querySelector('p').textContent = 'Two meetings, then dinner with Amy' } for (const e of [document.documentElement, document.body]) e.style.background = 'none'; document.body.style.visibility = 'hidden'; face.style.cssText = 'position:fixed;top:0;left:0;width:960px;visibility:visible;z-index:99'; desk.style.cssText = 'margin:0;width:960px;box-shadow:none'; document.body.append(face); return {} })()"
    )
    try await website.picture(isDark: false, isWide: true, clip: ["x": 0, "y": 0, "width": 960, "height": 600, "scale": 1]).write(to: folder.appending(path: "face.png"))
    _ = try await website.evaluate("(() => { document.getElementById('shown').remove(); return {} })()")
    let place = "position:fixed;top:20px;left:20px;width:600px;box-sizing:border-box;visibility:visible"
    _ = try await website.evaluate(
        "(() => { const away = document.querySelector('.away'); document.body.append(away); away.style.cssText = '\(place)'; for (const e of [document.documentElement, document.body]) e.style.background = 'none'; document.body.style.visibility = 'hidden'; return {} })()"
    )
    for (name, isDark) in [("light", false), ("dark", true)] {
        let picture = try await website.picture(isDark: isDark, isWide: true, clip: ["x": 0, "y": 0, "width": 640, "height": 426, "scale": 1])
        try picture.write(to: folder.appending(path: "device-\(name).png"))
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
