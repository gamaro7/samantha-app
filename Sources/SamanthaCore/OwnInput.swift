import CoreGraphics

public enum OwnInput {
    public static let mark: Int64 = 0x53_414D_414E

    public static func post(_ event: CGEvent?) {
        event?.setIntegerValueField(.eventSourceUserData, value: mark)
        event?.post(tap: .cghidEventTap)
    }
}
