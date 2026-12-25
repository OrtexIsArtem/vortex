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
      func isThere(_ place: CGPoint) -> Bool {
        for x in Int(place.x / 4) - 1...Int(place.x / 4) + 1 {
          for y in Int(place.y / 4) - 1...Int(place.y / 4) + 1 {
            for dot in there[SIMD2(x, y)] ?? [] where hypot(dot.x - place.x, dot.y - place.y) < 4 { return true }
          }
        }
        return false
      }
      let holes = WelcomeGalaxy.shared.eyes.filter { !isThere(moment.places.place(of: $0)) }
      #expect(holes.isEmpty, "at \(time) s")
    }
  }

  /// Along the arms they come no faster than the stars go, which make about a hundred points a second.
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

  /// The click takes the running galaxy along; should the page stay after all, it is whole again.
  @Test @MainActor
  func theClickTakesTheGalaxyAlong() {
    let show = WelcomeShow()
    var date = Date.now
    func moment(after seconds: Double, isLeaving: Bool) -> Moment {
      for _ in 0..<Int(seconds * 60) {
        date += 1.0 / 60
        show.goOn(to: date)
      }
      return show.moment(at: date, isLeaving: isLeaving)
    }
    #expect(!isEmpty(moment(after: 5, isLeaving: false)))
    #expect(!isEmpty(moment(after: 0, isLeaving: true)))
    #expect(isEmpty(moment(after: 0.9, isLeaving: true)))
    #expect(!isEmpty(moment(after: 0, isLeaving: false)))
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

/// The page itself, in a window off the displays. One at a time, and still wherever it can be: a page that plays takes much
/// of the main thread from the tests beside it.
@MainActor
@Suite(.serialized)
struct WelcomePageTests {
  /// The window with the page, and what the page has asked for.
  @MainActor
  final class Shown {
    let window: NSWindow
    let asked = CallLog()
    private let size = OnboardingWindowController.windowSize

    init(reduceMotion: Bool = false) {
      var state = OnboardingFeature.State(progress: OnboardingProgress())
      state.presentation = .flow(.window)
      let store = StoreOf<OnboardingFeature>(initialState: state) { [asked] in
        Reduce { _, action in
          if case .getStartedTapped = action { asked.record("next page") }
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

    /// macOS tells that something about a window's being seen has changed. None of a test's is ever seen.
    func hide(_ window: NSWindow) {
      NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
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

    /// Beside the other tests the main thread may be busy for a minute.
    func moves() async throws -> Bool {
      let began = ContinuousClock.now, first = try picture()
      while try picture() == first, began.duration(to: .now) < .seconds(300) { try await Task.sleep(for: .milliseconds(20)) }
      return try picture() != first
    }

    /// On a busy machine a last frame may still be on its way.
    func standsStill() async throws -> Bool {
      var last = try picture()
      for _ in 0..<20 {
        try await Task.sleep(for: .milliseconds(200))
        let now = try picture()
        if now == last { return true }
        last = now
      }
      return false
    }
  }

  /// "Get started" takes the galaxy back into the notch, and only then asks for the next page. With Reduce Motion nothing
  /// moves, so nobody waits.
  @Test(arguments: [false, true])
  func theNextPageComesAfterTheGalaxyHasGone(reduceMotion: Bool) async throws {
    let page = Shown(reduceMotion: reduceMotion)
    defer { page.window.close() }
    page.hide(OnboardingWindow(content: EmptyView()))
    let clicked = ContinuousClock.now
    try page.click()
    #expect(page.asked.all.isEmpty != reduceMotion)
    #expect(await page.asked.next(timeout: .seconds(300)) == "next page")
    if !reduceMotion { #expect(clicked.duration(to: .now) >= .seconds(0.85)) }
    #expect(page.asked.untaken.isEmpty)
  }

  /// Behind other windows it costs nothing.
  @Test
  func theGalaxyStandsStillOutOfSight() async throws {
    let page = Shown()
    defer { page.window.close() }
    #expect(try await page.moves())
    // Only the onboarding's own window counts.
    page.hide(page.window)
    #expect(try await page.moves())
    page.hide(OnboardingWindow(content: EmptyView()))
    #expect(try await page.standsStill())
  }

  /// With Reduce Motion the whole galaxy is there at once, and never moves.
  @Test
  func withReduceMotionItIsAStillPicture() async throws {
    let page = Shown(reduceMotion: true)
    defer { page.window.close() }
    let picture = try page.picture(), bitmap = try #require(NSBitmapImageRep(data: picture)), data = try #require(bitmap.bitmapData)
    let light = UnsafeBufferPointer(start: data, count: bitmap.bytesPerPlane).count { $0 > 150 && $0 < 255 }
    #expect(light > 5_000, "\(light) points of light")
    #expect(try await page.standsStill())
  }
}
