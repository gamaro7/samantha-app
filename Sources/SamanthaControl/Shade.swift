import CoreGraphics
import SamanthaCore

package struct Shade: Sendable {
    private let pixels: [UInt8]

    package init(pixels: [UInt8]) { self.pixels = pixels }

    init(_ image: CGImage) throws {
        var pixels = [UInt8](repeating: 0, count: image.width * image.height)
        let isDrawn = pixels.withUnsafeMutableBytes { room in
            CGContext(
                data: room.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ).map { $0.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height)) } != nil
        }
        guard isDrawn else { throw Problem("The picture can't be read.") }
        self.pixels = pixels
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
