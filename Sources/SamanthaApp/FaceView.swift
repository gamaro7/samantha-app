import SamanthaCore
import SwiftUI

@MainActor @Observable
package final class FaceScene {
    var strip: CGFloat?
    var isBlack = false
    var ground = Color.black
}

package struct FaceView: View {
    let scene: FaceScene
    let pill: () -> Pill?
    let level: @Sendable () -> Double

    package init(_ scene: FaceScene, pill: @escaping () -> Pill?, level: @escaping @Sendable () -> Double = { Band.stillLevel }) { (self.scene, self.pill, self.level) = (scene, pill, level) }

    package var body: some View {
        let pill = pill()
        ZStack {
            Color.black.opacity(scene.isBlack ? 1 : 0)
            if !scene.isBlack {
                if let strip = scene.strip {
                    HStack(spacing: 18) {
                        FaceLine(form: pill?.form, level: level).frame(width: 150, height: min(62, strip - 12))
                        if let pill { FaceWords(pill: pill, size: 20, lines: 2) }
                    }
                    .padding(.horizontal, 60)
                    .frame(height: strip)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .transition(.opacity)
                } else {
                    VStack(spacing: 32) {
                        FaceLine(form: pill?.form, level: level).frame(width: 480, height: 216)
                        ZStack(alignment: .top) {
                            Color.clear
                            if let pill { FaceWords(pill: pill, size: 28, lines: 6) }
                        }
                        .frame(maxWidth: 900, maxHeight: 220)
                    }
                    .padding(.top, 220)
                    .transition(.opacity)
                }
            }
        }
        .foregroundStyle(.white)
        .animation(.easeInOut(duration: 0.45), value: pill?.form)
        .animation(.easeInOut(duration: 0.45), value: scene.isBlack)
        .ignoresSafeArea()
    }
}

private struct FaceWords: View {
    let pill: Pill
    let size: Double
    let lines: Int

    var body: some View {
        VStack(spacing: size / 3) {
            if !pill.text.isEmpty { pill.text.shown.lineLimit(lines).truncationMode(.head) }
            if let detail = pill.question.map({ $0.needsHand ? "Move the mouse or press a key to answer this at the Mac" : "Say yes or no" }) ?? pill.detail { Text(detail).font(.system(size: size * 0.64)).opacity(0.78) }
        }
        .font(.system(size: size, weight: .medium))
        .multilineTextAlignment(.center)
        .id(pill.message)
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.25), value: pill.message)
    }
}

private struct FaceLine: View {
    let form: Band.Form?
    let level: @Sendable () -> Double

    var body: some View {
        ZStack {
            if let form { HerDrawing(form: form, level: level).id(form).transition(.opacity) } else { rest.transition(.opacity) }
        }
        .animation(.easeInOut(duration: 0.45), value: form)
    }

    private var rest: some View {
        GeometryReader { area in HerAtRest(size: area.size).position(x: area.size.width / 2, y: area.size.height / 2) }
    }
}

struct FacePreview: View {
    let profile: Profile
    private static let size = CGSize(width: 96, height: 60)

    var body: some View {
        let ground = Color(nsColor: Backdrop.color(profile.accentColor))
        FaceLine(form: nil, level: { 0 })
            .frame(width: Self.size.width * 0.72, height: Self.size.height * 0.54)
            .frame(width: Self.size.width, height: Self.size.height)
            .background(ground, in: .rect(cornerRadius: 6))
            .accessibilityHidden(true)
    }
}
