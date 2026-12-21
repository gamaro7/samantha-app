import ApplicationServices
import Foundation
import SamanthaCore

package enum SlideWay: String, CaseIterable, Sendable {
    case value, click, drag

    static func chosen(onPage: Bool) -> [SlideWay] { onPage ? [.click, .drag] : allCases }
}

struct Slider: Equatable, Sendable {
    enum Landing: Equatable, Sendable {
        case moved(Slider)
        case stayed(Slider?)
    }

    let frame: CGRect, knob: CGRect?, isVertical: Bool
    let value: Double?, range: ClosedRange<Double>?, shown: String?

    static let attributes = [kAXValueAttribute, kAXMinValueAttribute, kAXMaxValueAttribute, kAXOrientationAttribute, kAXValueDescriptionAttribute]

    init(frame: CGRect, knob: CGRect? = nil, isVertical: Bool = false, value: Double? = nil, range: ClosedRange<Double>? = nil, shown: String? = nil) {
        (self.frame, self.knob, self.isVertical, self.value, self.range, self.shown) = (frame, knob, isVertical, value, range, shown)
    }

    init(frame: CGRect, knob: CGRect? = nil, values: [String: CFTypeRef]) {
        func number(_ name: String) -> Double? { Self.number(values[name]) }
        let low = number(kAXMinValueAttribute), high = number(kAXMaxValueAttribute)
        let orientation = values[kAXOrientationAttribute] as? String
        self.init(
            frame: frame, knob: knob, isVertical: orientation.map { $0 == kAXVerticalOrientationValue } ?? (frame.height > frame.width), value: number(kAXValueAttribute),
            range: low.flatMap { low in high.flatMap { $0 > low ? low...$0 : nil } }, shown: values[kAXValueDescriptionAttribute] as? String)
    }

    static func number(_ value: CFTypeRef?) -> Double? { (value as? NSNumber)?.doubleValue ?? (value as? String).flatMap { Double($0) } }

    init?(_ element: AXElement) {
        let values = element.values([kAXPositionAttribute, kAXSizeAttribute] + Self.attributes)
        guard let position = values[kAXPositionAttribute], let size = values[kAXSizeAttribute], let frame = AXElement.frame(position, size) else { return nil }
        self.init(frame: frame, knob: element.children.first { $0.role == kAXValueIndicatorRole }?.frame, values: values)
    }

    var share: Double? {
        guard let value, let range else { return nil }
        return min(max((value - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
    }

    func value(at share: Double) -> Double? { range.map { $0.lowerBound + share * ($0.upperBound - $0.lowerBound) } }

    static func set(_ element: AXElement, to wanted: Double) -> Bool {
        guard element.canSet(kAXValueAttribute), let value = Slider(element)?.value(at: wanted) else { return false }
        return element.set(kAXValueAttribute, NSNumber(value: value)) == .success
    }

    func point(at share: Double) -> CGPoint {
        let share = min(max(share, 0), 1)
        guard isVertical else {
            let inset = min(knob?.width ?? 0, frame.width) / 2
            return CGPoint(x: min(frame.minX + inset + share * (frame.width - 2 * inset), frame.maxX - 1), y: frame.midY)
        }
        let inset = min(knob?.height ?? 0, frame.height) / 2
        return CGPoint(x: frame.midX, y: min(frame.maxY - inset - share * (frame.height - 2 * inset), frame.maxY - 1))
    }

    var knobPoint: CGPoint? { knob.map { CGPoint(x: $0.midX, y: $0.midY) } ?? share.map(point(at:)) }

    static func approaches(to frame: CGRect) -> [CGPoint] {
        [CGPoint(x: frame.midX, y: frame.midY), CGPoint(x: frame.minX - 4, y: frame.midY), CGPoint(x: frame.maxX + 4, y: frame.midY),
         CGPoint(x: frame.midX, y: frame.minY - 4), CGPoint(x: frame.midX, y: frame.maxY + 4)]
    }

    func isAt(_ wanted: Double) -> Bool { share.map { abs($0 - wanted) < 0.005 } ?? false }

    func hasLanded(from before: Slider, toward wanted: Double) -> Bool? {
        guard let now = share, let then = before.share else { return nil }
        let toward = wanted >= then ? now - then : then - now
        return abs(now - then) >= 0.005 && toward >= abs(then - wanted) / 2
    }

    func reaim(_ aimed: Double, toward wanted: Double) -> Double? {
        guard let landed = share else { return nil }
        let length = isVertical ? frame.height : frame.width, thickness = isVertical ? frame.width : frame.height
        let spread = 1 - 2 * landed, inset: Double
        if landed == 0 || landed == 1, length > 0 {
            let step = min(thickness / 2, length / 10) / length
            inset = max(step, (landed == 0 ? aimed : 1 - aimed) + step / 2)
        } else if abs(spread) >= 0.2 {
            inset = min(max((aimed - landed) / spread, -0.45), 0.45)
        } else {
            return min(max(aimed + wanted - landed, 0), 1)
        }
        return min(max(inset + wanted * (1 - 2 * inset), 0), 1)
    }

    var at: String? {
        let number = share.map { Action.percent($0 * 100) } ?? value.map { String(format: "%g", $0) }
        let words = shown.flatMap { $0.isEmpty || $0 == number || value != nil && Double($0) == value ? nil : $0 }
        let both = [number, words].compactMap(\.self)
        return both.isEmpty ? nil : both.joined(separator: ", ")
    }

    var landed: String { share.flatMap { _ in at }.map { "now at \($0)" } ?? "done, but where it landed can't be read" }

    static func slide(
        to wanted: Double, by ways: [SlideWay], isolation: isolated (any Actor)? = #isolation, read: () async -> Slider?, move: (SlideWay, Double) async throws -> Bool,
        pause: (Duration) async throws -> Void
    ) async throws -> Landing {
        guard let start = await read() else { return .stayed(nil) }
        if start.isAt(wanted) { return .moved(start) }
        for way in ways {
            try Task.checkCancellation()
            guard let before = await read() else { return .stayed(nil) }
            guard try await move(way, wanted) else { continue }
            guard var landed = try await watch(from: before, toward: wanted, read, pause) else { continue }
            var aimed = wanted
            for _ in 0..<2 {
                guard way != .value, !landed.isAt(wanted), let aim = landed.reaim(aimed, toward: wanted) else { break }
                try Task.checkCancellation()
                guard try await move(way, aim) else { break }
                guard let again = try await watch(from: landed, toward: wanted, read, pause) else { return .moved(await read() ?? landed) }
                (landed, aimed) = (again, aim)
            }
            return .moved(landed)
        }
        return .stayed(await read())
    }

    private static func watch(
        from before: Slider, toward wanted: Double, isolation: isolated (any Actor)? = #isolation, _ read: () async -> Slider?,
        _ pause: (Duration) async throws -> Void
    ) async throws -> Slider? {
        for _ in 0..<40 {
            try await pause(.milliseconds(25))
            guard let now = await read() else { return nil }
            switch now.hasLanded(from: before, toward: wanted) {
            case nil: return now
            case true?:
                try await pause(.milliseconds(100))
                return await read() ?? now
            case false?: continue
            }
        }
        return nil
    }
}
