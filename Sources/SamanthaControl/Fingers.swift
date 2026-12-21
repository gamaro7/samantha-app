import CoreGraphics
import Foundation
import SamanthaCore

actor Fingers {
    private let source = CGEventSource(stateID: .privateState)
    private var heldKey: CGKeyCode?
    private var heldButton: CGPoint?

    private func post(_ event: CGEvent?) {
        event?.setIntegerValueField(.eventSourceUserData, value: OwnInput.mark)
        event?.post(tap: .cghidEventTap)
    }

    private func pause(_ milliseconds: Int) async { try? await Task.sleep(for: .milliseconds(milliseconds), tolerance: .zero) }

    func press(_ code: CGKeyCode, _ flags: CGEventFlags) async {
        heldKey = code
        let down = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true)
        down?.flags = flags
        post(down)
        await pause(6)
        liftKey()
        await pause(6)
    }

    private func liftKey() {
        guard let code = heldKey else { return }
        heldKey = nil
        let up = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false)
        up?.flags = []
        post(up)
    }

    func type(_ text: String) async {
        let units = Array(text.utf16)
        var start = 0
        while start < units.count, !Task.isCancelled {
            var end = min(start + 20, units.count)
            if end < units.count, UTF16.isTrailSurrogate(units[end]) { end -= 1 }
            let part = Array(units[start..<end])
            for isDown in [true, false] {
                let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: isDown)
                event?.flags = []
                event?.keyboardSetUnicodeString(stringLength: part.count, unicodeString: part)
                post(event)
            }
            start = end
            await pause(8)
        }
    }

    private func pastHerPanels(_ hand: () async -> Void) async {
        let panels = await MainActor.run { Desktop.letHerClicksThrough() }
        await hand()
        await MainActor.run { Desktop.catchClicksAgain(panels) }
    }

    func move(to point: CGPoint) async { await pastHerPanels { await moving(to: point) } }

    private func moving(to point: CGPoint) async {
        post(CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left))
        await pause(10)
    }

    func click(_ point: CGPoint, _ kind: Action.Click) async { await pastHerPanels { await clicking(point, kind) } }

    private func clicking(_ point: CGPoint, _ kind: Action.Click) async {
        await moving(to: point)
        let (down, up, button): (CGEventType, CGEventType, CGMouseButton) = kind == .right ? (.rightMouseDown, .rightMouseUp, .right) : (.leftMouseDown, .leftMouseUp, .left)
        for count in 1...(kind == .double ? 2 : 1) {
            for type in [down, up] {
                let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: button)
                event?.setIntegerValueField(.mouseEventClickState, value: Int64(count))
                post(event)
                await pause(12)
            }
        }
    }

    func drag(from start: CGPoint, to end: CGPoint) async { await pastHerPanels { await dragging(from: start, to: end) } }

    private func dragging(from start: CGPoint, to end: CGPoint) async {
        await moving(to: start)
        heldButton = start
        post(CGEvent(mouseEventSource: source, mouseType: .leftMouseDown, mouseCursorPosition: start, mouseButton: .left))
        await pause(60)
        for step in 1...20 where !Task.isCancelled && heldButton != nil {
            let part = CGFloat(step) / 20
            let point = CGPoint(x: start.x + (end.x - start.x) * part, y: start.y + (end.y - start.y) * part)
            heldButton = point
            post(CGEvent(mouseEventSource: source, mouseType: .leftMouseDragged, mouseCursorPosition: point, mouseButton: .left))
            await pause(12)
        }
        await pause(60)
        if Task.isCancelled { await press(53, []) }
        liftButton()
    }

    private func liftButton() {
        guard let point = heldButton else { return }
        heldButton = nil
        post(CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left))
    }

    func scroll(at point: CGPoint, _ direction: Action.Direction, pixels: Int) async { await pastHerPanels { await scrolling(at: point, direction, pixels: pixels) } }

    private func scrolling(at point: CGPoint, _ direction: Action.Direction, pixels: Int) async {
        var left = pixels
        while left > 0, !Task.isCancelled {
            let step = Int32(min(left, max(400, pixels / 12)))
            left -= Int(step)
            let (down, across): (Int32, Int32) = switch direction {
            case .up: (step, 0)
            case .down: (-step, 0)
            case .left: (0, step)
            case .right: (0, -step)
            }
            let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2, wheel1: down, wheel2: across, wheel3: 0)
            event?.location = point
            post(event)
            await pause(8)
        }
    }
}
