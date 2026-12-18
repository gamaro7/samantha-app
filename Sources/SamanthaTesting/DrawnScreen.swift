public enum DrawnScreen {
    public struct Box: Sendable {
        public let x: Int, y: Int, width: Int, height: Int
        public init(x: Int, y: Int, width: Int, height: Int) { (self.x, self.y, self.width, self.height) = (x, y, width, height) }
        public func contains(x: Int, y: Int) -> Bool {
            (self.x...self.x + width).contains(x) && (self.y...self.y + height).contains(y)
        }
    }

    public static let width = 1_280, height = 800
    public static let green = Box(x: 890, y: 560, width: 180, height: 56)
    public static let red = Box(x: 210, y: 560, width: 180, height: 56)
}
