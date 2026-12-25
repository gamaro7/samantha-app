import CoreGraphics
import SamanthaCore
import Testing

@testable import SamanthaControl

@Suite struct ShadeTests {
    private static let window = CGRect(x: 100, y: 50, width: 320, height: 200)

    private func shade(_ window: CGRect = window, drawing marks: [CGRect] = []) throws -> Shade {
        func image(_ height: Int, _ marks: [CGRect]) throws -> CGImage {
            let context = try #require(
                CGContext(data: nil, width: 320, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 320, height: height))
            context.setFillColor(gray: 0, alpha: 1)
            for mark in marks { context.fill(CGRect(x: mark.minX - window.minX, y: CGFloat(height) - (mark.maxY - window.minY), width: mark.width, height: mark.height)) }
            return try #require(context.makeImage())
        }
        return try Shade(page: image(160, []), bars: image(40, marks), on: ScreenMap(area: window, scale: 1, longEdge: 320))
    }

    @Test func aButtonThatIsDrawnAnewLooksDifferent() throws {
        let reload = CGRect(x: 160, y: 60, width: 20, height: 20), before = try shade(), now = try shade(drawing: [reload.insetBy(dx: 6, dy: 6)])
        #expect(now.looksDifferent(from: before, at: reload))
        #expect(!now.looksDifferent(from: now, at: reload), "Nothing was drawn anew")
        #expect(!now.looksDifferent(from: before, at: reload.offsetBy(dx: 40, dy: 0)), "Another button")
    }

    @Test func aSpeckOrAPlaceOutsideTheBarsIsNoChange() throws {
        let reload = CGRect(x: 160, y: 60, width: 20, height: 20), before = try shade()
        #expect(try !shade(drawing: [CGRect(x: 165, y: 65, width: 2, height: 2)]).looksDifferent(from: before, at: reload))
        let drawn = try shade(drawing: [reload])
        for place in [CGRect.null, CGRect(x: 0, y: 0, width: 20, height: 20), CGRect(x: 160, y: 200, width: 20, height: 20)] {
            #expect(!drawn.looksDifferent(from: before, at: place))
        }
    }

    @Test func aWindowThatMovedSaysNothing() throws {
        let reload = CGRect(x: 160, y: 60, width: 20, height: 20)
        #expect(try !shade(drawing: [reload]).looksDifferent(from: shade(Self.window.offsetBy(dx: 8, dy: 0)), at: reload))
        #expect(!Shade(pixels: [0, 0]).looksDifferent(from: Shade(pixels: [0, 9]), at: reload), "A picture without a browser's bars")
    }
}
