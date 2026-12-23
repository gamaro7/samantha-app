import AppKit
import Metal
import OSLog
import QuartzCore
import SwiftUI
import Synchronization

package enum LineThread {
    private nonisolated(unsafe) static let loop: CFRunLoop = {
        nonisolated(unsafe) var loop: CFRunLoop?
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread {
            loop = CFRunLoopGetCurrent()
            RunLoop.current.add(NSMachPort(), forMode: .common)
            ready.signal()
            while true { autoreleasepool { _ = RunLoop.current.run(mode: .default, before: .distantFuture) } }
        }
        (thread.name, thread.qualityOfService) = ("Her line", .userInteractive)
        thread.start()
        ready.wait()
        return loop!
    }()
    private static let ahead = Date.now.timeIntervalSinceReferenceDate - CACurrentMediaTime()

    package static func run(_ work: @escaping @Sendable () -> Void) {
        CFRunLoopPerformBlock(loop, CFRunLoopMode.commonModes.rawValue, work)
        CFRunLoopWakeUp(loop)
    }

    package static func seconds(at time: CFTimeInterval) -> Double { (time + ahead).truncatingRemainder(dividingBy: 3_600) }
}

package struct LineShape: Sendable {
    package typealias Maker = @Sendable (_ seconds: Double?, _ area: CGRect) -> LineShape
    package let pieces: [Band.Piece]
    package let glow: Double

    package init(_ pieces: [Band.Piece], glow: Double = 0) { (self.pieces, self.glow) = (pieces, glow) }

    package var outlines: [Ribbon.Shape] { pieces.flatMap { Ribbon.outlines($0.spots, isClosed: $0.isClosed, glow: glow) } }

    package func draw(in context: GraphicsContext, ink: Color) { Ribbon.paint(outlines, in: context, ink: ink) }
}

extension EnvironmentValues {
    @Entry package var holdsStill = false
}

struct LineDrawing: View {
    let ink: Color
    let shape: LineShape.Maker
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.holdsStill) private var holdsStill

    var body: some View {
        ZStack {
            if reducesMotion || holdsStill {
                Canvas { canvas, size in shape(nil, CGRect(origin: .zero, size: size)).draw(in: canvas, ink: ink) }
            } else {
                MovingLine(ink: ink, shape: shape)
            }
        }
        .accessibilityHidden(true)
    }
}

package struct MovingLine: NSViewRepresentable {
    let ink: Color
    let shape: LineShape.Maker

    package init(ink: Color, shape: @escaping LineShape.Maker) { (self.ink, self.shape) = (ink, shape) }

    package func makeNSView(context: Context) -> LineView { LineView() }

    package func updateNSView(_ view: LineView, context: Context) {
        view.brush.use(shape, ink: Ribbon.parts(ink.resolve(in: context.environment).cgColor).map(Float.init))
    }

    package static func dismantleNSView(_ view: LineView, coordinator: ()) { view.stop() }
}

package final class LineView: NSView {
    fileprivate let brush = LineBrush()
    private var link: CADisplayLink?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
    }

    required init?(coder: NSCoder) { fatalError("Views are made in code") }

    package override func makeBackingLayer() -> CALayer { brush.layer }

    package override func hitTest(_ point: NSPoint) -> NSView? { nil }

    package override func layout() {
        super.layout()
        resize()
    }

    package override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        resize()
    }

    package override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stop()
        guard window != nil else { return }
        resize()
        nonisolated(unsafe) let link = displayLink(target: brush, selector: #selector(LineBrush.draw))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: LineBrush.rate, maximum: LineBrush.rate, preferred: LineBrush.rate)
        self.link = link
        LineThread.run { link.add(to: .current, forMode: .common) }
    }

    private func resize() { brush.resize(bounds.size, scale: Double(window?.backingScaleFactor ?? 2)) }

    fileprivate func stop() {
        guard let link else { return }
        nonisolated(unsafe) let old = link
        self.link = nil
        LineThread.run { old.invalidate() }
    }
}

private final class LineBrush: NSObject, @unchecked Sendable {
    static let rate: Float = 60
    private static let gpu = LineGPU.make()

    let layer = CAMetalLayer()
    private let wanted = Mutex(Wanted()), pages = LinePages()

    private struct Wanted {
        var shape: LineShape.Maker?
        var ink = SIMD4<Float>(repeating: 1)
        var size = CGSize.zero
        var scale = 2.0
    }

    override init() {
        super.init()
        (layer.device, layer.pixelFormat, layer.isOpaque, layer.framebufferOnly) = (Self.gpu?.device, .bgra8Unorm, false, true)
        layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
    }

    func use(_ shape: @escaping LineShape.Maker, ink: [Float]) {
        wanted.withLock { ($0.shape, $0.ink) = (shape, SIMD4(ink[0] * ink[3], ink[1] * ink[3], ink[2] * ink[3], ink[3])) }
    }

    func resize(_ size: CGSize, scale: Double) { wanted.withLock { ($0.size, $0.scale) = (size, scale) } }

    @objc func draw(_ link: CADisplayLink) {
        autoreleasepool {
            let wanted = wanted.withLock { $0 }, pixels = CGSize(width: (wanted.size.width * wanted.scale).rounded(), height: (wanted.size.height * wanted.scale).rounded())
            guard let gpu = Self.gpu, let shape = wanted.shape, pixels.width >= 1, pixels.height >= 1 else { return }
            if layer.drawableSize != pixels { (layer.contentsScale, layer.drawableSize) = (wanted.scale, pixels) }
            guard let picture = layer.nextDrawable() else { return }
            let drawing = gpu.draw(shape(LineThread.seconds(at: link.targetTimestamp), CGRect(origin: .zero, size: wanted.size)), ink: wanted.ink, scale: wanted.scale, on: picture.texture, pages)
            drawing?.present(picture)
            drawing?.commit()
        }
    }
}

final class LinePages: @unchecked Sendable {
    private var pages: [MTLBuffer?] = [nil, nil, nil], turn = 0

    func write(_ corners: [LineGPU.Corner], for device: MTLDevice) -> MTLBuffer? {
        turn = (turn + 1) % pages.count
        let length = corners.count * MemoryLayout<LineGPU.Corner>.stride
        if (pages[turn]?.length ?? 0) < length { pages[turn] = device.makeBuffer(length: length * 2, options: .storageModeShared) }
        corners.withUnsafeBytes { bytes in _ = bytes.baseAddress.map { pages[turn]?.contents().copyMemory(from: $0, byteCount: bytes.count) } }
        return pages[turn]
    }
}

struct LineGPU: @unchecked Sendable {
    let device: MTLDevice, queue: MTLCommandQueue, halo: MTLRenderPipelineState, line: MTLRenderPipelineState

    struct Corner {
        var at: SIMD2<Float>, across: SIMD2<Float>, half: Float, level: Float
    }

    struct Page {
        var ink: SIMD4<Float>, size: SIMD2<Float>, reach: SIMD2<Float>, halo: Float
    }

    static func make() -> LineGPU? {
        do {
            guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { throw CocoaError(.featureUnsupported) }
            let library = try device.makeLibrary(source: source, options: nil)
            func pipeline(_ name: String, _ change: (MTLRenderPipelineColorAttachmentDescriptor) -> Void) throws -> MTLRenderPipelineState {
                let how = MTLRenderPipelineDescriptor()
                (how.vertexFunction, how.fragmentFunction) = (library.makeFunction(name: "place"), library.makeFunction(name: name))
                how.colorAttachments[0].pixelFormat = .bgra8Unorm
                how.colorAttachments[0].isBlendingEnabled = true
                change(how.colorAttachments[0])
                return try device.makeRenderPipelineState(descriptor: how)
            }
            return LineGPU(device: device, queue: queue, halo: try pipeline("halo") { blend in
                (blend.rgbBlendOperation, blend.alphaBlendOperation) = (.max, .max)
            }, line: try pipeline("line") { blend in
                (blend.sourceRGBBlendFactor, blend.sourceAlphaBlendFactor) = (.one, .one)
                (blend.destinationRGBBlendFactor, blend.destinationAlphaBlendFactor) = (.oneMinusSource1Color, .oneMinusSource1Alpha)
            })
        } catch {
            Logger(subsystem: "samantha.mac", category: "line").error("Her line can’t be drawn: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    func draw(_ shape: LineShape, ink: SIMD4<Float>, scale: Double, on picture: MTLTexture, _ pages: LinePages) -> MTLCommandBuffer? {
        let pass = MTLRenderPassDescriptor()
        (pass.colorAttachments[0].texture, pass.colorAttachments[0].loadAction, pass.colorAttachments[0].storeAction) = (picture, .clear, .store)
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        let size = SIMD2(Float(picture.width), Float(picture.height)), reach = Ribbon.glowReach.map { Float($0 * shape.glow * scale) }
        var corners: [Corner] = [], fills: [(pipeline: MTLRenderPipelineState, page: Page, from: Int, count: Int)] = []
        for piece in shape.pieces {
            let runs = Ribbon.runs(piece.spots, isClosed: piece.isClosed), page = Page(ink: ink, size: size, reach: SIMD2(reach[0], reach[1]), halo: Float(Ribbon.halo(runs)))
            func fill(_ runs: [Ribbon.Run], beyond: Double, with pipeline: MTLRenderPipelineState) {
                let from = corners.count
                Self.add(runs, beyond: beyond, scale: scale, to: &corners)
                if corners.count > from { fills.append((pipeline, page, from, corners.count - from)) }
            }
            if shape.glow > 0 { fill(runs.filter(\.isLit), beyond: Double(reach[0]) + 1, with: halo) }
            fill(runs, beyond: 1, with: line)
        }
        let written = corners.isEmpty ? nil : pages.write(corners, for: device)
        guard let commands = queue.makeCommandBuffer(), let pen = commands.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        pen.setVertexBuffer(written, offset: 0, index: 0)
        for fill in fills where written != nil {
            var page = fill.page
            pen.setRenderPipelineState(fill.pipeline)
            pen.setVertexBytes(&page, length: MemoryLayout<Page>.stride, index: 1)
            pen.setFragmentBytes(&page, length: MemoryLayout<Page>.stride, index: 1)
            pen.drawPrimitives(type: .triangle, vertexStart: fill.from, vertexCount: fill.count)
        }
        pen.endEncoding()
        return commands
    }

    private static func add(_ runs: [Ribbon.Run], beyond: Double, scale: Double, to corners: inout [Corner]) {
        for run in runs {
            for strip in run.strips {
                func corner(_ rib: Ribbon.Rib, _ sign: Double) -> Corner {
                    let half = rib.spot.width / 2 * scale, out = sign * (half + beyond), at = rib.side(out / scale)
                    return Corner(at: SIMD2(Float(at.x * scale), Float(at.y * scale)), across: SIMD2(Float(out), 0), half: Float(half), level: Float(rib.spot.level))
                }
                for i in 1..<strip.count {
                    let (a, b, c, d) = (corner(strip[i - 1], 1), corner(strip[i - 1], -1), corner(strip[i], 1), corner(strip[i], -1))
                    corners.append(contentsOf: [a, b, c, b, d, c])
                }
            }
            for spot in run.rounds {
                let half = spot.width / 2 * scale, out = half + beyond
                for (x, y) in [(-out, -out), (out, -out), (-out, out), (out, -out), (out, out), (-out, out)] {
                    corners.append(Corner(at: SIMD2(Float(spot.x * scale + x), Float(spot.y * scale + y)), across: SIMD2(Float(x), Float(y)), half: Float(half), level: Float(spot.level)))
                }
            }
        }
    }

    static let source = """
        #include <metal_stdlib>
        using namespace metal;
        struct Corner { float2 at; float2 across; float half_width; float level; };
        struct Page { float4 ink; float2 size; float2 reach; float halo; };
        struct Dot { float4 position [[position]]; float2 across; float half_width; float level; };
        struct Paint { float4 color [[color(0), index(0)]]; float4 cover [[color(0), index(1)]]; };
        vertex Dot place(uint i [[vertex_id]], const device Corner *corners [[buffer(0)]], constant Page &page [[buffer(1)]]) {
            Corner c = corners[i];
            return Dot { float4(c.at.x / page.size.x * 2 - 1, 1 - c.at.y / page.size.y * 2, 0, 1), c.across, c.half_width, c.level };
        }
        fragment Paint line(Dot dot [[stage_in]], constant Page &page [[buffer(1)]]) {
            float cover = saturate(dot.half_width + 0.5 - length(dot.across));
            return Paint { page.ink * (dot.level * cover), float4(cover) };
        }
        fragment float4 halo(Dot dot [[stage_in]], constant Page &page [[buffer(1)]]) {
            float2 cover = saturate(page.reach + dot.half_width + 0.5 - length(dot.across)) * page.halo;
            return page.ink * (1 - (1 - cover.x) * (1 - cover.y));
        }
        """
}
