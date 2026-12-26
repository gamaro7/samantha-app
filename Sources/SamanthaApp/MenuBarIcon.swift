import AppKit
import SamanthaCore

package enum MenuBarIcon {
    package struct Look: Equatable, Sendable {
        package var form: Band.Form?
        package var isFilled = false
        package var count: Double?
        package var hasDot = false
        package var hasPhone = false

        package init(_ form: Band.Form?, isFilled: Bool = false, count: Double? = nil, hasDot: Bool = false, hasPhone: Bool = false) {
            (self.form, self.isFilled, self.count, self.hasDot, self.hasPhone) = (form, isFilled, count, hasDot, hasPhone)
        }

        init(_ pill: Pill?, isAwake: Bool, isMuted: Bool, hasPhone: Bool = false, updated: Double? = nil, at date: Date) {
            let pill = pill?.leavesIconAlone == true ? nil : pill
            form = pill?.form ?? (isMuted ? .muted : nil)
            isFilled = isAwake && !isMuted
            hasDot = pill.map { $0.question?.needsHand ?? ($0.mustShow && !$0.isTyping && !$0.isNews) } ?? false
            count = pill.flatMap { $0.question == nil ? $0.fraction : $0.timeLeft(at: date) } ?? (hasDot ? nil : updated)
            self.hasPhone = hasPhone
        }

        package var moves: Bool { form != nil && form != .muted }
    }

    package static let size = CGSize(width: 28, height: 22)
    @MainActor static let room = NSImage(size: size)
    static let tile = CGRect(x: 2, y: 2, width: 24, height: 18)
    static let corner = 5.0
    static let ribbon = Ribbon.Look(thin: 1.1, thick: 1.3, floor: 0.6, tall: 2.2, depth: 0.25)
    static let ribbonWidth = 20.0
    static let countBar = CGRect(x: 3, y: 13.4, width: 18, height: 2.2)
    static let countTrack = 0.32
    static let dot = (x: 22.4, y: 1.6, radius: 3.2, clear: 4.6)
    static let phone = (clear: CGRect(x: 17.6, y: -3.6, width: 8.4, height: 11.4), clearCorner: 2.6, body: CGRect(x: 19.1, y: -2.1, width: 5.4, height: 8.4), corner: 1.6, line: 1.3, button: CGRect(x: 20.9, y: 4.1, width: 1.8, height: 0.9))

    static let wave = Band.Strand(twist: 2.6, turn: 1.4, points: 56, thin: 1.2, thick: 1.3, ends: 0.45, depth: 0.28)
    static let swell = Band.Strand(twist: 2.2, turn: -2.4, points: 48, thin: 1.2, thick: 1.3, ends: 0.45, depth: 0.28)
    static let raised = Band.Strand(twist: 2.6, turn: 2.6, points: 56, thin: 1.2, thick: 1.3, ends: 0.45, depth: 0.28)
    static let arrow = Band.Strand(twist: 0.9, turn: -1.4, points: 24, thin: 1.2, thick: 1.3, ends: 0.45, depth: 0.28)
    static let gap = Band.Strand(twist: 0.5, turn: 0, points: 20, thin: 1.3, thick: 1.1, ends: 0.7, depth: 0.28)
    static let crack = Band.Strand(twist: 1.6, turn: 0, points: 60, thin: 1.1, thick: 1, ends: 0.45, depth: 0.28)
    static let arrowHead = Band.Solid(points: 14, width: 2, ends: 0.6)
    static let ring = (x: 19.4, points: 24, width: 1.5, grows: 0.7, dim: 0.7, radius: 2.1)

    package static func image(_ look: Look, _ accent: Accent) -> NSImage {
        let image = NSImage(size: size, flipped: true) { _ in
            let isDark = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            cg.beginTransparencyLayer(auxiliaryInfo: nil)
            draw(look, accent, isDark: isDark, at: nil, level: Band.stillLevel, in: cg)
            cg.endTransparencyLayer()
            return true
        }
        image.isTemplate = !look.isFilled
        return image
    }

    package static func bitmap(_ look: Look, _ accent: Accent, isDark: Bool, at seconds: Double?, level: Double, scale: Double = 2) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let cg = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        cg.translateBy(x: 0, y: size.height * scale)
        cg.scaleBy(x: scale, y: -scale)
        draw(look, accent, isDark: isDark, at: seconds, level: level, in: cg)
        return cg.makeImage()
    }

    package static func draw(_ look: Look, _ accent: Accent, isDark: Bool, at seconds: Double?, level: Double, in cg: CGContext) {
        cg.saveGState()
        defer { cg.restoreGState() }
        cg.translateBy(x: tile.minX, y: tile.minY)
        let text = CGColor(gray: isDark ? 1 : 0, alpha: 1)
        var ink = text
        if look.isFilled {
            cg.setFillColor(CGColor(srgbRed: accent.red, green: accent.green, blue: accent.blue, alpha: 1))
            cg.addPath(CGPath(roundedRect: CGRect(origin: .zero, size: tile.size), cornerWidth: corner, cornerHeight: corner, transform: nil))
            cg.fillPath()
            ink = CGColor(gray: 1, alpha: 1)
        }
        let shapes = pieces(look, at: seconds, level: level).flatMap { Ribbon.outlines($0.spots, isClosed: $0.isClosed) }
        Ribbon.paint(shapes, in: cg, ink: ink, ground: nil)
        if look.form == .muted {
            cg.setStrokeColor(ink)
            cg.setLineWidth(1.9)
            cg.setLineCap(.round)
            let middle = middle(of: look), up = look.count == nil ? 7 : 4.6, across = up * 6 / 7
            cg.strokeLineSegments(between: [CGPoint(x: tile.width / 2 - across, y: middle + up), CGPoint(x: tile.width / 2 + across, y: middle - up)])
        }
        if let count = look.count {
            let share = min(1, max(0, count.isFinite ? count : 0)), radius = countBar.height / 2
            for (width, alpha) in [(countBar.width, countTrack), (max(countBar.height, countBar.width * share), 1)] {
                cg.setFillColor(ink.copy(alpha: ink.alpha * alpha) ?? ink)
                cg.addPath(CGPath(roundedRect: CGRect(origin: countBar.origin, size: CGSize(width: width, height: countBar.height)), cornerWidth: radius, cornerHeight: radius, transform: nil))
                cg.fillPath()
            }
        }
        if look.hasDot {
            func circle(_ radius: Double) -> CGRect { CGRect(x: dot.x - radius, y: dot.y - radius, width: 2 * radius, height: 2 * radius) }
            cg.setBlendMode(.clear)
            cg.fillEllipse(in: circle(dot.clear))
            cg.setBlendMode(.normal)
            cg.setFillColor(text)
            cg.fillEllipse(in: circle(dot.radius))
        } else if look.hasPhone {
            cg.setBlendMode(.clear)
            cg.addPath(CGPath(roundedRect: phone.clear, cornerWidth: phone.clearCorner, cornerHeight: phone.clearCorner, transform: nil))
            cg.fillPath()
            cg.setBlendMode(.normal)
            cg.setStrokeColor(text)
            cg.setFillColor(text)
            cg.setLineWidth(phone.line)
            cg.addPath(CGPath(roundedRect: phone.body, cornerWidth: phone.corner, cornerHeight: phone.corner, transform: nil))
            cg.strokePath()
            cg.fill(phone.button)
        }
    }

    private static func middle(of look: Look) -> Double { look.count == nil ? tile.height / 2 : look.form == .needsYou ? 10 : 7 }

    package static func pieces(_ look: Look, at seconds: Double?, level: Double) -> [Band.Piece] {
        let t = seconds ?? Band.still, voice = seconds == nil || !level.isFinite ? Band.stillLevel : min(1, max(0, level))
        let middle = middle(of: look), room = look.count == nil || look.form == .needsYou ? 1 : 0.76
        func open(_ spots: [Ribbon.Spot]) -> Band.Piece { Band.Piece(spots: spots, isClosed: false) }
        func wave(_ height: @escaping (Double) -> Double) -> Band.Curve { { u in CGPoint(x: 2.5 + 19 * u, y: middle + room * height(u)) } }
        func flat(_ from: Double, _ to: Double) -> Band.Curve { Band.line(CGPoint(x: from, y: middle), CGPoint(x: to, y: middle)) }
        switch look.form {
        case nil, .muted, .thinking:
            let reach = Ribbon.reach(ribbon), area = CGRect(x: (tile.width - ribbonWidth) / 2 - reach, y: middle - tile.height / 2, width: ribbonWidth + 2 * reach, height: tile.height)
            return [Band.Piece(spots: Ribbon.spots(at: look.moves ? seconds : nil, in: area, look: ribbon, count: 160), isClosed: true)]
        case .listening:
            return [open(Band.band(wave { sin(.pi * $0) * (4.6 * sin($0 * 17 + t * 4.5) + 1.9 * sin($0 * 24 - t * 6)) * (0.3 + 0.75 * voice) }, Self.wave, at: t))]
        case .speaking:
            return [open(Band.band(wave { sin(.pi * $0) * 6.8 * sin($0 * 8 - t * 5) * (0.75 + 0.25 * sin(t * 2.3)) }, swell, at: t))]
        case .needsYou:
            return [open(Band.band(wave { -7.2 * exp(-pow($0 - 0.5, 2) / 0.017) * (0.85 + 0.15 * sin(t * 2.6)) }, raised, at: t))]
        case .acting:
            let turn = (t * 0.7).truncatingRemainder(dividingBy: 1), reached = seconds == nil ? 1 : min(1, (turn < 0 ? turn + 1 : turn) * 1.5)
            let tip = 6 + 8.6 * reached, hit = Ribbon.smoothstep(0.85, 1, reached)
            return [
                open(Band.band(flat(2.5, tip), arrow, at: t)),
                open(Band.solid(Band.polyline([CGPoint(x: tip - 3.4, y: middle - 3.4), CGPoint(x: tip, y: middle), CGPoint(x: tip - 3.4, y: middle + 3.4)]), arrowHead)),
                Band.Piece(spots: Band.solid({ u in CGPoint(x: ring.x + ring.radius * cos(2 * .pi * u), y: middle + ring.radius * sin(2 * .pi * u)) },
                                             Band.Solid(points: ring.points, width: ring.width + ring.grows * hit, ends: 1), isClosed: true, bright: ring.dim + (1 - ring.dim) * hit), isClosed: true),
            ]
        case .paused:
            let breath = seconds.map { Band.cycle($0, Band.pausedBreathSeconds) } ?? 1, away = 0.7 * (1 - breath)
            var strand = gap
            strand.bright = 0.65 + 0.35 * breath
            return [open(Band.band(flat(2.7 - away, 10.2 - away), strand, at: 0)), open(Band.band(flat(13.8 + away, 21.3 + away), strand, at: 0))]
        case .problem:
            let pulse = seconds.map { Band.cycle($0, Band.problemPulseSeconds) } ?? 1
            func atBreak(_ u: Double) -> Double { pulse * exp(-pow((u - 0.5) / 0.2, 2)) }
            let corners = [(2.5, 0.0), (8, 0), (10, -4.6), (14, 4.6), (16, 0), (21.5, 0)].map { CGPoint(x: $0.0, y: middle + $0.1) }
            return [open(Band.band(Band.polyline(corners), crack, at: 0, bright: { 0.78 + 0.22 * atBreak($0) }, swell: { 1 + 0.15 * atBreak($0) }))]
        }
    }
}
