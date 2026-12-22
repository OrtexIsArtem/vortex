#if DEBUG
  import ComposableArchitecture
  import Foundation

  /// What the simulated system services of a QA run answer. Kept in DataFolder/.qa/simulation.json, so a relaunch
  /// keeps it; changed with the `sim set` command. Missing or unreadable keys fall back to their defaults.
  struct QASimulation: Codable, Equatable, Sendable {
    /// No longer read or set (`sim set` refuses it): the keyboard lock follows the simulated Accessibility (`perm`).
    var keyboardAccess = false
    /// macOS refuses the lock though access reads on, as it does when the switch in System Settings went stale.
    var keyboardLockRefuses = false
    /// The physical layout of the keyboard used last: ansi, iso or jis.
    var keyboardLayout = KeyboardLayout.ansi.rawValue
    /// No longer read: a capture follows the simulated Screen Recording (`perm`, `QAPermissions.screenCaptureWorks`).
    /// Kept so older simulation files still parse; `sim set` refuses it.
    var screenAccess = false
    /// No longer set (`sim set` refuses it); kept so older files parse. The notifications prompt is `perm answer=`.
    var notificationsAllowed = false
    /// enabled, disabled or requiresApproval.
    var launchAtLogin = "disabled"
    /// The first launch of a release build has registered the login item (only with `--qa-release`).
    var launchAtLoginSetUp = false
    /// The app in front: the front window service and the active app service both report it; `app activate=` and
    /// `app quit=` change it.
    var frontApp = "com.apple.TextEdit"
    var frontTitle: String? = "QA document"
    var frontURL: String?
    /// Windows of other apps by bundle id, front to back, as x, y, width, height in AppKit's screen coordinates:
    /// `app frames=`.
    var windowFrames: [String: [[Double]]] = [:]
    /// What the folder picker returns without showing; nil is Cancel.
    var chooseFolder: String?
    /// The bundle id the app picker returns without showing; nil is Cancel.
    var chooseApp: String?
    /// The bundle ids of the apps that are on this Mac: `sim set installedApps=<id>,<id>`.
    var installedApps: [String] = []
    /// Where Claude Code is: `command` (the user's own), `app` (the copy inside the Claude app) or `none`.
    var claude = "command"
    /// What text recognition finds on any image. `live` reads the image itself with Apple Vision, as plain Vortex does.
    var recognizedText = "QA text"
    /// What a QR code on any image holds; empty: no code. `live` looks for one in the image itself with Apple Vision.
    var qrCode = ""
    /// Seconds a picture's text or QR code takes to read, so something can come while it reads; 0: at once.
    var readDelay: Double = 0
    /// Results of commands, the first whose `match` the command contains; without one a command exits 0, silent.
    var commandRules: [CommandRule] = []
    /// Answers to requests on the internet, by how their URL starts: `sim internet`. Without one a request fails as
    /// offline.
    var internetScripts: [InternetScript] = []
    /// The battery's level, 0 to 100, and whether the Mac runs on it.
    var batteryLevel = 100
    var onBattery = false
    var lidClosed = false
    /// The thermal state is critical.
    var overheating = false
    /// The rule that lets Vortex turn SleepDisabled on and off without a password is in place.
    var sleepRule = false
    /// macOS's SleepDisabled, whoever turned it on: `sim set sleepDisabled=` turns it on or off from outside Vortex.
    var sleepDisabled = false
    /// Vortex's record that it turned SleepDisabled on, which the automatic undo reads.
    var ownSleepDisabled = false
    /// How the administrator's prompt is answered: allow, cancel or fail.
    var adminPrompt = "allow"
    /// The person types: a key was pressed just now, at every read.
    var typing = false
    /// Seconds since the person last touched anything; 0 while they are at the Mac.
    var away: Double = 0
    var mouseDown = false

    struct InternetScript: Codable, Equatable, Sendable {
      /// The start of the URLs it answers; of several that fit, the longest answers.
      var url: String
      var status: Int
      var headers: [String: String]
      /// A file in the run's fixtures folder, its path there, whose contents are the body, read at each request; nil:
      /// no body.
      var file: String?
    }

    struct CommandRule: Codable, Equatable, Sendable {
      var match: String
      var exitCode: Int32
      var stdout: String
      var stderr: String
      /// Seconds the command takes. One that reaches its time limit is stopped there as the live client stops it: exit
      /// 143, timed out.
      var delay: Double = 0
      /// The output starts with the command itself, secrets and all, as some tools print what they run.
      var echo = false

      init(match: String, exitCode: Int32, stdout: String = "", stderr: String = "", delay: Double = 0, echo: Bool = false) {
        self.match = match
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
        self.delay = delay
        self.echo = echo
      }

      init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        match = try container.decode(String.self, forKey: .match)
        exitCode = (try? container.decodeIfPresent(Int32.self, forKey: .exitCode)) ?? 0
        stdout = (try? container.decodeIfPresent(String.self, forKey: .stdout)) ?? ""
        stderr = (try? container.decodeIfPresent(String.self, forKey: .stderr)) ?? ""
        delay = (try? container.decodeIfPresent(Double.self, forKey: .delay)) ?? 0
        echo = (try? container.decodeIfPresent(Bool.self, forKey: .echo)) ?? false
      }
    }

    init() {}

    init(from decoder: any Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      let defaults = QASimulation()
      func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
        (try? container.decodeIfPresent(T.self, forKey: key)) ?? fallback
      }
      keyboardAccess = value(.keyboardAccess, defaults.keyboardAccess)
      keyboardLockRefuses = value(.keyboardLockRefuses, defaults.keyboardLockRefuses)
      keyboardLayout = value(.keyboardLayout, defaults.keyboardLayout)
      screenAccess = value(.screenAccess, defaults.screenAccess)
      notificationsAllowed = value(.notificationsAllowed, defaults.notificationsAllowed)
      launchAtLogin = value(.launchAtLogin, defaults.launchAtLogin)
      launchAtLoginSetUp = value(.launchAtLoginSetUp, defaults.launchAtLoginSetUp)
      frontApp = value(.frontApp, defaults.frontApp)
      frontTitle = value(.frontTitle, defaults.frontTitle)
      frontURL = value(.frontURL, defaults.frontURL)
      windowFrames = value(.windowFrames, defaults.windowFrames)
      chooseFolder = value(.chooseFolder, defaults.chooseFolder)
      chooseApp = value(.chooseApp, defaults.chooseApp)
      installedApps = value(.installedApps, defaults.installedApps)
      claude = value(.claude, defaults.claude)
      recognizedText = value(.recognizedText, defaults.recognizedText)
      qrCode = value(.qrCode, defaults.qrCode)
      readDelay = value(.readDelay, defaults.readDelay)
      commandRules = value(.commandRules, defaults.commandRules)
      internetScripts = value(.internetScripts, defaults.internetScripts)
      batteryLevel = value(.batteryLevel, defaults.batteryLevel)
      onBattery = value(.onBattery, defaults.onBattery)
      lidClosed = value(.lidClosed, defaults.lidClosed)
      overheating = value(.overheating, defaults.overheating)
      sleepRule = value(.sleepRule, defaults.sleepRule)
      sleepDisabled = value(.sleepDisabled, defaults.sleepDisabled)
      ownSleepDisabled = value(.ownSleepDisabled, defaults.ownSleepDisabled)
      adminPrompt = value(.adminPrompt, defaults.adminPrompt)
      typing = value(.typing, defaults.typing)
      away = value(.away, defaults.away)
      mouseDown = value(.mouseDown, defaults.mouseDown)
    }

    /// Sets the values `sim set` names; an unknown key or a bad value is an error and changes nothing.
    mutating func set(_ values: [String: String]) throws {
      var copy = self
      for (key, value) in values.sorted(by: { $0.key < $1.key }) {
        func flag() throws -> Bool {
          guard let flag = Bool(value) else { throw QAError("\(key) takes true or false, not \"\(value)\"") }
          return flag
        }
        func seconds() throws -> Double {
          guard let seconds = Double(value), seconds.isFinite, seconds >= 0 else {
            throw QAError("\(key) takes seconds, not \"\(value)\"")
          }
          return seconds
        }
        func text() -> String? { value.isEmpty ? nil : value }
        switch key {
        case "keyboardAccess", "screenAccess", "notificationsAllowed":
          throw QAError("\(key) is gone: use perm, e.g. perm set=accessibility:granted")
        case "keyboardLockRefuses": copy.keyboardLockRefuses = try flag()
        case "keyboardLayout":
          guard KeyboardLayout(rawValue: value) != nil else {
            throw QAError("keyboardLayout takes ansi, iso or jis, not \"\(value)\"")
          }
          copy.keyboardLayout = value
        case "launchAtLogin":
          guard ["enabled", "disabled", "requiresApproval"].contains(value) else {
            throw QAError("launchAtLogin takes enabled, disabled or requiresApproval, not \"\(value)\"")
          }
          copy.launchAtLogin = value
        case "frontApp": copy.frontApp = value
        case "frontTitle": copy.frontTitle = text()
        case "frontURL": copy.frontURL = text()
        case "chooseFolder": copy.chooseFolder = text()
        case "chooseApp": copy.chooseApp = text()
        case "installedApps": copy.installedApps = value.split(separator: ",").map(String.init)
        case "claude":
          guard ["command", "app", "none"].contains(value) else {
            throw QAError("claude takes command, app or none, not \"\(value)\"")
          }
          copy.claude = value
        case "recognizedText": copy.recognizedText = value
        case "qrCode": copy.qrCode = value
        case "readDelay": copy.readDelay = try seconds()
        case "batteryLevel":
          guard let level = Int(value), (0...100).contains(level) else {
            throw QAError("batteryLevel takes 0 to 100, not \"\(value)\"")
          }
          copy.batteryLevel = level
        case "onBattery": copy.onBattery = try flag()
        case "lidClosed": copy.lidClosed = try flag()
        case "overheating": copy.overheating = try flag()
        case "sleepRule": copy.sleepRule = try flag()
        case "sleepDisabled": copy.sleepDisabled = try flag()
        case "ownSleepDisabled": copy.ownSleepDisabled = try flag()
        case "adminPrompt":
          guard ["allow", "cancel", "fail"].contains(value) else {
            throw QAError("adminPrompt takes allow, cancel or fail, not \"\(value)\"")
          }
          copy.adminPrompt = value
        case "typing": copy.typing = try flag()
        case "away": copy.away = try seconds()
        case "mouseDown": copy.mouseDown = try flag()
        default:
          throw QAError(
            "sim set knows keyboardLockRefuses, keyboardLayout, launchAtLogin, frontApp, frontTitle, frontURL, "
              + "chooseFolder, chooseApp, installedApps, claude, recognizedText, qrCode, readDelay, batteryLevel, onBattery, "
              + "lidClosed, overheating, sleepRule, sleepDisabled, ownSleepDisabled, adminPrompt, typing, away and "
              + "mouseDown, not "
              + key
          )
        }
      }
      self = copy
    }

    // MARK: - The run's simulation

    static let current = LockIsolated(QASimulation())

    static func load() {
      guard let data = try? Data(contentsOf: QAPaths.simulationFile),
            let loaded = try? JSONDecoder().decode(QASimulation.self, from: data)
      else { return }
      current.setValue(loaded)
    }

    /// Changes the simulation, and keeps it in the run's folder, in the order the changes came; outside QA mode, as in
    /// tests, only in memory.
    static func update(_ change: @Sendable (inout QASimulation) throws -> Void) rethrows {
      try current.withValue { simulation in
        try change(&simulation)
        guard QA.isActive else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? encoder.encode(simulation).write(to: QAPaths.simulationFile, options: .atomic)
      }
    }
  }
#endif
