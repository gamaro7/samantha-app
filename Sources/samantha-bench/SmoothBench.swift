import AppKit
import QuartzCore
import SamanthaApp
import SamanthaControl
import SamanthaCore
import ScreenCaptureKit
import SwiftUI

@MainActor
enum SmoothBench {
    private enum Way: String, CaseIterable {
        case still = "a line that doesn't move"
        case canvas30 = "SwiftUI canvas, 30 a second"
        case canvas60 = "SwiftUI canvas, 60 a second"
        case layer60 = "each frame as a layer's picture, on its own thread, 60 a second"
        case chip60 = "the graphics chip, on its own thread, 60 a second"
    }

    private static let places = [("pill", CGSize(width: 68, height: 30)), ("big", CGSize(width: 512, height: 216))]
    private static let ground = Color(red: 0.42, green: 0.15, blue: 0.1)

    static func run(_ options: Options) async throws {
        try EndToEnd.needScreenRecording()
        guard !ScreenLock.isLocked else { throw BenchError("Unlock this Mac first") }
        let runs = options.int("runs", 3), seconds = Double(options.int("seconds", 4))
        if !options.string("window", "").isEmpty { return try await aroundAWindow(runs) }
        print("Her line on the screen for \(Int(seconds)) s a way, \(runs) runs, filmed at up to 120 frames a second. Then as long again without the camera, for the processor time. Busy: the main thread is held up for 60 ms, 4 times a second")
        for (name, size) in places {
            for isBusy in [false, true] {
                for way in Way.allCases {
                    var rates: [Double] = [], late: [Double] = [], worst: [Double] = [], costs: [Double] = [], screen: [Double] = []
                    for _ in 0..<runs {
                        let seen = try await film(way, size, isBusy: isBusy, for: seconds)
                        rates.append(seen.rate)
                        late.append(FrameTimes.percentile(seen.gaps, 0.95))
                        worst.append(seen.gaps.max() ?? 0)
                        costs.append(seen.cost)
                        screen.append(seen.screen)
                    }
                    func span(_ all: [Double], _ digits: Int = 0) -> String { "\(String(format: "%.\(digits)f", all.min() ?? 0)) to \(String(format: "%.\(digits)f", all.max() ?? 0))" }
                    print("\(name), \(isBusy ? "busy" : "free"), \(way.rawValue): \(span(rates)) new pictures a second, 95 of 100 within \(span(late)) ms, the longest wait \(span(worst)) ms, \(span(costs, 1))% of a core, and \(span(screen, 1))% for macOS to show it")
                }
            }
        }
    }

    private static func aroundAWindow(_ runs: Int) async throws {
        guard let samantha = try Stage.store().profiles.first(where: { $0.id == "samantha" }) else { throw BenchError("The Samantha profile is missing") }
        let app = try await FaceBench.launch("com.apple.calculator"), pill = Pill(.speaking, "Here is Calculator")
        defer { app.terminate() }
        let window = try await FaceBench.shown(app), face = FaceToFace(samantha.accentColor) { FaceView($0, pill: { pill }) }
        let heart = Heartbeat()
        await face.comeUp()
        try await Task.sleep(for: .seconds(2))
        let moments: [(name: String, change: () async -> Void)] = [("her alone", {}), ("a window opens", { await face.show(window) }), ("the window goes", { await face.showHer() })]
        var failed = 0
        for round in 1...runs {
            for moment in moments {
                let camera = try await Camera(shrunk: 2)
                try await Task.sleep(for: .milliseconds(500))
                camera.clear()
                _ = heart.held()
                let start = CACurrentMediaTime()
                await moment.change()
                let took = (CACurrentMediaTime() - start) * 1_000
                try await Task.sleep(for: .seconds(max(1, 2.5 - took / 1_000)))
                let times = camera.times, gaps = camera.gaps, held = heart.held(), rate = Double(times.count) / (CACurrentMediaTime() - start)
                try await camera.stop()
                let worst = gaps.max() ?? 0, isSmooth = rate > 50 && worst < 50
                if !isSmooth { failed += 1 }
                report("\(moment.name), round \(round)", isSmooth, String(format: "%.0f new pictures a second, the longest wait %.0f ms, the change took %.0f ms, the main thread held up for %.0f ms at most", rate, worst, took, held))
            }
        }
        heart.stop()
        await face.leave()
        report("her line while a window opens and goes", failed == 0, "\(failed) of \(runs * moments.count) failed")
    }

    private static func film(_ way: Way, _ size: CGSize, isBusy: Bool, for seconds: Double) async throws -> (rate: Double, gaps: [Double], cost: Double, screen: Double) {
        let window = NSPanel(contentRect: CGRect(x: 200, y: 300, width: size.width, height: size.height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        (window.level, window.backgroundColor, window.isReleasedWhenClosed) = (.screenSaver, NSColor(ground), false)
        var drawer: LineDrawer?
        switch way {
        case .still: window.contentView = NSHostingView(rootView: Color(ground))
        case .canvas30, .canvas60: window.contentView = NSHostingView(rootView: Drawn(rate: way == .canvas30 ? 30 : 60, size: size))
        case .layer60:
            let view = NSView(frame: CGRect(origin: .zero, size: size))
            view.wantsLayer = true
            window.contentView = view
            drawer = LineDrawer(view, size, rate: 60)
        case .chip60: window.contentView = NSHostingView(rootView: MovingLine(ink: .white) { seconds, area in
            let look = look(area.size)
            return LineShape([Band.Piece(spots: Ribbon.spots(at: seconds, in: area, look: look), isClosed: true)], glow: look.glow)
        }.frame(width: size.width, height: size.height))
        }
        window.orderFrontRegardless()
        try await Task.sleep(for: .milliseconds(600))
        let camera = try await Camera(window.frame)
        try await Task.sleep(for: .milliseconds(400))
        camera.clear()
        func work() async throws -> Double {
            let start = CACurrentMediaTime()
            while CACurrentMediaTime() - start < seconds {
                if isBusy { usleep(60_000) }
                try await Task.sleep(for: .milliseconds(190))
            }
            return CACurrentMediaTime() - start
        }
        let filmed = try await work(), times = camera.times
        try await camera.stop()
        try await Task.sleep(for: .milliseconds(400))
        let screen = FrameTimes.seconds(of: ["WindowServer"]), own = FrameTimes.ownSeconds(), passed = try await work()
        let cost = (FrameTimes.ownSeconds() - own) / passed * 100, screenCost = (FrameTimes.seconds(of: ["WindowServer"]) - screen) / passed * 100
        drawer?.stop()
        window.close()
        return (Double(times.count) / filmed, camera.gaps, cost, screenCost)
    }

    private nonisolated static func look(_ size: CGSize) -> Ribbon.Look {
        size.width < 100 ? Ribbon.Look(thin: 1.1, thick: 3.6) : Ribbon.Look(thin: 3.1, thick: 10.4, glow: 160.0 / 185)
    }

    private nonisolated static func paint(_ cg: CGContext, _ size: CGSize, at date: Date) {
        let seconds = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3_600)
        Ribbon.paint(Ribbon.shapes(at: seconds, in: CGRect(origin: .zero, size: size), look: look(size)), in: cg, ink: CGColor(gray: 1, alpha: 1), ground: CGColor(srgbRed: 0.42, green: 0.15, blue: 0.1, alpha: 1))
    }

    private struct Drawn: View {
        let rate: Int, size: CGSize

        var body: some View {
            TimelineView(.animation(minimumInterval: 1 / Double(rate))) { context in
                Canvas { canvas, area in canvas.withCGContext { SmoothBench.paint($0, area, at: context.date) } }
            }
            .frame(width: size.width, height: size.height)
        }
    }

    private final class LineDrawer: NSObject, @unchecked Sendable {
        private let layer = CALayer(), size: CGSize
        private var link: CADisplayLink?, thread: Thread?

        @MainActor init(_ view: NSView, _ size: CGSize, rate: Float) {
            self.size = size
            super.init()
            (layer.frame, layer.contentsScale) = (CGRect(origin: .zero, size: size), 2)
            view.layer?.addSublayer(layer)
            nonisolated(unsafe) let link = view.displayLink(target: self, selector: #selector(draw))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
            self.link = link
            let thread = Thread {
                link.add(to: .current, forMode: .common)
                while !Thread.current.isCancelled { RunLoop.current.run(mode: .default, before: .now + 0.2) }
            }
            thread.qualityOfService = .userInteractive
            thread.start()
            self.thread = thread
        }

        @objc private func draw() {
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                let cg = CGContext(data: nil, width: Int(size.width * 2), height: Int(size.height * 2), bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            else { return }
            cg.translateBy(x: 0, y: size.height * 2)
            cg.scaleBy(x: 2, y: -2)
            SmoothBench.paint(cg, size, at: .now)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.contents = cg.makeImage()
            CATransaction.commit()
            CATransaction.flush()
        }

        func stop() {
            link?.invalidate()
            thread?.cancel()
        }
    }
}
