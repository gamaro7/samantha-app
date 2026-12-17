import Foundation

/// A profile's one colour, in a shade that can be read on light and on dark backgrounds.
public struct Accent: Equatable, Sendable {
    public struct RGB: Equatable, Sendable {
        public let red: Double, green: Double, blue: Double

        /// Relative luminance, as WCAG defines it.
        var luminance: Double {
            func linear(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        }

        public func contrast(with other: RGB) -> Double {
            let (a, b) = (luminance, other.luminance)
            return (max(a, b) + 0.05) / (min(a, b) + 0.05)
        }
    }

    public static let lightBackground = RGB(red: 1, green: 1, blue: 1)
    public static let darkBackground = RGB(red: 0.165, green: 0.176, blue: 0.184)

    public let onLight: RGB
    public let onDark: RGB

    /// `#RRGGBB`, as in a profile.
    public init(_ hex: String) {
        let value = Int(hex.dropFirst(), radix: 16) ?? 0
        let (hue, saturation, lightness) = Self.hsl(
            Double(value >> 16 & 255) / 255, Double(value >> 8 & 255) / 255, Double(value & 255) / 255)
        func shade(_ saturation: Double, _ step: Double, _ background: RGB, _ needed: Double) -> RGB {
            var lightness = lightness
            while true {
                let color = Self.rgb(hue, saturation, lightness)
                if color.contrast(with: background) >= needed || !(0...1).contains(lightness + step) { return color }
                lightness += step
            }
        }
        // Full saturation turns harsh once it is darkened.
        onLight = shade(min(saturation, 0.72), -0.01, Self.lightBackground, 4.5)
        onDark = shade(saturation, 0.01, Self.darkBackground, 6)
    }

    private static func hsl(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
        let high = max(r, g, b), low = min(r, g, b), range = high - low, lightness = (high + low) / 2
        guard range > 0 else { return (0, 0, lightness) }
        let hue = high == r ? (g - b) / range + (g < b ? 6 : 0) : high == g ? (b - r) / range + 2 : (r - g) / range + 4
        return (hue / 6, range / (1 - abs(2 * lightness - 1)), lightness)
    }

    private static func rgb(_ hue: Double, _ saturation: Double, _ lightness: Double) -> RGB {
        func channel(_ n: Double) -> Double {
            let k = (n + hue * 12).truncatingRemainder(dividingBy: 12)
            return lightness - saturation * min(lightness, 1 - lightness) * max(-1, min(k - 3, 9 - k, 1))
        }
        return RGB(red: channel(0), green: channel(8), blue: channel(4))
    }
}
