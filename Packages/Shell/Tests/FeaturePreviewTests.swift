import AppKit
import ComposableArchitecture
import SwiftUI
import Testing
import VortexCore

@testable import VortexPlatform
@testable import VortexShell

/// A feature's page reads its still off the main thread: the page shows the feature's symbol on its card at once, and
/// the still once it's read. The preview sits in a window off every display.
@MainActor
struct FeaturePreviewTests {
  /// A still of one colour, in a file of its own.
  func still(_ color: NSColor) throws -> URL {
    let bitmap = try #require(NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 80, pixelsHigh: 50, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    color.setFill()
    NSRect(x: 0, y: 0, width: 80, height: 50).fill()
    NSGraphicsContext.restoreGraphicsState()
    let url = FileManager.default.temporaryDirectory.appending(path: "still-\(UUID().uuidString).png")
    try #require(bitmap.representation(using: .png, properties: [:])).write(to: url)
    return url
  }

  /// The preview of `feature` at the size its page shows it.
  func preview(_ feature: FeatureDescriptor) -> some View {
    FeaturePreviewView(feature: feature).frame(width: 400, height: 250)
  }

  /// A window off every display, holding `host`.
  func offScreenWindow(_ host: NSView, size: CGSize = FeaturePreviewView.size) -> NSWindow {
    let window = NSWindow(
      contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: size),
      styleMask: .borderless,
      backing: .buffered,
      defer: false
    )
    window.contentView = host
    window.orderFrontRegardless()
    return window
  }

  /// The colour the preview shows away from its symbol and its rounded corners, as drawn now.
  func shownColor(_ host: NSView) throws -> NSColor {
    let bitmap = try picture(host)
    let scale = CGFloat(bitmap.pixelsWide) / host.bounds.width
    return try #require(bitmap.colorAt(x: Int(40 * scale), y: Int(30 * scale))?.usingColorSpace(.sRGB))
  }

  func picture(_ host: NSView) throws -> NSBitmapImageRep {
    host.layoutSubtreeIfNeeded()
    host.displayIfNeeded()
    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: bitmap)
    return bitmap
  }

  /// Where `host` shows a colour, from its top left corner, once it does; nil: nowhere for so long.
  func area(of isColor: (NSColor) -> Bool, in host: NSView, within time: Duration) async throws -> CGRect? {
    let start = ContinuousClock.now
    while ContinuousClock.now - start < time {
      if let area = try area(of: isColor, in: host) { return area }
      try await Task.sleep(for: .milliseconds(50))
    }
    // While the other suites keep the main actor busy the turn may come back only now.
    return try area(of: isColor, in: host)
  }

  /// The same as drawn now.
  func area(of isColor: (NSColor) -> Bool, in host: NSView) throws -> CGRect? {
    let (width, height) = (Int(host.bounds.width), Int(host.bounds.height))
    let picture = try #require(try picture(host).cgImage)
    var points = [UInt8](repeating: 0, count: width * height * 4)
    points.withUnsafeMutableBytes { points in
      CGContext(
        data: points.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      )?.draw(picture, in: host.bounds)
    }
    return (0..<width * height).reduce(nil) { area, index in
      let parts = points[index * 4..<index * 4 + 3].map { CGFloat($0) / 255 }
      guard isColor(NSColor(srgbRed: parts[0], green: parts[1], blue: parts[2], alpha: 1)) else { return area }
      let point = CGRect(x: index % width, y: index / width, width: 1, height: 1)
      return area?.union(point) ?? point
    }
  }

  /// The colour the preview shows once `isShown` holds of it, or after 30 s: a still takes a moment to read alone,
  /// longer while the other suites keep the main actor busy, which is free meanwhile as the reading isn't on it.
  func shownColor(_ host: NSView, once isShown: (NSColor) -> Bool) async throws -> NSColor {
    let start = ContinuousClock.now
    var shown = try shownColor(host)
    while !isShown(shown), ContinuousClock.now - start < .seconds(30) {
      try await Task.sleep(for: .milliseconds(50))
      shown = try shownColor(host)
    }
    return shown
  }

  // Colour management shifts the colours, so the tests ask which one shows, not its exact value.
  func isRed(_ color: NSColor) -> Bool {
    color.redComponent > color.greenComponent + 0.4 && color.redComponent > color.blueComponent + 0.4
  }

  func isBlue(_ color: NSColor) -> Bool {
    color.blueComponent > color.greenComponent + 0.4 && color.blueComponent > color.redComponent + 0.4
  }

  @Test
  func theStillComesAfterThePageShowsItsPlaceholder() async throws {
    let url = try still(.red)
    defer { try? FileManager.default.removeItem(at: url) }
    let feature = FeatureDescriptor(id: "music", title: "Music", symbol: "music.note", preview: FeaturePreview(still: url))
    let host = NSHostingView(rootView: preview(feature))
    let window = offScreenWindow(host)
    defer { window.orderOut(nil) }

    // The first frame: the card with the symbol, as nothing was read on the main thread.
    let first = try shownColor(host)
    #expect(!isRed(first), "the first frame shows \(first)")
    // Then the still.
    let shown = try await shownColor(host, once: isRed)
    #expect(isRed(shown), "the preview shows \(shown)")
  }

  /// With Reduce Motion, as a QA run with `--qa-reduce-motion` has it whatever macOS says, a feature that has a video
  /// shows its still instead, and never opens the video.
  @Test
  func reduceMotionShowsTheStillInsteadOfTheVideo() async throws {
    let url = try still(.red)
    defer { try? FileManager.default.removeItem(at: url) }
    let video = FileManager.default.temporaryDirectory.appending(path: "never-read-\(UUID().uuidString).mov")
    let feature = FeatureDescriptor(
      id: "music", title: "Music", symbol: "music.note", preview: FeaturePreview(video: video, still: url)
    )
    let host = NSHostingView(rootView: preview(feature).environment(\.isReduceMotionForced, true))
    let window = offScreenWindow(host)
    defer { window.orderOut(nil) }

    let shown = try await shownColor(host, once: isRed)
    #expect(isRed(shown), "the preview shows \(shown)")
  }

  /// Straight from one feature's page to another's, as the sidebar's "About <Name>" goes while a page shows: the page
  /// keeps its views, yet the second feature's preview starts with its own symbol, never the first one's still, and
  /// then shows its own still.
  @Test
  func aPageRightAfterAnotherStartsWithItsOwnPlaceholder() async throws {
    let red = try still(.red)
    let blue = try still(.blue)
    defer {
      try? FileManager.default.removeItem(at: red)
      try? FileManager.default.removeItem(at: blue)
    }
    let music = FeatureDescriptor(
      id: "music", title: "Music", symbol: "music.note", preview: FeaturePreview(still: red)
    )
    let tasks = FeatureDescriptor(
      id: "tasks", title: "Tasks", symbol: "checkmark.square", preview: FeaturePreview(still: blue)
    )
    let host = NSHostingView(rootView: preview(music))
    let window = offScreenWindow(host)
    defer { window.orderOut(nil) }
    let musicStill = try await shownColor(host, once: isRed)
    #expect(isRed(musicStill), "Music's page shows \(musicStill)")

    host.rootView = preview(tasks)
    let first = try shownColor(host)
    #expect(!isRed(first) && !isBlue(first), "the first frame of Tasks' page shows \(first)")
    let shown = try await shownColor(host, once: isBlue)
    #expect(isBlue(shown), "Tasks' page shows \(shown)")
  }

  // MARK: - The onboarding

  /// A feature's setup, blue where its page counts as an open window: elsewhere no video would play.
  struct Setup: View {
    let height: CGFloat
    @Environment(\.isWindowOpen) private var isWindowOpen
    var body: some View { Color(nsColor: isWindowOpen ? .blue : .black).frame(height: height) }
  }

  /// The onboarding's page of a feature's own step, with a setup this high.
  func stepPage(_ feature: FeatureDescriptor, setup height: CGFloat) -> OnboardingView {
    var state = OnboardingFeature.State(progress: .at(.step(feature.id)))
    state.steps = [feature.id]
    state.presentation = .flow(.window)
    return OnboardingView(store: Store(initialState: state) { OnboardingFeature() }, features: [feature]) {
      OnboardingStep(id: $0, title: feature.title, view: Setup(height: height))
    }
  }

  /// One sees what one is about to connect: the page of a feature's own step shows it too, in full above the setup. The
  /// setup's words come first, though: once both don't fit, as with an error and what to do about it, it is gone, and
  /// stays away on the next try, so that the button doesn't move under the pointer. The next step has its own.
  @Test
  func theOnboardingsStepShowsItAboveTheSetup() async throws {
    let url = try still(.red)
    defer { try? FileManager.default.removeItem(at: url) }
    let music = FeatureDescriptor(id: "music", title: "Music", symbol: "music.note", preview: FeaturePreview(still: url))
    let tasks = FeatureDescriptor(id: "tasks", title: "Tasks", symbol: "checkmark.square", preview: FeaturePreview(still: url))
    let host = NSHostingView(rootView: stepPage(music, setup: 40))
    let window = offScreenWindow(host, size: OnboardingWindowController.windowSize)
    defer { window.orderOut(nil) }
    let shown = try await area(of: isRed, in: host, within: .seconds(30))
    let film = try #require(shown)
    let setup = try #require(try area(of: isBlue, in: host))
    // As wide as the words.
    #expect(film.size == CGSize(width: 480, height: 300) && film.minX == setup.minX && film.maxY < setup.minY, "\(film) above \(setup)")

    // A little more to say: it goes on without a break, not anew from its placeholder.
    host.rootView = stepPage(music, setup: 100)
    #expect(try area(of: isRed, in: host) == film)
    for height in [300.0, 40] {
      host.rootView = stepPage(music, setup: height)
      let setup = try #require(try area(of: isBlue, in: host))
      #expect(try area(of: isRed, in: host) == nil && setup.minY == film.minY && setup.height == height, "\(setup)")
    }

    host.rootView = stepPage(tasks, setup: 40)
    #expect(try await area(of: isRed, in: host, within: .seconds(30)) == film)
    // Too long from the start: the setup stands alone at once.
    host.rootView = stepPage(music, setup: 300)
    #expect(try area(of: isBlue, in: host)?.minY == film.minY)
  }
}
