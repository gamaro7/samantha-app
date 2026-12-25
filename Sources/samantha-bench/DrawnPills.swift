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
    guard let samantha = try Stage.store().profiles.first(where: { $0.name == "Samantha" }), let states = Diagrams.states(samantha) else { throw BenchError("Her states weren't drawn") }
    try states.write(to: folder.appending(path: "states.png"))
    try drawBanner(to: folder.appending(path: "samantha.gif"))
    let shown = ["setup-1": "characters", "settings-learned": "learned"], store = try Stage.store()
    try inEachLook { name, scheme, _ in
        for (title, image) in Pictures.windows(store, scheme) {
            if let kept = shown[title] { try save(image, to: folder.appending(path: "\(kept)-\(name).png")) }
        }
    }
}

func drawWebsitePictures(to folder: URL) async throws {
    let port = 8_767, work = FileManager.default.temporaryDirectory.appending(path: "samantha-picture-\(UUID().uuidString)", directoryHint: .isDirectory)
    let server = try await serveDocs(of: URL(filePath: FileManager.default.currentDirectoryPath), on: port)
    defer { end(server) }
    let website = try await ChromePhone(page: nil, address: "http://localhost:\(port)/index.html", folder: work)
    defer {
        website.stop()
        try? FileManager.default.removeItem(at: work)
    }
    try await website.when("document.querySelector('.away') && document.getElementById('hills')")
    _ = try await website.command("Emulation.setDefaultBackgroundColorOverride", ["color": ["r": 0, "g": 0, "b": 0, "a": 0]])
    _ = try await website.evaluate(
        "(() => { Object.defineProperty(still, 'matches', {value: true}); for (const e of [document.documentElement, document.body]) e.style.background = 'none'; document.body.style.visibility = 'hidden'; window.show = (selector, place) => { document.getElementById('shown')?.remove(); const copy = document.querySelector(selector).cloneNode(true); copy.id = 'shown'; copy.style.cssText = `position:fixed;margin:0;box-sizing:border-box;visibility:visible;z-index:99;${place}`; document.body.append(copy); return copy }; return {} })()"
    )
    func shoot(_ name: String, width: Double, height: Double, isDark: Bool = false) async throws {
        let clip: [String: Any] = ["x": 0, "y": 0, "width": width, "height": height, "scale": 1]
        try await website.picture(isDark: isDark, isWide: true, clip: clip).write(to: folder.appending(path: "\(name).png"))
    }
    _ = try await website.evaluate(
        "(() => { const face = show('.face', 'top:0;left:0;width:960px'), desk = face.querySelector('.desk'); desk.dataset.v = 'work'; desk.style.cssText = 'margin:0;width:960px;box-shadow:none'; for (const line of face.querySelectorAll('.strip, .her')) { line.querySelector('canvas').dataset.l = 'speaking'; line.querySelector('p').textContent = 'Two meetings, then dinner with Amy' } return {} })()"
    )
    try await shoot("face", width: 960, height: 600)
    for (diagram, name) in [("home", "own-ai-at-home"), ("sees", "how-she-sees"), ("works", "how-it-works")] {
        let size = try await website.evaluate(
            "(() => { const copy = show('.diagram:has([data-fill=\(diagram)])', 'top:0;left:0;width:1180px'); const flow = copy.querySelector('.flow'); flow.style.boxShadow = 'none'; tie(flow); return {height: copy.getBoundingClientRect().height} })()"
        )
        guard let height = size["height"] as? Double else { throw BenchError("The website has no diagram \(diagram)") }
        try await shoot(name, width: 1_180, height: height)
    }
    let scenes: [(String, Double, Double, String)] = [
        ("device", 640, 426, "show('.away', 'top:20px;left:20px;width:600px')"),
        ("places", 860, 480, "show('.places', 'top:0;left:0;width:860px;height:480px;zoom:1;box-shadow:none')"),
        (
            "menu-bar", 860, 480,
            "const bar = show('.barred', 'top:0;left:0;width:860px;height:480px;box-shadow:none'); bar.innerHTML = scene('problem|listening|thinking|acting|speaking|needs|paused|muted|problem'); bar.querySelector('.pill canvas').dataset.l = S.problem.f; bar.querySelector('.glyphs').style.cssText = 'width:680px;grid-template-columns:repeat(4,1fr)'"
        ),
    ]
    for (scene, width, height, script) in scenes {
        _ = try await website.evaluate("(() => { \(script); return {} })()")
        for (name, isDark) in [("light", false), ("dark", true)] { try await shoot("\(scene)-\(name)", width: width, height: height, isDark: isDark) }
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
