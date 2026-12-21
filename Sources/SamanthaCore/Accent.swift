import Foundation

public struct Accent: Equatable, Sendable {
    private static let readable = 4.5

    public let red: Double, green: Double, blue: Double

    var contrastWithWhite: Double {
        func linear(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        return 1.05 / (0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue) + 0.05)
    }

    public init(_ hex: String) {
        let value = Int(hex.dropFirst(), radix: 16) ?? 0
        let (hue, saturation, lightness) = Self.hsl(
            Double(value >> 16 & 255) / 255, Double(value >> 8 & 255) / 255, Double(value & 255) / 255)
        func shade(_ step: Int) -> Accent { Accent(hue: hue, saturation: min(saturation, 0.72), lightness: max(0, lightness - Double(step) / 100)) }
        self = (0...100).lazy.map(shade).first { $0.contrastWithWhite >= Self.readable } ?? shade(100)
    }

    private init(hue: Double, saturation: Double, lightness: Double) {
        func channel(_ n: Double) -> Double {
            let k = (n + hue * 12).truncatingRemainder(dividingBy: 12)
            return lightness - saturation * min(lightness, 1 - lightness) * max(-1, min(k - 3, 9 - k, 1))
        }
        (red, green, blue) = (channel(0), channel(8), channel(4))
    }

    private static func hsl(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
        let high = max(r, g, b), low = min(r, g, b), range = high - low, lightness = (high + low) / 2
        guard range > 0 else { return (0, 0, lightness) }
        let hue = high == r ? (g - b) / range + (g < b ? 6 : 0) : high == g ? (b - r) / range + 2 : (r - g) / range + 4
        return (hue / 6, range / (1 - abs(2 * lightness - 1)), lightness)
    }
}
