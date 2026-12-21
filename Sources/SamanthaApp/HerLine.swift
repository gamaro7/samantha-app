import SwiftUI

struct HerLine: View {
    let form: Band.Form
    let ink: Color
    var level: () -> Double = { Band.stillLevel }
    @Environment(\.accessibilityReduceMotion) private var isStill
    @Environment(\.pillSize) private var size

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill)) { context in
            let seconds: Double? = isStill ? nil : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3_600)
            let voice = isStill ? Band.stillLevel : level()
            Canvas { canvas, area in
                Band.draw(in: canvas, form, at: seconds, level: voice, in: CGRect(origin: .zero, size: area), ink: ink)
            }
        }
        .frame(width: size.space(Band.size.width), height: size.space(Band.size.height))
        .accessibilityHidden(true)
    }
}
