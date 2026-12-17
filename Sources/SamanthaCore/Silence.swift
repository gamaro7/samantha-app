/// Finds where sound begins.
public enum Silence {
    /// Quieter than this is breath or hiss, not speech. Her voices peak at 0.3 to 0.9.
    static let limit: Float = 0.01

    /// How many samples come before the first sound. All of them when there is none.
    public static func lead(_ samples: [Float]) -> Int { samples.firstIndex { abs($0) > limit } ?? samples.count }

    /// Without the silence at the start, but with the last `keep` samples of it, so the first sound isn't clipped.
    public static func trimmingLead(_ samples: [Float], keep: Int) -> [Float] {
        let lead = lead(samples)
        return lead == samples.count ? [] : Array(samples[max(0, lead - keep)...])
    }
}
