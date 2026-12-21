import SwiftUI

struct HerLine: View {
    let form: Band.Form
    let ink: Color
    var level: () -> Double = { Band.stillLevel }
    static let size = CGSize(width: 44, height: 20)
    @Environment(\.accessibilityReduceMotion) private var isStill

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill)) { context in
            let seconds: Double? = isStill ? nil : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3_600)
            let voice = isStill ? Band.stillLevel : level()
            Canvas { canvas, size in
                Band.draw(in: canvas, form, at: seconds, level: voice, in: CGRect(origin: .zero, size: size), ink: ink)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .accessibilityHidden(true)
    }
}
