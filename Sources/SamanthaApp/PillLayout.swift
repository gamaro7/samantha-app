import SwiftUI

enum PillSize: String, Codable, CaseIterable {
    case small, large

    var name: String { rawValue.capitalized }
    func space(_ points: Double) -> Double { self == .large ? points : (points / 1.41).rounded() }
    func text(_ points: Double) -> Double { self == .large ? points : (points / 1.19).rounded() }
}

enum PillPlace: String, Codable, CaseIterable {
    case topLeft, top, topRight, bottomLeft, bottom, bottomRight

    var name: String {
        switch self {
        case .topLeft: "Top left"
        case .top: "Top center"
        case .topRight: "Top right"
        case .bottomLeft: "Bottom left"
        case .bottom: "Bottom center"
        case .bottomRight: "Bottom right"
        }
    }

    var isTop: Bool { alignment.vertical == .top }

    var alignment: Alignment {
        switch self {
        case .topLeft: .topLeading
        case .top: .top
        case .topRight: .topTrailing
        case .bottomLeft: .bottomLeading
        case .bottom: .bottom
        case .bottomRight: .bottomTrailing
        }
    }
}

extension EnvironmentValues {
    @Entry var pillSize = PillSize.large
}
