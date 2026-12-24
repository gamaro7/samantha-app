public enum Silence {
    static let limit: Float = 0.01

    public static func lead(_ samples: [Float]) -> Int { samples.firstIndex { abs($0) > limit } ?? samples.count }

    public static func trimmingLead(_ samples: [Float], keep: Int) -> [Float] {
        let lead = lead(samples)
        return lead == samples.count ? [] : Array(samples[max(0, lead - keep)...])
    }
}

public struct SilenceWatch: Sendable {
    public private(set) var isSilent = false
    private let limit: Int
    private var empty = 0

    public init(limit: Int) { self.limit = limit }

    public mutating func changes(with samples: [Float]) -> Bool {
        let wasSilent = isSilent
        empty = samples.allSatisfy { $0 == 0 } ? empty + samples.count : 0
        isSilent = empty >= limit
        return isSilent != wasSilent
    }
}
