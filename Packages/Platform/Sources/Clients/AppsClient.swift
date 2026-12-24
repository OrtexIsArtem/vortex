import AppKit
import ComposableArchitecture
import Darwin
import SwiftUI
import UniformTypeIdentifiers
import VortexCore

/// Other apps on this Mac.
@DependencyClient
public struct AppsClient: Sendable {
  /// Apps running now, with a Dock icon or in the menu bar, sorted by name; Vortex itself is left out.
  public var running: @Sendable () async -> [AppInfo] = { [] }
  /// The app with this bundle id, if it runs now. Unlike `running` it asks nothing of the main thread.
  public var app: @Sendable (_ bundleID: String) -> AppInfo? = { _ in nil }
  /// The app a process runs in, as a command does in its terminal: the nearest of its parents that is one, or itself. Nil
  /// where they lead to none: tmux cuts what runs in it off from the terminal.
  public var hosting: @Sendable (_ pid: Int32) -> AppInfo? = { _ in nil }
  /// Whether the app is on this Mac, running or not.
  public var isInstalled: @Sendable (_ bundleID: String) async -> Bool = { _ in false }
  /// Asks the user to pick an app in /Applications; nil when they cancel.
  public var choose: @Sendable () async -> AppInfo?
  /// Brings the app to the front, launching it when it is not running; with `url`, has that app open it, as a
  /// browser opens a page.
  public var open: @Sendable (_ bundleID: String, _ url: URL?) async -> Void
}

extension AppsClient: DependencyKey {
  public static let liveValue = AppsClient(
    running: {
      await MainActor.run {
        var seen: Set<String> = [Bundle.main.bundleIdentifier ?? ""]
        return NSWorkspace.shared.runningApplications
          .filter { $0.activationPolicy != .prohibited }
          .compactMap { app -> AppInfo? in
            guard let id = app.bundleIdentifier, seen.insert(id).inserted else { return nil }
            return AppInfo(bundleID: id, name: app.localizedName ?? id)
          }
          .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
      }
    },
    app: { NSRunningApplication.runningApplications(withBundleIdentifier: $0).first.flatMap(info) },
    hosting: { pid in
      sequence(first: pid, next: parent).lazy.compactMap { NSRunningApplication(processIdentifier: $0).flatMap(info) }.first
    },
    isInstalled: { bundleID in
      await MainActor.run { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil }
    },
    choose: {
      await withCheckedContinuation { continuation in
        Task { @MainActor in
          let panel = NSOpenPanel()
          panel.allowedContentTypes = [.application]
          panel.directoryURL = URL(fileURLWithPath: "/Applications")
          panel.allowsMultipleSelection = false
          // Vortex has no Dock icon and its window floats above the menu bar: lift the panel over it.
          panel.level = .aboveVortex
          NSApp.activate()
          OutsideActivity.shared.begin()
          panel.begin { response in
            OutsideActivity.shared.end()
            guard response == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else {
              continuation.resume(returning: nil)
              return
            }
            let name = FileManager.default.displayName(atPath: url.path)
            continuation.resume(returning: AppInfo(bundleID: id, name: name.hasSuffix(".app") ? String(name.dropLast(4)) : name))
          }
        }
      }
    },
    open: { bundleID, url in
      await MainActor.run {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
          // The app is gone: the page still opens, in the default browser.
          if let url { NSWorkspace.shared.open(url) }
          return
        }
        if let url {
          NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        } else {
          NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        }
      }
    }
  )

  public static let testValue = AppsClient()
}

extension DependencyValues {
  public var appsClient: AppsClient {
    get { self[AppsClient.self] }
    set { self[AppsClient.self] = newValue }
  }
}

private func info(_ app: NSRunningApplication) -> AppInfo? {
  guard app.activationPolicy != .prohibited, let id = app.bundleIdentifier else { return nil }
  return AppInfo(bundleID: id, name: app.localizedName ?? id)
}

/// The process that started this one, also of another user, as a terminal's `login` is; nil for the first of all and when
/// there is no such process.
func parent(of pid: Int32) -> Int32? {
  var info = proc_bsdshortinfo()
  let size = Int32(MemoryLayout<proc_bsdshortinfo>.size)
  guard proc_pidinfo(pid, PROC_PIDT_SHORTBSDINFO, 0, &info, size) == size, info.pbsi_ppid > 0 else { return nil }
  return Int32(info.pbsi_ppid)
}

/// The icon of an app; a generic app icon when it is not installed.
public struct AppIcon: View {
  private let bundleID: String

  public init(bundleID: String) {
    self.bundleID = bundleID
  }

  public var body: some View {
    Image(nsImage: AppIconCache.icon(for: bundleID))
      .resizable()
      .interpolation(.high)
      .aspectRatio(contentMode: .fit)
      .accessibilityHidden(true)
  }
}

@MainActor
private enum AppIconCache {
  static var icons: [String: NSImage] = [:]

  static func icon(for bundleID: String) -> NSImage {
    if let icon = icons[bundleID] { return icon }
    let icon = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
      .map { NSWorkspace.shared.icon(forFile: $0.path) }
      ?? NSWorkspace.shared.icon(for: .application)
    icons[bundleID] = icon
    return icon
  }
}
