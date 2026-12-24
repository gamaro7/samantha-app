public struct Timekeeper: Sendable {
    public let now: @Sendable () -> ContinuousClock.Instant
    public let sleep: @Sendable (Duration) async throws -> Void

    public init(now: @escaping @Sendable () -> ContinuousClock.Instant, sleep: @escaping @Sendable (Duration) async throws -> Void) {
        (self.now, self.sleep) = (now, sleep)
    }

    public init(now: @escaping @Sendable () -> ContinuousClock.Instant = { .now }) {
        self.init(now: now) { try await Task.sleep(for: $0) }
    }
}
