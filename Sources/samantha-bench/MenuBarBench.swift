import AppKit
import SamanthaApp
import SamanthaCore
import SwiftUI

@MainActor
enum MenuBarBench {
    private enum Way: String, CaseIterable {
        case still, image, layer, view
    }

    private struct Cost {
        var own = 0.0, menuBar = 0.0, frames = 0
    }

    private static let forms: [Band.Form] = [.listening, .thinking, .acting, .speaking]
    private static let accent = Accent("#D73B23")
    private static let budget = 5.0

    static func run(_ options: Options) async throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let seconds = Double(options.int("seconds", 4)), runs = options.int("runs", 3), rate = options.int("rate", 30)
        print("A real icon in the menu bar for \(Int(seconds)) s a way, \(runs) runs, \(rate) frames a second. Processor time in percent of one core: hers, then WindowServer's and Control Center's together.")
        let item = NSStatusBar.system.statusItem(withLength: MenuBarIcon.size.width)
        item.button?.imagePosition = .imageOnly
        defer { NSStatusBar.system.removeStatusItem(item) }
        pump(2)
        var costs: [Way: [Cost]] = [:]
        for run in 1...runs {
            for way in Way.allCases {
                let cost = measure(way, on: item, for: seconds, rate: rate)
                costs[way, default: []].append(cost)
                print("run \(run)  \(way.rawValue.padding(toLength: 7, withPad: " ", startingAt: 0)) \(describe(cost))")
            }
        }
        for way in Way.allCases where way != .still {
            print("\(way.rawValue): \(format(total(costs[way]) - total(costs[.still])))% above a still icon, with the menu bar's processes")
        }
        let worst = (costs[.layer] ?? []).map(\.own).max() ?? 0
        report("the layer stays under \(format(budget))% of a core in every run", worst < budget, "worst \(format(worst))%")
        FrameTimes.withEveryCoreBusy {
            let cost = measure(.layer, on: item, for: seconds, rate: rate)
            report("the layer keeps up with every core busy", Double(cost.frames) > 0.9 * seconds * Double(rate), "\(cost.frames) of \(Int(seconds) * rate) frames")
        }
        let long = options.int("long", 20_000), look = MenuBarIcon.Look(.listening, isFilled: true), layer = CALayer()
        let before = FrameTimes.residentMegabytes()
        let times = (0..<long).map { frame in
            autoreleasepool {
                let start = ContinuousClock.now
                layer.contents = MenuBarIcon.bitmap(look, accent, isDark: false, at: Double(frame) / 30, level: 0.6)
                return Double((ContinuousClock.now - start).components.attoseconds) / 1e15
            }
        }
        let first = FrameTimes.mean(times.dropFirst(100).prefix(1_000)), last = FrameTimes.mean(times.suffix(1_000)), growth = FrameTimes.residentMegabytes() - before
        report("a frame takes as long after \(long) frames, and memory holds still", last < first * 1.25 && growth < 10, "\(format(first)) ms, then \(format(last)) ms, \(format(growth)) MB more")
    }

    private static func measure(_ way: Way, on item: NSStatusItem, for seconds: Double, rate: Int) -> Cost {
        guard let button = item.button else { return Cost() }
        button.subviews.filter { $0 is NSHostingView<Moving> || $0 is Plain }.forEach { $0.removeFromSuperview() }
        button.image = MenuBarIcon.image(MenuBarIcon.Look(.listening, isFilled: true), accent)
        var plain: Plain?
        switch way {
        case .layer:
            button.image = nil
            let view = Plain(frame: NSRect(origin: .zero, size: MenuBarIcon.size))
            view.wantsLayer = true
            view.layer?.contentsScale = 2
            button.addSubview(view)
            plain = view
        case .view:
            button.image = nil
            let view = NSHostingView(rootView: Moving(rate: rate, accent: accent))
            view.frame = NSRect(origin: .zero, size: MenuBarIcon.size)
            button.addSubview(view)
        default: break
        }
        pump(1)
        var cost = Cost()
        let isDark = button.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let own = ownSeconds(), others = menuBarSeconds(), start = Date.now
        let timer = Timer(timeInterval: 1 / Double(rate), repeats: true) { _ in
            MainActor.assumeIsolated {
                let t = Date.now.timeIntervalSince(start), look = MenuBarIcon.Look(forms[Int(t / 2.5) % forms.count], isFilled: true)
                cost.frames += 1
                let frame = { MenuBarIcon.bitmap(look, accent, isDark: isDark, at: t, level: 0.6) }
                switch way {
                case .still, .view: break
                case .image: button.image = frame().map { NSImage(cgImage: $0, size: MenuBarIcon.size) }
                case .layer: plain?.layer?.contents = frame()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        pump(seconds)
        timer.invalidate()
        let passed = Date.now.timeIntervalSince(start)
        cost.own = (ownSeconds() - own) / passed * 100
        cost.menuBar = (menuBarSeconds() - others) / passed * 100
        return cost
    }

    private final class Plain: NSView {}

    private struct Moving: View {
        let rate: Int
        let accent: Accent

        var body: some View {
            TimelineView(.animation(minimumInterval: 1 / Double(rate))) { context in
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3_600)
                Canvas { canvas, _ in
                    canvas.withCGContext { cg in
                        MenuBarIcon.draw(MenuBarIcon.Look(forms[Int(t / 2.5) % forms.count], isFilled: true), accent, isDark: false, at: t, level: 0.6, in: cg)
                    }
                }
            }
            .frame(width: MenuBarIcon.size.width, height: MenuBarIcon.size.height)
        }
    }

    private static func pump(_ seconds: Double) {
        let end = Date.now.addingTimeInterval(seconds)
        while Date.now < end {
            if let event = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
        }
    }

    private static func ownSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func seconds(_ time: timeval) -> Double { Double(time.tv_sec) + Double(time.tv_usec) / 1e6 }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }

    private static func menuBarSeconds() -> Double {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(filePath: "/bin/ps")
        process.arguments = ["-A", "-o", "time=,comm="]
        process.standardOutput = pipe
        guard (try? process.run()) != nil else { return 0 }
        let lines = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).split(separator: "\n")
        return lines.filter { $0.hasSuffix("/WindowServer") || $0.hasSuffix("/ControlCenter") }.reduce(0) { sum, line in
            let clock = line.split(separator: " ").first?.split(separator: ":").compactMap { Double($0) } ?? []
            return sum + clock.reduce(0) { $0 * 60 + $1 }
        }
    }

    private static func total(_ costs: [Cost]?) -> Double { FrameTimes.mean((costs ?? []).map { $0.own + $0.menuBar }) }
    private static func describe(_ cost: Cost) -> String { "hers \(format(cost.own))%  menu bar \(format(cost.menuBar))%  \(cost.frames) frames" }
    private static func format(_ value: Double) -> String { FrameTimes.format(value) }
}
