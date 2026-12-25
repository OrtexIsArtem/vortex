import ComposableArchitecture
import SwiftUI
import VortexCore
import VortexPlatform

/// Welcome: a galaxy bursts out of a spark from the notch (`WelcomeGalaxy`), and "Vortex", the text and the button fade
/// in. The eyes in its heart follow the pointer. The click on the button takes all of it back into the notch, and then the
/// next page comes. A dark backdrop in both appearances. With Reduce Motion it is one still picture.
struct WelcomePage: View {
  let store: StoreOf<OnboardingFeature>
  @Environment(\.reduceMotion) private var reduceMotion
  @State private var show = WelcomeShow()
  @State private var showsTitle = false
  @State private var showsText = false
  @State private var showsButton = false
  @State private var isLeaving = false
  @State private var isSeen = true

  var body: some View {
    ZStack(alignment: .top) {
      // Dark in both appearances, up to the window's top edge.
      Color(white: 0.035)
        .ignoresSafeArea()
      // The notch hangs from the window's top edge.
      TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion || !isSeen)) { timeline in
        let moment = reduceMotion ? .init(at: 12) : show.moment(at: timeline.date, isLeaving: isLeaving)
        Canvas { canvas, size in moment.draw(in: canvas, size) }
      }
      .frame(height: 340)
      .ignoresSafeArea(edges: .top)
      .accessibilityHidden(true)
      VStack(spacing: 0) {
        Spacer(minLength: 0)
        Text(verbatim: "Vortex")
          .font(.system(size: 46, weight: .thin))
          .foregroundStyle(Color.white)
          .opacity(showsTitle && !isLeaving ? 1 : 0)
        VStack(spacing: 8) {
          Text("Vortex lives in your notch: a timer, a shelf for files, clipboard history, tasks and keys for Claude.", bundle: .module)
          Text("To make every part work, give it a few permissions. It takes a minute.", bundle: .module)
          Text("On a Mac without a notch, Vortex lives in the menu bar.", bundle: .module)
            .foregroundStyle(Color.white.opacity(0.45))
        }
        .font(.system(size: 13.5))
        .foregroundStyle(Color.white.opacity(0.7))
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 64)
        .padding(.top, 14)
        .opacity(showsText && !isLeaving ? 1 : 0)
        Button(action: leave) {
          Text("Get started", bundle: .module)
            .foregroundStyle(Color.black)
        }
        .buttonStyle(WelcomeButtonStyle())
        .keyboardShortcut(.defaultAction)
        .onHover { show.isOnButton = $0 }
        .padding(.top, 30)
        .padding(.bottom, 56)
        .opacity(showsButton && !isLeaving ? 1 : 0)
        .disabled(!showsButton || isLeaving)
      }
    }
    .environment(\.colorScheme, .dark)
    // From the window's top left corner, as the galaxy is drawn.
    .onContinuousHover(coordinateSpace: .global) { phase in
      if case let .active(place) = phase {
        show.movePointer(to: CGPoint(x: place.x - OnboardingWindowController.windowSize.width / 2, y: place.y))
      } else {
        show.movePointer(to: nil)
      }
    }
    // Behind other windows, on another Space and with the screen locked the galaxy stands still.
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { change in
      if let window = change.object as? OnboardingWindow { isSeen = window.occlusionState.contains(.visible) }
    }
    // It tells of changes alone: of a window that came up behind the lock screen nobody hears that it isn't seen. There
    // the galaxy begins anew once it is.
    .task {
      guard (try? await Task.sleep(for: .seconds(5))) != nil, isSeen, !OnboardingWindowController.shared.isSeen else { return }
      (isSeen, show) = (false, WelcomeShow())
    }
    .onAppear(perform: play)
    .task(id: isLeaving) {
      guard isLeaving, (try? await Task.sleep(for: .seconds(0.85))) != nil else { return }
      store.send(.getStartedTapped)
      // Should this page stay after all, it is whole again.
      isLeaving = false
    }
  }

  private func play() {
    guard !reduceMotion else {
      showsTitle = true
      showsText = true
      showsButton = true
      return
    }
    withAnimation(.easeOut(duration: 0.6).delay(1.5)) { showsTitle = true }
    withAnimation(.easeOut(duration: 0.6).delay(1.9)) { showsText = true }
    withAnimation(.easeOut(duration: 0.5).delay(2.3)) { showsButton = true }
  }

  private func leave() {
    if reduceMotion {
      store.send(.getStartedTapped)
    } else {
      withAnimation(.easeOut(duration: 0.3)) { isLeaving = true }
    }
  }
}

/// What the galaxy keeps from frame to frame: its own time, and where the eyes look, which comes after the pointer as on a
/// spring.
@MainActor
final class WelcomeShow {
  var isOnButton = false
  /// Where the pointer is, as the galaxy counts, and since when.
  private var pointer: (place: CGPoint, since: Double)?
  private(set) var time = 0.0
  private(set) var look = SIMD2<Double>.zero
  private var speed = SIMD2<Double>.zero
  private var glad = 0.0
  /// When the button was clicked.
  private var left: Double?
  private var lastFrame: Date?

  func movePointer(to place: CGPoint?) {
    if place != pointer?.place { pointer = place.map { ($0, time) } }
  }

  func moment(at date: Date, isLeaving: Bool) -> WelcomeGalaxy.Moment {
    goOn(to: date)
    left = isLeaving ? left ?? time : nil
    return WelcomeGalaxy.Moment(at: time, look: look, glad: glad, away: left.map { time - $0 })
  }

  func goOn(to date: Date) {
    // While no frame comes, as when the Mac is busy or the window out of sight, nothing of it is missed.
    let step = min(max(date.timeIntervalSince(lastFrame ?? date), 0), 0.05)
    lastFrame = date
    time += step
    // A pointer at rest is of no interest any more after a while.
    let atPointer = pointer.flatMap { time - $0.since < 3 ? WelcomeGalaxy.look(at: $0.place) : nil }
    let target = isOnButton ? SIMD2(0, 1) : atPointer ?? WelcomeGalaxy.idleLook(at: time)
    speed += ((target - look) * 190 - speed * 21) * step
    look += speed * step
    glad += ((isOnButton ? 1 : 0) - glad) * min(1, 16 * step)
  }
}

/// The white capsule on the dark backdrop: the page's one main button.
private struct WelcomeButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 14, weight: .semibold))
      .padding(.horizontal, 26)
      .frame(height: 40)
      .background(Capsule().fill(Color.white))
      .opacity(configuration.isPressed ? 0.8 : 1)
      .contentShape(Capsule())
  }
}
