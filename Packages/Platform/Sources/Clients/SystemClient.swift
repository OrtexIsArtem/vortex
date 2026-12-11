import AppKit
import IOKit
import ComposableArchitecture
import VortexCore

/// The Mac going to sleep, or waking from it.
public enum PowerEvent: Equatable, Sendable {
  case willSleep, didWake
}

/// How a change made with an administrator's password ended.
public enum AdminChange: Equatable, Sendable {
  case done
  /// The user cancelled macOS's administrator prompt.
  case cancelled
  /// It didn't work, or couldn't start.
  case failed
}

/// App-wide system settings: appearance, interface language, relaunch and quit; the Mac's sleep and wake, and its sleep
/// held off, through `pmset`.
@DependencyClient
public struct SystemClient: Sendable {
  public var applyTheme: @Sendable (_ theme: AppTheme) async -> Void
  /// The language chosen for Vortex; `.system` when it follows macOS.
  public var language: @Sendable () -> AppLanguage = { .system }
  /// Takes effect after a relaunch: macOS reads the language when the app starts.
  public var setLanguage: @Sendable (_ language: AppLanguage) -> Void
  /// Quits (`OwnQuit`) and opens the app again once this process is gone. If it is still there after about 10 s, as when
  /// the quit was cancelled, the app is not opened.
  public var relaunch: @Sendable () async -> Void
  /// Quits (`OwnQuit`) and opens the app at `app` once this process is gone, by the relaunch's helper with its 10 s
  /// limit: after Vortex moved itself to /Applications.
  public var relaunchFrom: @Sendable (_ app: URL) async -> Void
  /// Vortex's own quit (`OwnQuit`).
  public var quit: @Sendable () async -> Void
  /// Opens the app again once this process is gone, for a quit already under way, without quitting: the helper of
  /// `relaunch`, with its 10 s limit. `open` without `-n`, so a Vortex that someone else opened meanwhile is not
  /// doubled. Synchronous: it is called while the app terminates.
  public var reopenAfterQuit: @Sendable () -> Void
  /// Each time the Mac goes to sleep or wakes, from now on: what stops a feature's polling, and refreshes it after.
  public var powerEvents: @Sendable () -> AsyncStream<PowerEvent> = { .finished }
  /// Whether the rule is in place that lets this user turn SleepDisabled on and off without a password (`SleepRule`).
  public var hasSleepRule: @Sendable () -> Bool = { false }
  /// Installs the rule, or removes it, after macOS's own administrator prompt, which shows `prompt`; removing it turns
  /// SleepDisabled off first. While the prompt shows, it counts as `OutsideActivity`.
  public var setSleepRule: @Sendable (_ isInstalled: Bool, _ prompt: String) async -> AdminChange = { _, _ in .failed }
  /// Turns SleepDisabled (`pmset -a disablesleep`), under which neither the lid nor idleness sleeps the Mac, on or off
  /// through the rule, with `sudo -n`, never asking: false when it didn't work, as without the rule. Once on, it outlives
  /// Vortex unless turned off: a record says Vortex turned it on, and Vortex's quit turns it off (`OwnSleepDisabled`).
  public var setSleepDisabled: @Sendable (_ isDisabled: Bool) async -> Bool = { _ in false }
  /// Turns off the SleepDisabled Vortex turned on and never turned off, as a crash or a force quit leaves it, and only
  /// that: one set outside Vortex has no record and stays. True while it is still on, as when `sudo -n` fails.
  public var undoSleepDisabledLeftOn: @Sendable () async -> Bool = { false }
  /// The Mac sleeps now (`pmset sleepnow`).
  public var sleepNow: @Sendable () async -> Void
  /// The built-in display goes dark, as behind a closed lid it should: while no other display is on, every display
  /// sleeps now (`pmset displaysleepnow`), as none sleeps alone; with another on, macOS has the built-in one dark
  /// already, and nothing happens.
  public var darkenBuiltInDisplay: @Sendable () async -> Void
}

extension SystemClient: DependencyKey {
  public static let liveValue = SystemClient(
    applyTheme: { theme in
      await MainActor.run {
        NSApp.appearance = switch theme {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
      }
    },
    language: {
      // Only the app's own domain: the global AppleLanguages list is the system preference, not a choice for Vortex.
      let domain = Bundle.main.bundleIdentifier.flatMap(UserDefaults.standard.persistentDomain(forName:)) ?? [:]
      guard let code = (domain["AppleLanguages"] as? [String])?.first else { return .system }
      return AppLanguage.allCases.first { $0 != .system && code.hasPrefix($0.rawValue) } ?? .system
    },
    setLanguage: { language in
      if language == .system {
        UserDefaults.standard.removeObject(forKey: "AppleLanguages")
      } else {
        UserDefaults.standard.set([language.rawValue], forKey: "AppleLanguages")
      }
    },
    relaunch: {
      await MainActor.run {
        Relaunch.startHelper()
        OwnQuit.terminate()
      }
    },
    relaunchFrom: { app in
      await MainActor.run {
        Relaunch.startHelper(bundlePath: app.path)
        OwnQuit.terminate()
      }
    },
    quit: {
      await MainActor.run { OwnQuit.terminate() }
    },
    reopenAfterQuit: {
      Relaunch.startHelper()
    },
    powerEvents: {
      AsyncStream { continuation in
        let center = NSWorkspace.shared.notificationCenter
        let observers = [
          center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: nil) { _ in
            continuation.yield(.willSleep)
          },
          center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: nil) { _ in
            continuation.yield(.didWake)
          },
        ]
        let tokens = UncheckedSendable(observers)
        continuation.onTermination = { _ in
          for token in tokens.value {
            NSWorkspace.shared.notificationCenter.removeObserver(token)
          }
        }
      }
    },
    hasSleepRule: {
      FileManager.default.fileExists(atPath: SleepRule.path(uid: getuid()))
    },
    setSleepRule: { isInstalled, prompt in
      let script: String
      if isInstalled {
        guard let line = SleepRule.line(user: NSUserName()) else { return .failed }
        script = SleepRule.installScript(line: line, uid: getuid())
      } else {
        script = SleepRule.removeScript(uid: getuid())
      }
      await MainActor.run { OutsideActivity.shared.begin() }
      let result = await Tool.run(SleepRule.osascript, SleepRule.adminArguments(script: script, prompt: prompt))
      await MainActor.run { OutsideActivity.shared.end() }
      if result.exitCode == 0 {
        // The rule went, and SleepDisabled with it: nothing is left for the quit or the next launch to turn off.
        if !isInstalled { OwnSleepDisabled.shared.set(false) }
        return .done
      }
      return SleepRule.isCancel(result.errors) ? .cancelled : .failed
    },
    setSleepDisabled: { isDisabled in
      await SleepDisabledSwitch.live.set(isDisabled)
    },
    undoSleepDisabledLeftOn: {
      await !SleepDisabledSwitch.live.set(false)
    },
    sleepNow: {
      _ = await Tool.run(SleepRule.pmset, ["sleepnow"])
    },
    darkenBuiltInDisplay: {
      guard !Displays.isAnotherOn() else { return }
      _ = await Tool.run(SleepRule.pmset, ["displaysleepnow"])
    }
  )

  public static let testValue = SystemClient()
}

/// The sudoers rule that lets this user turn SleepDisabled on and off without a password, and nothing else: a file in
/// /etc/sudoers.d for this user only, the two exact commands, owned by root:wheel with mode 0440, checked by visudo
/// before it is moved in place. macOS's administrator prompt installs it and removes it, through AppleScript's shell
/// with administrator privileges, the one way an app shows that prompt without a helper of its own.
enum SleepRule {
  static let pmset = "/usr/bin/pmset"
  static let sudo = "/usr/bin/sudo"
  static let osascript = "/usr/bin/osascript"

  /// The rule's file for the user with this id: one per user, as another user's install would otherwise replace it.
  /// Without a dot, as sudo skips such names in sudoers.d.
  static func path(uid: uid_t) -> String {
    "/private/etc/sudoers.d/vortex-stay-awake-\(uid)"
  }

  /// The rule for `user`: the two commands as root, without a password. Nil for a name sudoers could read otherwise,
  /// as a short name of macOS never is.
  static func line(user: String) -> String? {
    guard user.range(of: "^[A-Za-z_][A-Za-z0-9_.-]*$", options: .regularExpression) != nil, user != "ALL" else {
      return nil
    }
    return "\(user) ALL=(root) NOPASSWD: \(pmset) -a disablesleep 1, \(pmset) -a disablesleep 0"
  }

  /// The script the prompt runs as root to install `line` for the user with this id: written to a file of its own
  /// beside the rule, checked, then moved in place; a check that fails leaves nothing.
  static func installScript(line: String, uid: uid_t) -> String {
    """
    set -e
    t=$(/usr/bin/mktemp /private/etc/sudoers.d/.vortex-stay-awake-\(uid).XXXXXX)
    trap '/bin/rm -f "$t"' EXIT
    /usr/bin/printf '%s\\n' '# Added by Vortex (Stay Awake): this user turns sleep off and back on without a password. Vortex removes it on the Stay Awake page in Settings.' '\(line)' > "$t"
    /usr/sbin/chown root:wheel "$t"
    /bin/chmod 0440 "$t"
    /usr/sbin/visudo -cf "$t" > /dev/null
    /bin/mv -f "$t" \(path(uid: uid))
    """
  }

  /// The script the prompt runs as root to remove the user's rule: SleepDisabled off first, as nothing could turn it off
  /// after; the way out, too, of a SleepDisabled that `sudo -n` couldn't turn off.
  static func removeScript(uid: uid_t) -> String {
    "\(pmset) -a disablesleep 0; /bin/rm -f \(path(uid: uid))"
  }

  /// `sudo -n pmset -a disablesleep 1` or `0`: exactly one of the rule's two commands, never asking for a password.
  static func sudoArguments(isDisabled: Bool) -> [String] {
    ["-n", pmset, "-a", "disablesleep", isDisabled ? "1" : "0"]
  }

  /// osascript's arguments that run `script` as root after the administrator prompt showing `prompt`. Both go in as the
  /// run handler's arguments, never into the AppleScript, so no text can break it.
  static func adminArguments(script: String, prompt: String) -> [String] {
    [
      "-e", "on run argv",
      "-e", "do shell script (item 1 of argv) with prompt (item 2 of argv) with administrator privileges",
      "-e", "end run",
      script, prompt,
    ]
  }

  /// Whether osascript's error says the user cancelled the prompt: AppleScript's error -128.
  static func isCancel(_ errors: String) -> Bool {
    errors.contains("(-128)")
  }
}

/// SleepDisabled as Vortex turned it on, which outlives Vortex unless something turns it off. While Vortex has it on, a
/// record in DataFolder says so, and Vortex's quit turns it off: at once, in the quit's own turn, as nothing started
/// then would run before the app ends. What a crash or a force quit leaves on, the record tells the next launch, which
/// turns it off before any feature starts (`undoSleepDisabledLeftOn`); a SleepDisabled set outside Vortex has no record
/// and stays as it is.
final class OwnSleepDisabled: Sendable {
  static let shared = OwnSleepDisabled(record: DataFolder.url.appending(path: "sleep-disabled"), center: .default) {
    Tool.runNow(SleepRule.sudo, SleepRule.sudoArguments(isDisabled: false))?.exitCode == 0
  }

  private let record: URL
  private let center: NotificationCenter
  /// Turns it off now, in the quit's turn: true when it worked.
  private let turnOffNow: @Sendable () -> Bool
  private let observer = LockIsolated<UncheckedSendable<any NSObjectProtocol>?>(nil)

  init(record: URL, center: NotificationCenter, turnOffNow: @escaping @Sendable () -> Bool) {
    self.record = record
    self.center = center
    self.turnOffNow = turnOffNow
  }

  /// Vortex has it on: the record is there.
  var isOn: Bool {
    FileManager.default.fileExists(atPath: record.path)
  }

  /// Vortex turned it on, or off: the record and the quit's watch follow.
  func set(_ isOn: Bool) {
    if isOn {
      try? FileManager.default.createDirectory(at: record.deletingLastPathComponent(), withIntermediateDirectories: true)
      FileManager.default.createFile(atPath: record.path, contents: Data())
    } else {
      try? FileManager.default.removeItem(at: record)
    }
    observer.withValue { observer in
      if isOn, observer == nil {
        let token = center.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) {
          [weak self] _ in self?.quitting()
        }
        observer = UncheckedSendable(token)
      } else if !isOn, let token = observer {
        center.removeObserver(token.value)
        observer = nil
      }
    }
  }

  /// The quit turns it off; one that fails leaves the record for the next launch.
  private func quitting() {
    if turnOffNow() { set(false) }
  }
}

/// SleepDisabled as Vortex turns it on and off, through the rule, with its record (`OwnSleepDisabled`), and only what
/// Vortex turned on: one already on as Vortex comes to turn it on was set outside Vortex, which then runs nothing, writes
/// no record, and never turns it off.
struct SleepDisabledSwitch: Sendable {
  static let live = SleepDisabledSwitch(own: .shared, isOnNow: { isOnNow() }) { isDisabled in
    await Tool.run(SleepRule.sudo, SleepRule.sudoArguments(isDisabled: isDisabled)).exitCode == 0
  }

  let own: OwnSleepDisabled
  /// Whether SleepDisabled is on now.
  let isOnNow: @Sendable () -> Bool
  /// `sudo -n pmset -a disablesleep 1` or `0`: true when it worked.
  let sudo: @Sendable (_ isDisabled: Bool) async -> Bool

  /// On or off; true when it is as asked.
  func set(_ isDisabled: Bool) async -> Bool {
    // Off: only what Vortex turned on, as its record says.
    guard isDisabled else {
      guard own.isOn else { return true }
      let isDone = await sudo(false)
      if isDone { own.set(false) }
      return isDone
    }
    // On already, and not by Vortex: it stays the outside setting it is.
    if !own.isOn, isOnNow() { return true }
    let isDone = await sudo(true)
    if isDone { own.set(true) }
    return isDone
  }

  /// SleepDisabled as the power manager's root says it is now, which reading needs no root for.
  static func isOnNow() -> Bool {
    let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
    guard root != 0 else { return false }
    defer { IOObjectRelease(root) }
    let value = IORegistryEntryCreateCFProperty(root, "SleepDisabled" as CFString, kCFAllocatorDefault, 0)
    return value?.takeRetainedValue() as? Bool ?? false
  }
}

/// A tool run to its end, its output dropped: its exit status, and what it wrote to stderr.
enum Tool {
  struct Result: Sendable {
    var exitCode: Int32
    var errors: String
  }

  /// Off the main thread: the caller waits without blocking it.
  static func run(_ path: String, _ arguments: [String]) async -> Result {
    await withCheckedContinuation { continuation in
      start(path, arguments) { continuation.resume(returning: $0) }
    }
  }

  /// Waiting here, at most `timeout`, for a quit that ends the app as soon as this returns.
  static func runNow(_ path: String, _ arguments: [String], timeout: TimeInterval = 5) -> Result? {
    let finished = DispatchSemaphore(value: 0)
    let result = LockIsolated<Result?>(nil)
    start(path, arguments) { value in
      result.setValue(value)
      finished.signal()
    }
    return finished.wait(timeout: .now() + timeout) == .success ? result.value : nil
  }

  private static func start(_ path: String, _ arguments: [String], ended: @escaping @Sendable (Result) -> Void) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = FileHandle.nullDevice
    let errors = Pipe()
    process.standardError = errors
    let reading = errors.fileHandleForReading
    process.terminationHandler = { process in
      let text = String(decoding: reading.readDataToEndOfFile(), as: UTF8.self)
      ended(Result(exitCode: process.terminationStatus, errors: text))
    }
    do {
      try process.run()
    } catch {
      ended(Result(exitCode: -1, errors: "\(error)"))
    }
  }
}

/// The displays macOS has on now.
enum Displays {
  /// Whether one of them is not the built-in display.
  static func isAnotherOn() -> Bool {
    var count: UInt32 = 0
    guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return false }
    var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
    guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return false }
    return ids.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
  }
}

/// The helper shell behind `relaunch`: it waits until this process exits, then opens the app again. It gives up after
/// `checks` looks 0.1 s apart, about 10 s, so a quit that was cancelled doesn't leave it waiting to reopen Vortex at the
/// next quit.
enum Relaunch {
  static let checks = 100

  /// Starts the helper for this process; it opens this app, or the one at `bundlePath`. It outlives the process: when
  /// Vortex exits, launchd adopts it.
  static func startHelper(bundlePath: String = Bundle.main.bundlePath) {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/bin/sh")
    task.arguments = arguments(pid: ProcessInfo.processInfo.processIdentifier, bundlePath: bundlePath)
    try? task.run()
  }

  /// Arguments for `/bin/sh`. The bundle path goes in as `$0`, never into the script, so no path can break it.
  static func arguments(pid: pid_t, bundlePath: String) -> [String] {
    let script = "n=0; while kill -0 \(pid) 2>/dev/null; do n=$((n+1)); [ $n -gt \(checks) ] && exit 0; sleep 0.1; done; "
      + "open \"$0\""
    return ["-c", script, bundlePath]
  }
}

/// Who asked Vortex to quit, and whether Vortex comes back by itself afterwards.
///
/// A permission that works only after a relaunch, such as Screen Recording, makes System Settings offer «Quit & Reopen».
/// System Settings then quits Vortex with a Quit Apple event and opens it again about 3 s after it exits, but only while
/// System Settings itself still runs: closed before that, Vortex stays quit. So for that quit Vortex opens itself again
/// (`SystemClient.reopenAfterQuit`); `open` leaves a Vortex that System Settings opened first as it is.
public enum QuitRequest {
  /// System Settings' bundle id.
  public static let systemSettings = "com.apple.systempreferences"

  /// Whether a quit asked for by the app with this bundle id brings Vortex back: only System Settings'. Never a quit
  /// that isn't an Apple event (nil), as Vortex's own Quit and ⌘Q; never logout or shutdown (loginwindow), a newer
  /// Vortex taking over, or any other app.
  public static func reopens(senderBundleID: String?) -> Bool {
    senderBundleID == systemSettings
  }

  /// The bundle id of the app whose Quit Apple event Vortex is handling now; nil when the quit came another way. Read
  /// in `applicationShouldTerminate`, while the event is the current one.
  @MainActor
  public static func currentSenderBundleID() -> String? {
    guard let event = currentQuitEvent(),
          let pid = event.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))?.int32Value,
          pid > 0
    else { return nil }
    return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
  }

  /// Whether the quit under way is a Quit Apple event, whose sender waits for the answer: System Settings', logout's or
  /// shutdown's, a newer Vortex's. False for Vortex's own Quit, Restart and ⌘Q. Read in `applicationShouldTerminate`,
  /// while the event is the current one.
  @MainActor
  public static func isAppleEvent() -> Bool {
    currentQuitEvent() != nil
  }

  /// The Quit Apple event Vortex is handling now; nil when the quit came another way.
  @MainActor
  private static func currentQuitEvent() -> NSAppleEventDescriptor? {
    guard let event = NSAppleEventManager.shared().currentAppleEvent,
          event.eventClass == AEEventClass(kCoreEventClass),
          event.eventID == AEEventID(kAEQuitApplication)
    else { return nil }
    return event
  }
}

/// Vortex's own quits all end in `terminate()`: Quit, Restart, ⌘Q (`EditingShortcuts`), the move to /Applications, and
/// QA's quit and relaunch.
///
/// The shell answers another app's quit later while a feature's settings write is still held (`isHeld`). AppKit waits
/// for that answer and asks for no other quit meanwhile: a terminate then would end Vortex at once, before the write.
/// So while that quit is held, Vortex's own leaves the quit to it, which ends Vortex once the write is on disk; a
/// relaunch's helper, started first, opens Vortex again then.
@MainActor
public enum OwnQuit {
  /// Another app's quit waits for the shell's later answer. Only the shell sets it.
  public static var isHeld = false

  /// Quits, or, while another app's quit is held, leaves the quit to that one.
  public static func terminate() {
    guard !isHeld else { return }
    NSApp.terminate(nil)
  }
}

extension DependencyValues {
  public var systemClient: SystemClient {
    get { self[SystemClient.self] }
    set { self[SystemClient.self] = newValue }
  }
}
