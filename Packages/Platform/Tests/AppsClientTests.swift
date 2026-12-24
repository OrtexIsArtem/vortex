import AppKit
import Darwin
import Testing
import VortexCore

@testable import VortexPlatform

struct AppsClientTests {
  @Test
  func aProcessRunsInTheNearestAppAmongItsParents() throws {
    #expect(parent(of: getpid()) == getppid())
    // The first of all has none, nor has one that is gone: macOS counts up to 99,998.
    #expect(parent(of: 1) == nil)
    #expect(parent(of: 100_000) == nil)
    let apps = AppsClient.liveValue
    #expect(apps.hosting(1) == nil)
    #expect(apps.hosting(100_000) == nil)
    let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
    #expect(finder.flatMap { apps.hosting($0.processIdentifier) }?.bundleID == finder?.bundleIdentifier)
    // Whatever started the tests is around them as well.
    #expect(apps.hosting(getpid()) == apps.hosting(getppid()))
  }

  @Test
  func anAppIsFoundByItsIdWhileItRuns() {
    let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
    #expect(AppsClient.liveValue.app("com.apple.finder")?.name == finder?.localizedName)
    #expect(AppsClient.liveValue.app("com.example.nothing") == nil)
  }
}
