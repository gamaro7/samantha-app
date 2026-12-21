import ApplicationServices
import SamanthaCore

struct Scroller: Sendable {
    let point: CGPoint, isAcross: Bool
    private let app: AXElement
    private let bar: AXElement?, area: AXElement?
    private let hasIdleBar: Bool, isWeb: Bool
    private var marks: [AXElement] = []

    init(at point: CGPoint, in app: App, isAcross: Bool, mayRead: Bool = true, from found: AXElement? = nil) {
        (self.point, self.isAcross, self.app) = (point, isAcross, app.element)
        var next = mayRead ? found ?? app.element.element(at: point) : nil, depth = 0, page: AXElement?, hasIdleBar = false
        while let element = next, depth < 60 {
            let role = element.role
            if role == kAXWindowRole { break }
            if role == "AXWebArea" { page = page ?? element }
            if let bar = element.element(isAcross ? kAXHorizontalScrollBarAttribute : kAXVerticalScrollBarAttribute), Slider.number(bar.value(kAXValueAttribute)) != nil {
                if bar.bool(kAXEnabledAttribute) != false {
                    (self.bar, area, self.hasIdleBar, isWeb) = (bar, element, false, page != nil)
                    return
                }
                hasIdleBar = true
            }
            next = element.parent
            depth += 1
        }
        (bar, area, self.hasIdleBar, isWeb) = (nil, page, hasIdleBar, page != nil)
    }

    var hasBar: Bool { bar != nil }
    var isKnown: Bool { hasBar || isWeb }
    var mayScroll: Bool { isKnown || !hasIdleBar }
    func isSame(as other: Scroller) -> Bool { isKnown && area == other.area }

    mutating func mark() {
        let near: [CGFloat] = [0, -90, 90], points = near.map { CGPoint(x: point.x, y: point.y + $0) }
        marks = points.compactMap { app.element(at: $0) }.map { $0.firstText ?? $0 }
    }

    func seen() -> [CGFloat?] {
        [barValue.map { CGFloat($0) }] + marks.map { mark in mark.whole.map { isAcross ? $0.minX : $0.minY } }
    }

    private var barValue: Double? { bar.flatMap { Slider.number($0.value(kAXValueAttribute)) } }

    func extents() async throws -> AnyIterator<Extent> {
        var next = hasBar && !isWeb ? nil : try await app.exactElement(at: point), last = CGRect.null, depth = 0, isOver = false
        return AnyIterator {
            while let element = next, element.role != kAXWindowRole, element != area || !hasBar, depth < 60 {
                (next, depth) = (element.parent, depth + 1)
                guard let frame = element.frame, frame != last, frame.width > 40, frame.height > 40 else { continue }
                last = frame
                if let extent = extent(of: element, in: frame, most: 1) { return self.extent(of: element, in: frame, most: 40) ?? extent }
            }
            guard !isOver else { return nil }
            isOver = true
            return hasBar ? barExtent : area.flatMap { area in area.frame.flatMap { self.extent(of: area, in: $0, most: 40) } }
        }
    }

    private var barExtent: Extent? {
        guard let bar, let area else { return nil }
        let view = area.frame.map(length) ?? 0, whole = area.children.compactMap(\.frame).map(length).max() ?? 0
        return Extent(bar: bar, length: whole - view > view * 0.05 ? whole - view : max(view, 100))
    }

    private func length(_ frame: CGRect) -> CGFloat { isAcross ? frame.width : frame.height }

    private func extent(of element: AXElement, in frame: CGRect, most: Int) -> Extent? { Extent(element, in: frame, isAcross: isAcross, isWeb: isWeb, most: most) }

    struct Extent: Sendable {
        let length: Double
        private let bar: AXElement?
        private let area: AXElement?, starts: [AXElement], ends: [AXElement], isAcross: Bool

        init(bar: AXElement, length: Double) { (self.bar, self.length, area, starts, ends, isAcross) = (bar, length, nil, [], [], false) }

        init?(_ area: AXElement, in frame: CGRect, isAcross: Bool, isWeb: Bool, most: Int) {
            func low(_ rect: CGRect) -> CGFloat { isAcross ? rect.minX : rect.minY }
            func high(_ rect: CGRect) -> CGFloat { isAcross ? rect.maxX : rect.maxY }
            func edge(isLast: Bool) -> [(text: AXElement, rect: CGRect)] {
                area.leaves(isLast: isLast, most: most, isText: isWeb).compactMap { text in text.whole.map { (text, $0) } }
            }
            let first = edge(isLast: false).sorted { low($0.rect) < low($1.rect) }.prefix(2), last = edge(isLast: true).sorted { high($0.rect) > high($1.rect) }.prefix(2)
            guard let start = first.first, let end = last.first else { return nil }
            let whole = high(end.rect) - low(start.rect), view = isAcross ? frame.width : frame.height
            guard whole > view * 1.05 else { return nil }
            (bar, self.area, starts, ends, self.isAcross, length) = (nil, area, first.map(\.text), last.map(\.text), isAcross, whole - view)
        }

        var share: Double? {
            if let bar { return Slider(bar)?.share ?? Slider.number(bar.value(kAXValueAttribute)).map { min(max($0, 0), 1) } }
            guard let frame = area?.frame else { return nil }
            let tops = starts.compactMap(\.whole), bottoms = ends.compactMap(\.whole)
            guard let start = tops.map({ isAcross ? $0.minX : $0.minY }).min(), let end = bottoms.map({ isAcross ? $0.maxX : $0.maxY }).max() else { return nil }
            let from = isAcross ? frame.minX : frame.minY, view = isAcross ? frame.width : frame.height
            guard end - start > view else { return nil }
            return min(max((from - start) / (end - start - view), 0), 1)
        }
    }
}

extension AXElement {
    var scrollAreas: [(area: AXElement, middle: CGPoint)] {
        let window = frame ?? .null, areas = outsidePages.filter { [kAXScrollAreaRole, kAXBrowserRole, "AXWebArea"].contains($0.role) && $0.children.first?.role != "AXWebArea" }
        let seen = areas.compactMap { area in area.frame.map { (area, $0.intersection(window)) } }.filter { !$1.isEmpty }
        return seen.sorted { $0.1.width * $0.1.height > $1.1.width * $1.1.height }.prefix(12).map { ($0, CGPoint(x: $1.midX, y: $1.midY)) }
    }

    fileprivate var whole: CGRect? { firstCharacter ?? frame }

    private var firstCharacter: CGRect? {
        var range = CFRange(location: 0, length: 1), rect = CGRect.zero
        guard let first = AXValueCreate(.cfRange, &range), let found = value(kAXBoundsForRangeParameterizedAttribute, for: first), CFGetTypeID(found) == AXValueGetTypeID(),
            AXValueGetValue(found as! AXValue, .cgRect, &rect), rect.height > 0
        else { return nil }
        return rect
    }

    fileprivate var firstText: AXElement? { leaves(isLast: false, most: 1, isText: true).first }

    fileprivate func leaves(isLast: Bool, most: Int, isText: Bool) -> [AXElement] {
        var stack = [self], found: [AXElement] = [], visited = 0
        while let next = stack.popLast(), found.count < most, visited < 400 {
            visited += 1
            let below = next.children
            if below.isEmpty { if next.firstCharacter != nil || !isText && next.frame?.isEmpty == false { found.append(next) } } else { stack += isLast ? below : below.reversed() }
        }
        return found
    }
}
