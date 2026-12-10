import ComposableArchitecture
import Foundation
import Testing
import VortexCore

@testable import VortexShell

/// A quit waits for the features' settings changes swift-sharing still holds (`SettingsWrites`).
@MainActor
struct SettingsWritesTests {
  let now = Date(timeIntervalSinceReferenceDate: 1_000_000)

  @Test
  func aQuitWaitsOutTheHoldAfterTheLastSettingsWrite() throws {
    let hold = SettingsWrites.holdTime
    #expect(hold > 1.1, "swift-sharing holds a change for 1 s, and the main queue may run it up to 0.1 s late")
    let wait = try #require(SettingsWrites.wait(lastWrite: now.addingTimeInterval(-0.25), now: now))
    #expect(abs(wait - (hold - 0.25)) < 0.001)
    #expect(SettingsWrites.wait(lastWrite: now.addingTimeInterval(-hold), now: now) == nil)
    #expect(SettingsWrites.wait(lastWrite: now.addingTimeInterval(-60), now: now) == nil)
    #expect(SettingsWrites.wait(lastWrite: nil, now: now) == nil)
    // A write dated after now, as after the clock was set back, never holds a quit longer than the hold itself.
    #expect(SettingsWrites.wait(lastWrite: now.addingTimeInterval(3600), now: now) == hold)
  }

  /// The features' settings files are `<id>.json` in the data folder; the shell's own files and anything else there
  /// don't count.
  @Test
  func theLastWriteIsTheNewestOfTheFeaturesSettingsFiles() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    try write("timer.json", in: folder, at: now.addingTimeInterval(-5))
    try write("clipboard.json", in: folder, at: now.addingTimeInterval(-2))
    try write("settings.json", in: folder, at: now)
    try write("notes.json", in: folder, at: now)
    let lastWrite = SettingsWrites.lastWrite(features: ["timer", "clipboard", "shelf"], in: folder)
    #expect(lastWrite.map { abs($0.timeIntervalSince(now.addingTimeInterval(-2))) < 0.001 } == true)
    #expect(SettingsWrites.lastWrite(features: ["shelf"], in: folder) == nil)
  }

  /// The bug: swift-sharing's `.fileStorage` writes a change made within a second of its last write only when that
  /// second is up, and a quit before then lost it. A quit that waits as long as `SettingsWrites` says finds it on disk.
  @Test
  func aChangeSwiftSharingHoldsIsOnDiskOnceTheQuitHasWaited() async throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appending(path: "feature.json")
    try await withDependencies {
      $0.defaultFileStorage = .fileSystem
    } operation: {
      @Shared(.fileStorage(url)) var value = 0
      $value.withLock { $0 = 1 }
      $value.withLock { $0 = 2 }
      // Written at once, then held: a quit now would lose 2.
      #expect(try read(url) == 1)
      let lastWrite = SettingsWrites.lastWrite(features: ["feature"], in: folder)
      let wait = try #require(SettingsWrites.wait(lastWrite: lastWrite, now: .now))
      // The main queue runs meanwhile, as it does while Vortex holds its quit.
      try await Task.sleep(for: .seconds(wait))
      #expect(try read(url) == 2)
    }
  }

  private func makeFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: "SettingsWritesTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  private func write(_ name: String, in folder: URL, at date: Date) throws {
    let url = folder.appending(path: name)
    try Data("{}".utf8).write(to: url)
    try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
  }

  private func read(_ url: URL) throws -> Int {
    try JSONDecoder().decode(Int.self, from: Data(contentsOf: url))
  }
}
