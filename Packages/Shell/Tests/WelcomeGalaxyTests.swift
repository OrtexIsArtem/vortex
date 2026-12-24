import AppKit
import ComposableArchitecture
import SwiftUI
import Testing
import VortexPlatform

@testable import VortexShell

/// The first page's galaxy in numbers. Its pictures are for the eye.
struct WelcomeGalaxyTests {
  typealias Moment = WelcomeGalaxy.Moment

  private func isEmpty(_ moment: Moment) -> Bool {
    [moment.back, moment.front, moment.loose, moment.eyes].allSatisfy(\.isEmpty)
  }

  @Test
  func itBeginsWithTheSparkAlone() {
    #expect(isEmpty(Moment(at: 0.5)))
    #expect(!isEmpty(Moment(at: 0.6)))
  }

  /// Wherever the pointer is, on the button too, only the eyes change.
  @Test(arguments: [1, 3.5, 8, 9.1, 30])
  func theGalaxyMindsNobody(time: Double) {
    let calm = Moment(at: time, look: .zero), busy = Moment(at: time, look: SIMD2(1, -1), glad: 1)
    #expect(calm.back == busy.back && calm.front == busy.front)
    #expect(calm.eyes != busy.eyes)
  }

  /// Dots go from the eyes and come to them all the time, and yet there is never a hole in them.
  @Test
  func theEyesKeepTheirShape() {
    for time in stride(from: 3, to: 48, by: 0.7) {
      let moment = Moment(at: time)
      var there: [SIMD2<Int>: [CGPoint]] = [:]
      for dot in moment.eyes.dots.joined() {
        there[SIMD2(Int(dot.midX / 4), Int(dot.midY / 4)), default: []].append(CGPoint(x: dot.midX, y: dot.midY))
      }
      let holes = WelcomeGalaxy.shared.eyes.count { dot in
        let place = moment.places.place(of: dot), cell = SIMD2(Int(place.x / 4), Int(place.y / 4))
        let near = (-1...1).flatMap { x in (-1...1).flatMap { y in there[cell &+ SIMD2(x, y)] ?? [] } }
        return !near.contains { hypot($0.x - place.x, $0.y - place.y) < 4 }
      }
      #expect(holes == 0, "at \(time) s")
    }
  }

  /// Nothing in the middle hurries more than the galaxy, whose stars make up to a hundred points a second.
  @Test
  func theDotsComeToTheEyesCalmly() {
    let places = WelcomeGalaxy.EyePlaces(look: .zero, shut: 0, smile: 0, stretch: 1)
    var speeds: [Double] = []
    for time in stride(from: 6, to: 40, by: 1.7) {
      for dot in WelcomeGalaxy.shared.eyes {
        let place = places.place(of: dot)
        guard let now = dot.inward(at: time, to: place), let next = dot.inward(at: time + 0.02, to: place), next.gone > now.gone
        else { continue }
        speeds.append(hypot(next.point.x - now.point.x, next.point.y - now.point.y) / 0.02)
      }
    }
    #expect(speeds.count > 1_000)
    #expect(speeds.allSatisfy { $0 < 100 }, "the fastest makes \(speeds.max() ?? 0)")
  }

  /// No two things ever touch each other, nor one of them the eyes.
  @Test
  func theThingsKeepApart() {
    for time in stride(from: 26, to: 48, by: 0.1) {
      let next = WelcomeGalaxy.next(at: time)
      let things = (next..<next + 5).map { WelcomeGalaxy.thing($0, at: time) }.filter { $0.gone > 0.05 }.map(\.spot)
      for (index, one) in things.enumerated() {
        #expect(abs(one.x) > 60 + 17 * one.scale || abs(one.y - WelcomeGalaxy.middle) > 42 + 17 * one.scale)
        for other in things[..<index] {
          #expect(max(abs(one.x - other.x), abs(one.y - other.y)) > 17 * (one.scale + other.scale))
        }
      }
    }
  }

  /// By the time the next page comes, 0.85 s after the click, all of it is in the notch.
  @Test(arguments: [2.4, 8.4, 9.2])
  func theClickTakesAllOfItIntoTheNotch(time: Double) {
    #expect(!isEmpty(Moment(at: time + 0.4, away: 0.4)))
    #expect(isEmpty(Moment(at: time + 0.85, away: 0.85)))
  }

  // MARK: From frame to frame

  /// The Mac may be busy as Vortex starts for the first time.
  @Test @MainActor
  func nothingIsMissedWhileNoFrameComes() {
    let show = WelcomeShow(), start = Date.now
    show.goOn(to: start)
    #expect(show.time == 0)
    show.goOn(to: start + 60)
    #expect(show.time > 0 && show.time < 0.1)
  }

  @Test @MainActor
  func theEyesFollowThePointerUntilItRests() {
    let show = WelcomeShow(), left = CGPoint(x: -270, y: WelcomeGalaxy.middle)
    var date = Date.now
    func look(after seconds: Double) -> SIMD2<Double> {
      for _ in 0..<Int(seconds * 60) {
        date += 1.0 / 60
        show.goOn(to: date)
      }
      return show.look
    }
    // At 5 s they look ahead by themselves, at 9 s at what bursts on the right.
    #expect(abs(look(after: 5).x) < 0.1)
    show.movePointer(to: left)
    #expect(look(after: 0.02).x > -0.5)
    #expect(look(after: 0.7).x < -0.9)
    #expect(look(after: 1.8).x < -0.9)
    // The same place again is no movement: three seconds after the last one they look about again.
    show.movePointer(to: left)
    #expect(look(after: 1.5).x > 0.5)
    show.isOnButton = true
    #expect(look(after: 0.7).y > 0.9)
  }
}

/// The page itself, in a window off the displays.
@MainActor
struct WelcomePageTests {
  /// The window with the page, and how often it has asked for the next one.
  @MainActor
  final class Shown {
    let window: NSWindow
    let asked = LockIsolated(0)
    private let size = OnboardingWindowController.windowSize

    init(reduceMotion: Bool = false) {
      var state = OnboardingFeature.State(progress: OnboardingProgress())
      state.presentation = .flow(.window)
      let store = StoreOf<OnboardingFeature>(initialState: state) { [asked] in
        Reduce { _, action in
          if case .getStartedTapped = action { asked.withValue { $0 += 1 } }
          return .none
        }
      }
      let frame = CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: size)
      window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
      window.isReleasedWhenClosed = false
      let page = WelcomePage(store: store).frame(width: size.width, height: size.height)
      window.contentView = NSHostingView(rootView: page.environment(\.isReduceMotionForced, reduceMotion))
      window.orderFrontRegardless()
      window.contentView?.layoutSubtreeIfNeeded()
    }

    func click() throws {
      for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        let click = NSEvent.mouseEvent(
          with: type, location: CGPoint(x: size.width / 2, y: 76), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        )
        window.sendEvent(try #require(click))
      }
    }

    /// The galaxy alone: the words below it come by themselves.
    func picture() throws -> Data {
      let view = try #require(window.contentView), area = CGRect(x: 0, y: 0, width: size.width, height: 300)
      let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: area))
      view.cacheDisplay(in: area, to: bitmap)
      return try #require(bitmap.tiffRepresentation)
    }
  }

  /// "Get started" takes the galaxy back into the notch, and only then asks for the next page. With Reduce Motion nothing
  /// moves, so nobody waits.
  @Test(arguments: [false, true])
  func theNextPageComesAfterTheGalaxyHasGone(reduceMotion: Bool) async throws {
    let page = Shown(reduceMotion: reduceMotion), clicked = ContinuousClock.now
    defer { page.window.close() }
    try page.click()
    #expect(page.asked.value == (reduceMotion ? 1 : 0))
    while page.asked.value == 0, clicked.duration(to: .now) < .seconds(10) { try await Task.sleep(for: .milliseconds(20)) }
    #expect(page.asked.value == 1)
    if !reduceMotion { #expect(clicked.duration(to: .now) >= .seconds(0.85)) }
  }

  /// Behind other windows it costs nothing.
  @Test
  func theGalaxyStandsStillOutOfSight() async throws {
    let page = Shown(), began = ContinuousClock.now, first = try page.picture()
    defer { page.window.close() }
    while try page.picture() == first, began.duration(to: .now) < .seconds(10) { try await Task.sleep(for: .milliseconds(20)) }
    #expect(try page.picture() != first, "it moves while it is seen")
    // Never ordered in, so macOS says nobody sees it.
    let hidden = OnboardingWindow(content: EmptyView())
    NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: hidden)
    try await Task.sleep(for: .milliseconds(100))
    let stopped = try page.picture()
    try await Task.sleep(for: .milliseconds(300))
    #expect(try page.picture() == stopped)
  }
}
