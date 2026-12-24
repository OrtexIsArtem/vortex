import AppKit
import ComposableArchitecture
import Testing

@testable import VortexPlatform

/// Reads and writes a private pasteboard, never the one the user copies to. One pasteboard for all tests,
/// so runs do not pile up pasteboards in the system; hence one test at a time.
@MainActor
@Suite(.serialized)
struct PasteboardFormatTests {
  let pasteboard = NSPasteboard(name: NSPasteboard.Name("io.github.ortexisartem.vortex.tests"))

  var content: PasteboardContent? {
    PasteboardFormat.content(of: pasteboard, types: pasteboard.types ?? [])
  }

  static let png: Data = {
    let image = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    return image.representation(using: .png, properties: [:])!
  }()

  @Test
  func textIsKeptAsItIs() {
    pasteboard.clearContents()
    pasteboard.setString("  SELECT *\nFROM orders  ", forType: .string)
    #expect(content == .text("  SELECT *\nFROM orders  "))
  }

  @Test
  func aLoneWebAddressIsALink() {
    pasteboard.clearContents()
    pasteboard.setString(" https://github.com/OrtexIsArtem/vortex \n", forType: .string)
    #expect(content == .link(URL(string: "https://github.com/OrtexIsArtem/vortex")!))
  }

  @Test
  func textAroundAnAddressStaysText() {
    pasteboard.clearContents()
    pasteboard.setString("see https://example.com", forType: .string)
    #expect(content == .text("see https://example.com"))
  }

  @Test
  func blankTextIsSkipped() {
    pasteboard.clearContents()
    pasteboard.setString(" \n ", forType: .string)
    #expect(content == nil)
  }

  @Test
  func filesComeBeforeTheirIconAndName() {
    let file = URL(fileURLWithPath: "/tmp/Vortex-1.4.2.ipa")
    pasteboard.clearContents()
    pasteboard.writeObjects([file as NSURL])
    pasteboard.setString("Vortex-1.4.2.ipa", forType: .string)
    pasteboard.setData(Self.png, forType: .png)
    #expect(content == .files([file]))
  }

  @Test
  func anImageCopiedWithItsAddressIsAnImage() {
    pasteboard.clearContents()
    pasteboard.setData(Self.png, forType: .png)
    pasteboard.setString("https://example.com/cat.png", forType: .string)
    #expect(content == .image(Self.png))
  }

  @Test
  func tiffImagesBecomePNG() throws {
    let tiff = try #require(NSBitmapImageRep(data: Self.png)?.tiffRepresentation)
    pasteboard.clearContents()
    pasteboard.setData(tiff, forType: .tiff)
    guard case let .image(png) = content else {
      Issue.record("Expected an image")
      return
    }
    #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
  }

  @Test
  func transientCopiesAreSkipped() {
    for type in PasteboardFormat.transientTypes {
      pasteboard.clearContents()
      pasteboard.setString("snippet", forType: .string)
      pasteboard.setData(Data(), forType: type)
      #expect(PasteboardFormat.read(pasteboard) == nil)
    }
  }

  @Test
  func concealedCopiesAreMarked() {
    for type in PasteboardFormat.concealedTypes {
      pasteboard.clearContents()
      pasteboard.setString("hunter2", forType: .string)
      pasteboard.setData(Data(), forType: type)
      #expect(PasteboardFormat.read(pasteboard)?.isConcealed == true)
    }
  }

  @Test
  func whatVortexWritesReadsBackWithItsMarkersAndIsRecognized() {
    let terminal = AppInfo(bundleID: "com.apple.Terminal", name: "Terminal")
    for written in [
      PasteboardContent.text("hello"),
      .link(URL(string: "https://example.com/a?b=c")!),
      .files([URL(fileURLWithPath: "/tmp/a.zip"), URL(fileURLWithPath: "/tmp/b.dmg")]),
      .image(Self.png),
    ] {
      PasteboardFormat.write(written, isConcealed: true, source: terminal, to: pasteboard)
      #expect(content == written)
      #expect(PasteboardFormat.read(pasteboard)?.isConcealed == true)
      #expect(pasteboard.string(forType: PasteboardFormat.sourceType) == terminal.bundleID)
      #expect(PasteboardFormat.isOwnWrite(pasteboard, changeCount: pasteboard.changeCount))
    }
    pasteboard.clearContents()
    #expect(!PasteboardFormat.isOwnWrite(pasteboard, changeCount: pasteboard.changeCount))
  }

  @Test
  func imagesOfferTIFFOnRequest() throws {
    PasteboardFormat.write(.image(Self.png), isConcealed: false, source: nil, to: pasteboard)
    let tiff = try #require(pasteboard.data(forType: .tiff))
    #expect(NSBitmapImageRep(data: tiff)?.pixelsWide == 2)
  }

  /// What Vortex copies for the user, such as text it read off the screen, isn't its own write: the watcher reports it
  /// as it reports a copy in another app, so Clipboard's history keeps it, marked with the app it came from and hidden
  /// when it is a secret.
  @Test(.timeLimit(.minutes(1)))
  func aCopyForTheUserIsReportedAsACopy() async {
    pasteboard.clearContents()
    pasteboard.setString("before", forType: .string)
    let (copies, continuation) = AsyncStream.makeStream(of: PasteboardCopy.self)
    let watcher = PasteboardWatcher(pasteboard: pasteboard) { continuation.yield($0) }
    watcher.start()
    defer { watcher.stop() }
    try? await Task.sleep(for: .milliseconds(100))
    let textEdit = AppInfo(bundleID: "com.apple.TextEdit", name: "TextEdit")
    PasteboardFormat.write(.text("Fix the pay button"), isConcealed: false, source: textEdit, to: pasteboard, isUserCopy: true)
    #expect(!PasteboardFormat.isOwnWrite(pasteboard, changeCount: pasteboard.changeCount))
    #expect(pasteboard.string(forType: PasteboardFormat.sourceType) == "com.apple.TextEdit")
    var iterator = copies.makeAsyncIterator()
    let copy = await iterator.next()
    #expect(copy?.content == .text("Fix the pay button"))
    #expect(copy?.source?.bundleID == "com.apple.TextEdit")
    #expect(copy?.isConcealed == false)

    try? await Task.sleep(for: .milliseconds(100))
    PasteboardFormat.write(.text("WIFI:S:Office;T:WPA;P:hunter22;;"), isConcealed: true, source: nil, to: pasteboard, isUserCopy: true)
    #expect(pasteboard.string(forType: PasteboardFormat.sourceType) == PasteboardFormat.ownBundleID)
    let secret = await iterator.next()
    #expect(secret?.isConcealed == true)
  }

  // Bounded, so a runner without a pasteboard server fails instead of hanging.
  @Test(.timeLimit(.minutes(1)))
  func theWatcherReportsNewCopiesOnly() async {
    pasteboard.clearContents()
    pasteboard.setString("before", forType: .string)
    let (copies, continuation) = AsyncStream.makeStream(of: PasteboardCopy.self)
    let watcher = PasteboardWatcher(pasteboard: pasteboard) { continuation.yield($0) }
    watcher.start()
    defer { watcher.stop() }
    try? await Task.sleep(for: .milliseconds(100))
    PasteboardFormat.write(.text("written by Vortex"), isConcealed: false, source: nil, to: pasteboard)
    try? await Task.sleep(for: .milliseconds(700))
    pasteboard.clearContents()
    pasteboard.setString("after", forType: .string)
    var iterator = copies.makeAsyncIterator()
    let copy = await iterator.next()
    #expect(copy?.content == .text("after"))
  }

  // MARK: - The apps a copy may come from

  /// An app visited long ago, where nothing was copied, has no part in the next copy.
  @Test
  func anAppLeftBeforeThePreviousCheckHasNoPartInACopy() {
    let watching = Watching(pasteboard)
    watching.comesForward("passwords")
    watching.comesForward("browser")
    watching.check()
    watching.copies("link")
    watching.check()
    #expect(watching.wereIn("browser") == [true] && watching.wereIn("passwords") == [false])
  }

  /// He copies twice in one app and leaves it right after the second copy, before the next check.
  @Test
  func anAppLeftSinceThePreviousCheckHas() {
    let watching = Watching(pasteboard)
    watching.comesForward("passwords")
    watching.copies("name")
    watching.check()
    watching.copies("password")
    watching.comesForward("browser")
    watching.check()
    #expect(watching.wereIn("passwords") == [true, true])
  }

  /// An app clears the pasteboard and writes some checks later, when he has long gone to another.
  @Test
  func anAppThatClearsThePasteboardAndWritesLaterHas() {
    let watching = Watching(pasteboard)
    watching.comesForward("passwords")
    watching.check()
    pasteboard.clearContents()
    watching.check()
    watching.comesForward("browser")
    watching.check()
    watching.check()
    pasteboard.setString("password", forType: .string)
    watching.check()
    #expect(watching.wereIn("passwords") == [true])
  }

  /// A password manager clears the pasteboard a while after a copy and writes nothing: the next copy is another app's own.
  @Test
  func anAppVisitedWhileThePasteboardIsEmptyHasNoPartInTheNextCopy() {
    let watching = Watching(pasteboard)
    watching.comesForward("browser")
    pasteboard.clearContents()
    watching.check()
    watching.comesForward("passwords")
    watching.check()
    watching.comesForward("browser")
    watching.check()
    watching.check()
    watching.copies("link")
    watching.check()
    #expect(watching.wereIn("browser") == [true] && watching.wereIn("passwords") == [false])
  }

  /// He leaves an app and macOS doesn't tell: that costs one copy at most.
  @Test
  func anActivationThatNeverCameCostsOneCopy() {
    let watching = Watching(pasteboard)
    watching.comesForward("passwords")
    watching.check()
    watching.comesForward("browser", isHeard: false)
    for text in ["one", "two", "three"] {
      watching.copies(text)
      watching.check()
    }
    #expect(watching.wereIn("passwords") == [true, false, false])
  }

  /// A watcher that checks only when told, and what he does meanwhile. Only this process hears which app comes forward.
  private final class Watching {
    private final class App: NSRunningApplication, @unchecked Sendable {
      private let id: String
      init(_ id: String) { self.id = id }
      override var bundleIdentifier: String? { id }
    }

    private let pasteboard: NSPasteboard
    private let watcher: PasteboardWatcher
    private let copies = LockIsolated<[PasteboardCopy]>([])
    private let front = LockIsolated<String?>(nil)

    init(_ pasteboard: NSPasteboard) {
      self.pasteboard = pasteboard
      watcher = PasteboardWatcher(pasteboard: pasteboard, front: { [front] in front.value }) { [copies] copy in
        copies.withValue { $0.append(copy) }
      }
      watcher.begin()
    }

    deinit { watcher.stop() }

    func check() { watcher.check() }

    func copies(_ text: String) {
      pasteboard.clearContents()
      pasteboard.setString(text, forType: .string)
    }

    func comesForward(_ id: String, isHeard: Bool = true) {
      front.setValue(id)
      guard isHeard else { return }
      NSWorkspace.shared.notificationCenter.post(
        name: NSWorkspace.didActivateApplicationNotification, object: nil,
        userInfo: [NSWorkspace.applicationUserInfoKey: App(id)]
      )
    }

    /// Of each copy, whether the app is among those it may come from.
    func wereIn(_ id: String) -> [Bool] { copies.value.map { $0.frontApps.contains(id) } }
  }
}
