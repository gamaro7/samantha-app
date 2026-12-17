import AppKit
import SamanthaControl
import SamanthaCore
import SwiftUI

/// Draws over everything: the numbers of "show numbers", where she is about to act, and what she points out. Clicks
/// go through it.
@MainActor
final class OverlayWindow {
    private var panels: [NSScreen: NSPanel] = [:]

    func show(_ marks: [Computer.Mark], _ profile: Profile) {
        let top = NSScreen.screens.first?.frame.height ?? 0
        for (screen, panel) in panels where !NSScreen.screens.contains(screen) { panel.orderOut(nil); panels[screen] = nil }
        for screen in NSScreen.screens {
            // Positions of controls start at the top left of the main display.
            let area = CGRect(x: screen.frame.minX, y: top - screen.frame.maxY, width: screen.frame.width, height: screen.frame.height)
            let here = marks.filter { $0.area.intersects(area) }
            guard !here.isEmpty else { panels[screen]?.orderOut(nil); continue }
            let panel = panels[screen] ?? Self.panel()
            panels[screen] = panel
            panel.contentView = NSHostingView(rootView: MarksView(marks: here, area: area, profile: profile))
            panel.setFrame(screen.frame, display: true)
            panel.orderFrontRegardless()
        }
    }

    private static func panel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        (panel.isOpaque, panel.backgroundColor, panel.hasShadow) = (false, .clear, false)
        (panel.ignoresMouseEvents, panel.hidesOnDeactivate, panel.isReleasedWhenClosed) = (true, false, false)
        return panel
    }
}

extension Computer.Mark {
    /// What it covers.
    var area: CGRect {
        switch self {
        case .number(_, let frame), .target(let frame), .label(_, let frame): frame.insetBy(dx: -4, dy: -4)
        case .circle(let middle, let radius): CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2)
        case .arrow(let start, let end): CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(start.x - end.x) + 1, height: abs(start.y - end.y) + 1)
        }
    }
}

struct MarksView: View {
    let marks: [Computer.Mark]
    /// The part of the screen it covers.
    let area: CGRect
    let profile: Profile

    /// The darker shade, because white on it can be read over anything.
    private var shade: Color { Color(Accent(profile.accentColor).onLight) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(marks.indices, id: \.self) { i in
                switch marks[i] {
                case .number(let number, let frame): tag("\(number)", size: 12).offset(corner(frame))
                case .target(let frame): ring(frame, 3).opacity(0.85)
                case .label(let label, let frame):
                    ring(frame, 4)
                    if !label.isEmpty { caption(label, for: frame) }
                case .circle(let middle, let radius):
                    stroke { $0.addEllipse(in: CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2)) }
                case .arrow(let start, let end): stroke { Self.arrow(from: start, to: end, in: &$0) }
                }
            }
        }
        .frame(width: area.width, height: area.height)
        .accessibilityHidden(true)
    }

    /// On the corner of the control, and never off the display.
    private func corner(_ frame: CGRect) -> CGSize { CGSize(width: max(0, frame.minX - area.minX - 6), height: max(0, frame.minY - area.minY - 6)) }

    private func ring(_ frame: CGRect, _ gap: CGFloat) -> some View {
        stroke { $0.addRoundedRect(in: frame.insetBy(dx: -gap, dy: -gap), cornerSize: CGSize(width: 9, height: 9)) }
    }

    /// With a white edge, so it is seen on any colour.
    private func stroke(_ draw: (inout Path) -> Void) -> some View {
        var path = Path()
        draw(&path)
        let placed = path.offsetBy(dx: -area.minX, dy: -area.minY)
        return ZStack {
            placed.stroke(.white.opacity(0.9), style: .init(lineWidth: 6.5, lineCap: .round, lineJoin: .round))
            placed.stroke(shade, style: .init(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
        }
    }

    static func arrow(from start: CGPoint, to end: CGPoint, in path: inout Path) {
        let angle = atan2(end.y - start.y, end.x - start.x), head = min(18, hypot(end.x - start.x, end.y - start.y) / 2)
        path.addLines([start, end])
        path.addLines([angle + 2.5, angle - 2.5].map { CGPoint(x: end.x + head * cos($0), y: end.y + head * sin($0)) }.reduce(into: []) { points, side in
            points += points.isEmpty ? [side, end] : [side]
        })
    }

    /// Above the control, or below it when there is no room.
    private func caption(_ label: String, for frame: CGRect) -> some View {
        let isAbove = frame.minY - area.minY > 44
        return tag(label, size: 14)
            .frame(maxWidth: 320, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .alignmentGuide(.top) { isAbove ? $0.height - (frame.minY - area.minY - 12) : -(frame.maxY - area.minY + 12) }
            .alignmentGuide(.leading) { size in -min(max(8, frame.midX - area.minX - size.width / 2), area.width - size.width - 8) }
    }

    private func tag(_ text: String, size: CGFloat) -> some View {
        Text(verbatim: text)
            .font(.system(size: size, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, size * 0.45)
            .padding(.vertical, size > 12 ? 5 : 1.5)
            .frame(minWidth: 20)
            .background(shade, in: .rect(cornerRadius: size * 0.45))
            .overlay(RoundedRectangle(cornerRadius: size * 0.45).strokeBorder(.white.opacity(0.9), lineWidth: 1))
    }
}
