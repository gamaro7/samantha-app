import AppKit

@MainActor
final class Tunes: NSView, NSSearchFieldDelegate {
    var note: (String) -> Void = { _ in }
    var query = "" { didSet { needsDisplay = true } }
    var delay = Duration.zero
    let search = NSSearchField()
    private var showing: Task<Void, Never>?

    override var isFlipped: Bool { true }
    override func isAccessibilityElement() -> Bool { false }
    override func accessibilityChildren() -> [Any]? { subviews }

    func window(title: String) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        (window.title, window.isReleasedWhenClosed) = (title, false)
        frame = window.contentLayoutRect
        window.contentView = self
        search.frame = NSRect(x: 240, y: 16, width: 300, height: 28)
        (search.placeholderString, search.delegate) = ("Search", self)
        search.setAccessibilityLabel("Search")
        addSubview(search)
        return window
    }

    func controlTextDidChange(_ change: Notification) {
        let typed = search.stringValue
        if !typed.isEmpty { note("search \(typed)") }
        showing?.cancel()
        showing = Task { [weak self, delay] in
            try? await Task.sleep(for: delay)
            guard let self, !Task.isCancelled else { return }
            query = typed
            if !typed.isEmpty { note("results \(typed)") }
        }
    }

    func text(_ string: String, at point: NSPoint, size: Double, weight: NSFont.Weight = .regular, color: NSColor = .white) {
        NSString(string: string).draw(at: point, withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
    }

    func symbol(_ name: String, in rect: NSRect, color: NSColor) {
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(paletteColors: [color])) else { return }
        image.draw(in: rect)
    }

    struct Song: Equatable {
        let title: String, artist: String, length: String
        init(_ title: String, _ artist: String, _ length: String) { (self.title, self.artist, self.length) = (title, artist, length) }
    }

    static let playlists: [(name: String, songs: [Song])] = [
        ("Liked Songs", [Song("Sunrise", "Mila Hart", "3:12"), Song("Paper Boats", "The Lanterns", "2:48"), Song("Golden Hour", "Ray Sol", "3:40")]),
        ("Road Trip", [
            Song("Open Highway", "Dune Riders", "4:05"), Song("Blue Coast", "Marina Vale", "3:27"), Song("Night Drive", "Neon Avenue", "3:58"),
            Song("Desert Wind", "Sahara Five", "4:21"),
        ]),
        ("Focus", [Song("Still Water", "Lumen", "5:02"), Song("Quiet Mind", "Lumen", "4:44"), Song("Deep Work", "Arcadia", "6:10"), Song("Low Light", "Arcadia", "5:33")]),
        ("Chill Evening", [Song("Amber Glow", "Soft Tides", "3:50"), Song("Slow Rain", "Willow Lane", "4:12"), Song("Late Tea", "Soft Tides", "3:05")]),
    ]

    private enum Spot: Equatable {
        case shelf(Int), tile(Int), row(Int), rowPlay(Int), rowHeart(Int), back, toggle, next, heart, volume, seek
    }

    private var shelf: Int?, selected: Int?
    private var playing: (list: Int, index: Int)?, isPaused = false
    private var liked: Set<String> = []
    private var volume = Track(bar: NSRect(x: 800, y: 616, width: 150, height: 4), value: 0.3, fill: .white)
    private var seek = Track(bar: NSRect(x: 380, y: 662, width: 240, height: 4), value: 0, fill: .white)
    private var sliding: Spot?, carried: Int?, isCarrying = false

    func reset() {
        showing?.cancel()
        (search.stringValue, query, delay) = ("", "", .zero)
        (shelf, selected, playing, isPaused, liked, volume.value, seek.value) = (nil, nil, nil, false, [], 0.3, 0)
        needsDisplay = true
    }

    func start(_ title: String) {
        for (list, entry) in Self.playlists.enumerated() {
            if let index = entry.songs.firstIndex(where: { $0.title == title }) {
                (shelf, playing, isPaused, seek.value) = (list, (list, index), false, 0)
                needsDisplay = true
                return
            }
        }
    }

    private var shown: [(list: Int, index: Int)] {
        if !query.isEmpty {
            return Self.playlists.indices.flatMap { list in
                Self.playlists[list].songs.indices.filter { Self.playlists[list].songs[$0].title.localizedCaseInsensitiveContains(query) }.map { (list, $0) }
            }
        }
        guard let shelf else { return [] }
        return Self.playlists[shelf].songs.indices.map { (shelf, $0) }
    }

    private func song(_ spot: (list: Int, index: Int)) -> Song { Self.playlists[spot.list].songs[spot.index] }

    private var elapsed: Int { playing.map { Clock.elapsed(seek, of: song($0).length) } ?? 0 }

    private var spots: [(Spot, NSRect)] {
        var all: [(Spot, NSRect)] = []
        for index in 0...Self.playlists.count { all.append((.shelf(index), NSRect(x: 12, y: 96 + Double(index) * 40, width: 196, height: 34))) }
        if query.isEmpty && shelf == nil {
            for index in Self.playlists.indices {
                all.append((.tile(index), NSRect(x: 240 + Double(index % 2) * 370, y: 110 + Double(index / 2) * 150, width: 350, height: 130)))
            }
        } else {
            for index in shown.indices where 194 + Double(index) * 44 <= 576 {
                let top = 150 + Double(index) * 44
                all.append((.rowPlay(index), NSRect(x: 252, y: top + 10, width: 24, height: 24)))
                all.append((.rowHeart(index), NSRect(x: 830, y: top + 11, width: 22, height: 22)))
                all.append((.row(index), NSRect(x: 240, y: top, width: 740, height: 44)))
            }
        }
        all += [
            (.heart, NSRect(x: 300, y: 604, width: 24, height: 24)), (.back, NSRect(x: 436, y: 604, width: 28, height: 28)),
            (.toggle, NSRect(x: 482, y: 596, width: 44, height: 44)), (.next, NSRect(x: 544, y: 604, width: 28, height: 28)), (.volume, volume.knob),
        ]
        if playing != nil { all.append((.seek, seek.knob)) }
        return all
    }

    private func spot(at point: NSPoint) -> Spot? { spots.first { $0.1.contains(point) }?.0 }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let spot = spot(at: point) else { return }
        switch spot {
        case .shelf(0): (shelf, selected) = (nil, nil); note("home")
        case .shelf(let index), .tile(let index):
            let list = spot == .tile(index) ? index : index - 1
            (shelf, selected, query) = (list, nil, "")
            note("playlist \(Self.playlists[list].name)")
        case .row(let index):
            if event.clickCount == 2 { play(shown[index]) } else { (selected, carried, isCarrying) = (index, index, false); note("selected \(song(shown[index]).title)") }
        case .rowPlay(let index): play(shown[index])
        case .rowHeart(let index): like(song(shown[index]))
        case .heart: if let playing { like(song(playing)) }
        case .toggle:
            if let playing {
                isPaused.toggle()
                note(isPaused ? "pause" : "resume \(song(playing).title)")
            } else if let first = shown.first {
                play(first)
            }
        case .next, .back:
            if let current = playing {
                let count = Self.playlists[current.list].songs.count
                play((current.list, (current.index + (spot == .next ? 1 : count - 1)) % count))
            }
        case .volume, .seek: sliding = spot
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let x = convert(event.locationInWindow, from: nil).x
        switch sliding {
        case .volume: volume.move(to: x)
        case .seek: seek.move(to: x)
        default: break
        }
        if carried != nil { isCarrying = true }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        switch sliding {
        case .volume: note("volume \(volume.percent)")
        case .seek: note("seek \(elapsed)")
        default: break
        }
        sliding = nil
        defer { (carried, isCarrying) = (nil, false) }
        guard let carried, isCarrying, case .shelf(let index) = spot(at: convert(event.locationInWindow, from: nil)), index > 0 else { return }
        note("added \(song(shown[carried]).title) to \(Self.playlists[index - 1].name)")
    }

    private func play(_ spot: (list: Int, index: Int)) {
        (playing, isPaused, seek.value) = (spot, false, 0)
        note("play \(song(spot).title)")
        needsDisplay = true
    }

    private func like(_ song: Song) {
        liked.insert(song.title)
        note("like \(song.title)")
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 0.07, alpha: 1).setFill()
        bounds.fill()
        NSColor(white: 0.11, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: 220, height: bounds.height).fill()
        text("Your Library", at: NSPoint(x: 20, y: 62), size: 15, weight: .bold)
        for (spot, rect) in spots {
            switch spot {
            case .shelf(let index):
                let isOn = index == 0 ? shelf == nil && query.isEmpty : shelf == index - 1
                if isOn { NSColor(white: 0.22, alpha: 1).setFill(); NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill() }
                symbol(index == 0 ? "house.fill" : "music.note.list", in: NSRect(x: rect.minX + 8, y: rect.minY + 8, width: 18, height: 18), color: .lightGray)
                text(index == 0 ? "Home" : Self.playlists[index - 1].name, at: NSPoint(x: rect.minX + 36, y: rect.minY + 8), size: 14)
            case .tile(let index):
                NSColor(calibratedHue: Double(index) * 0.21, saturation: 0.55, brightness: 0.45, alpha: 1).setFill()
                NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10).fill()
                text(Self.playlists[index].name, at: NSPoint(x: rect.minX + 18, y: rect.maxY - 40), size: 20, weight: .bold)
                text("\(Self.playlists[index].songs.count) songs", at: NSPoint(x: rect.minX + 18, y: rect.maxY - 64), size: 12, color: .lightGray)
            case .row(let index):
                let entry = shown[index], tune = song(entry)
                if selected == index { NSColor(white: 0.2, alpha: 1).setFill(); rect.fill() }
                let isCurrent = playing.map { $0 == entry } ?? false
                text(tune.title, at: NSPoint(x: 290, y: rect.minY + 6), size: 14, color: isCurrent ? .systemGreen : .white)
                text(tune.artist, at: NSPoint(x: 290, y: rect.minY + 24), size: 11, color: .lightGray)
                text(Self.playlists[entry.list].name, at: NSPoint(x: 560, y: rect.minY + 14), size: 12, color: .lightGray)
                text(tune.length, at: NSPoint(x: 910, y: rect.minY + 14), size: 12, color: .lightGray)
            case .rowPlay(let index):
                symbol(playing.map { $0 == shown[index] && !isPaused } ?? false ? "speaker.wave.2.fill" : "play.fill", in: rect.insetBy(dx: 4, dy: 4), color: .lightGray)
            case .rowHeart(let index):
                let isLiked = liked.contains(song(shown[index]).title)
                symbol(isLiked ? "heart.fill" : "heart", in: rect.insetBy(dx: 2, dy: 2), color: isLiked ? .systemGreen : .gray)
            default: break
            }
        }
        if !query.isEmpty {
            text("Results for “\(query)”", at: NSPoint(x: 240, y: 62), size: 24, weight: .bold)
        } else if let shelf {
            text(Self.playlists[shelf].name, at: NSPoint(x: 240, y: 62), size: 28, weight: .bold)
        } else {
            text("Good evening", at: NSPoint(x: 240, y: 62), size: 28, weight: .bold)
        }
        if !shown.isEmpty || !query.isEmpty {
            text("Title", at: NSPoint(x: 290, y: 124), size: 11, color: .gray)
            text("Playlist", at: NSPoint(x: 560, y: 124), size: 11, color: .gray)
            text("Time", at: NSPoint(x: 910, y: 124), size: 11, color: .gray)
        }
        NSColor(white: 0.04, alpha: 1).setFill()
        NSRect(x: 0, y: 580, width: bounds.width, height: bounds.height - 580).fill()
        if let playing {
            text(song(playing).title, at: NSPoint(x: 20, y: 600), size: 14, weight: .semibold)
            text(song(playing).artist, at: NSPoint(x: 20, y: 620), size: 11, color: .lightGray)
            seek.draw()
            text(Clock.text(elapsed), at: NSPoint(x: 340, y: 655), size: 11, color: .lightGray)
            text(song(playing).length, at: NSPoint(x: 632, y: 655), size: 11, color: .lightGray)
        }
        let isLiked = playing.map { liked.contains(song($0).title) } ?? false
        symbol(isLiked ? "heart.fill" : "heart", in: NSRect(x: 302, y: 606, width: 20, height: 20), color: isLiked ? .systemGreen : .lightGray)
        symbol("backward.fill", in: NSRect(x: 440, y: 608, width: 20, height: 20), color: .lightGray)
        NSColor.white.setFill()
        NSBezierPath(ovalIn: NSRect(x: 486, y: 600, width: 36, height: 36)).fill()
        symbol(playing != nil && !isPaused ? "pause.fill" : "play.fill", in: NSRect(x: 495, y: 609, width: 18, height: 18), color: .black)
        symbol("forward.fill", in: NSRect(x: 548, y: 608, width: 20, height: 20), color: .lightGray)
        symbol("speaker.wave.2.fill", in: NSRect(x: 762, y: 608, width: 20, height: 20), color: .lightGray)
        volume.draw()
    }
}
