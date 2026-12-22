import SwiftUI
import VortexCore
import VortexPlatform

/// The one who waits at the notch for the answer: a stand-in, a white dot with two eyes, until the real one moves in.
struct NotchBuddyView: View {
  enum Mood: CaseIterable, Sendable {
    case waiting, asleep, worried, glad
  }

  let mood: Mood
  /// Where it looks: −1…1 on both axes, y down.
  var gaze = CGVector.zero
  let height: CGFloat
  /// False sends it behind the edge it stands on.
  var isOut = true
  /// Grows by one each time it stirs: it blinks.
  var stirs = 0
  @State private var isBlinking = false
  @Environment(\.reduceMotion) private var reduceMotion

  var body: some View {
    let isShut = isBlinking || mood == .asleep || mood == .glad
    Circle()
      .fill(VortexColor.notchText)
      .overlay {
        HStack(spacing: height * 0.18) {
          ForEach(0..<2, id: \.self) { _ in
            Capsule()
              .fill(VortexColor.notch)
              .frame(width: height * 0.15, height: height * (isShut ? 0.06 : mood == .worried ? 0.34 : 0.24))
          }
        }
        .offset(x: gaze.dx * height * 0.16, y: gaze.dy * height * 0.16)
      }
      .frame(width: height, height: height)
      .offset(y: isOut || reduceMotion ? 0 : height)
      .opacity(isOut ? 1 : 0)
      // It comes from behind the edge, a little too high at first.
      .mask(alignment: .bottom) { Rectangle().frame(width: height * 2, height: height * 2) }
      .animation(isOut ? .spring(response: 0.3, dampingFraction: 0.65).delay(CardMotion.buddyDelay) : CardMotion.rowOut, value: isOut)
      .animation(.spring(response: 0.25, dampingFraction: 1), value: gaze)
      .animation(.easeOut(duration: 0.1), value: mood)
      .onChange(of: stirs) {
        withAnimation(.easeOut(duration: 0.06)) { isBlinking = true } completion: {
          withAnimation(.easeOut(duration: 0.1)) { isBlinking = false }
        }
      }
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }
}
