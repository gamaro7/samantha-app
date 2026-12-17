import AppKit
import SamanthaControl
import SamanthaCore
import SwiftUI

/// Draws the numbers of "show numbers" over everything. Clicks go through it.
@MainActor
final class OverlayWindow {
    private var panels: [NSPanel] = []

    func show(_ badges: [Computer.Badge], _ profile: Profile) {
        panels.forEach { $0.orderOut(nil) }
        panels = []
        guard !badges.isEmpty, let top = NSScreen.screens.first?.frame.height else { return }
        for screen in NSScreen.screens {
            // Positions of controls start at the top left of the main display.
            let area = CGRect(x: screen.frame.minX, y: top - screen.frame.maxY, width: screen.frame.width, height: screen.frame.height)
            let here = badges.filter { area.contains(CGPoint(x: $0.frame.minX, y: $0.frame.minY)) || area.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }
            guard !here.isEmpty else { continue }
            let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.level = .statusBar
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            (panel.isOpaque, panel.backgroundColor, panel.hasShadow) = (false, .clear, false)
            (panel.ignoresMouseEvents, panel.hidesOnDeactivate, panel.isReleasedWhenClosed) = (true, false, false)
            panel.contentView = NSHostingView(rootView: BadgesView(badges: here, origin: area.origin, size: area.size, profile: profile))
            panel.setFrame(screen.frame, display: true)
            panel.orderFrontRegardless()
            panels.append(panel)
        }
    }
}

struct BadgesView: View {
    let badges: [Computer.Badge]
    let origin: CGPoint
    let size: CGSize
    let profile: Profile

    /// The darker shade, because white digits on it can be read over anything.
    private var shade: Color {
        let shade = Accent(profile.accentColor).onLight
        return Color(.sRGB, red: shade.red, green: shade.green, blue: shade.blue)
    }

    /// On the corner of the control, and never off the display.
    private func offset(_ badge: Computer.Badge) -> CGSize {
        CGSize(width: max(0, badge.frame.minX - origin.x - 6), height: max(0, badge.frame.minY - origin.y - 6))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(badges, id: \.number) { badge in
                label(badge.number).offset(offset(badge))
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }

    private func label(_ number: Int) -> some View {
        Text(verbatim: "\(number)")
            .font(.system(size: 12, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .frame(minWidth: 20, minHeight: 18)
            .background(shade, in: .rect(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.white.opacity(0.9), lineWidth: 1))
            .fixedSize()
    }
}
