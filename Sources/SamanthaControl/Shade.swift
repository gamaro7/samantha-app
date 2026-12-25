import CoreGraphics
import SamanthaCore

package struct Shade: Sendable {
    private let pixels: [UInt8]
    private var bars: (pixels: [UInt8], map: ScreenMap)?

    package init(pixels: [UInt8]) { self.pixels = pixels }

    init(_ image: CGImage) throws { pixels = try Self.gray(image) }

    init(page: CGImage, bars: CGImage, on map: ScreenMap) throws {
        pixels = try Self.gray(page)
        self.bars = (try Self.gray(bars), map)
    }

    private static func gray(_ image: CGImage) throws -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: image.width * image.height)
        let isDrawn = pixels.withUnsafeMutableBytes { room in
            CGContext(
                data: room.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ).map { $0.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height)) } != nil
        }
        guard isDrawn else { throw Problem("The picture can't be read.") }
        return pixels
    }

    func looksDifferent(from other: Shade, at part: CGRect) -> Bool {
        guard let bars, let before = other.bars, bars.map == before.map, bars.pixels.count == before.pixels.count else { return false }
        let width = bars.map.width, room = CGRect(x: 0, y: 0, width: width, height: bars.pixels.count / width)
        let box = bars.map.pixels(part).integral.intersection(room)
        guard !box.isEmpty else { return false }
        let spots = (Int(box.minY)..<Int(box.maxY)).flatMap { row in (Int(box.minX)..<Int(box.maxX)).map { row * width + $0 } }
        return spots.count { abs(Int(bars.pixels[$0]) - Int(before.pixels[$0])) > 8 } * 20 > spots.count
    }

    package func flatness(since other: Shade?) -> Double {
        let before = other.flatMap { $0.pixels.count == pixels.count ? $0.pixels : nil }
        var shades = [Int](repeating: 0, count: 256), changed = 0
        for index in pixels.indices where before.map({ abs(Int(pixels[index]) - Int($0[index])) > 8 }) ?? true {
            (shades[Int(pixels[index])], changed) = (shades[Int(pixels[index])] + 1, changed + 1)
        }
        guard changed > 0, let common = shades.indices.max(by: { shades[$0] < shades[$1] }) else { return 0 }
        return Double(shades[max(0, common - 4)...min(255, common + 4)].reduce(0, +)) / Double(changed)
    }

    package func change(from other: Shade) -> Double {
        guard other.pixels.count == pixels.count, !pixels.isEmpty else { return 1 }
        return Double(zip(pixels, other.pixels).count { abs(Int($0) - Int($1)) > 8 }) / Double(pixels.count)
    }
}
