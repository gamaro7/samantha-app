import AppKit
import SamanthaControl
import SamanthaCore
import SwiftUI

@MainActor
final class OverlayWindow {
    private var panels: [NSScreen: NSPanel] = [:]

    func show(_ marks: [Computer.Mark], _ profile: Profile) {
        let top = NSScreen.screens.first?.frame.height ?? 0
        for (screen, panel) in panels where !NSScreen.screens.contains(screen) { panel.orderOut(nil); panels[screen] = nil }
        for screen in NSScreen.screens {
            let area = CGRect(x: screen.frame.minX, y: top - screen.frame.maxY, width: screen.frame.width, height: screen.frame.height)
            let here = marks.filter { $0.area.intersects(area) }
            guard !here.isEmpty else { panels[screen]?.orderOut(nil); continue }
            let panel = panels[screen] ?? NSPanel(floating: .zero)
            panels[screen] = panel
            panel.contentView = NSHostingView(rootView: MarksView(marks: here, area: area, profile: profile))
            panel.setFrame(screen.frame, display: true)
            panel.orderFrontRegardless()
        }
    }
}

extension Computer.Mark {
    var area: CGRect {
        switch self {
        case .number(_, let frame), .target(let frame): frame.insetBy(dx: -4, dy: -4)
        case .circle(let middle, let radius): CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2)
        case .arrow(let start, let end): CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(start.x - end.x) + 1, height: abs(start.y - end.y) + 1)
        }
    }
}

struct MarksView: View {
    let marks: [Computer.Mark]
    let area: CGRect
    let profile: Profile

    private var shade: Color { Color(Accent(profile.accentColor).onLight) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(marks.indices, id: \.self) { i in
                switch marks[i] {
                case .number(let number, let frame): tag(number).offset(corner(frame))
                case .target(let frame):
                    stroke { $0.addRoundedRect(in: frame.insetBy(dx: -4, dy: -4), cornerSize: CGSize(width: 9, height: 9)) }
                case .circle(let middle, let radius):
                    stroke { $0.addEllipse(in: CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2)) }
                case .arrow(let start, let end): stroke { Self.arrow(from: start, to: end, in: &$0) }
                }
            }
        }
        .frame(width: area.width, height: area.height)
        .accessibilityHidden(true)
    }

    private func corner(_ frame: CGRect) -> CGSize { CGSize(width: max(0, frame.minX - area.minX - 6), height: max(0, frame.minY - area.minY - 6)) }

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

    private func tag(_ number: Int) -> some View {
        Text(verbatim: "\(number)")
            .font(.system(size: 12, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 5.4)
            .padding(.vertical, 1.5)
            .frame(minWidth: 20)
            .background(shade, in: .rect(cornerRadius: 5.4))
            .overlay(RoundedRectangle(cornerRadius: 5.4).strokeBorder(.white.opacity(0.9), lineWidth: 1))
    }
}
