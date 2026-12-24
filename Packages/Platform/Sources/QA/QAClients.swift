#if DEBUG
  import AppKit
  import ComposableArchitecture
  import VortexCore

  // The only QA file that names the command client, in two lines that scripts/check-no-network.sh allows: the stand-in's
  // declaration and taking the client's place. Starting a process stays forbidden here too.

  extension DependencyValues {
    /// QA mode: every system client whose effect reaches past the run's own folder, replaced. Each starts from its
    /// unimplemented value with every endpoint set here, so an endpoint added later is a violation in the state dump,
    /// never the live one.
    mutating func useQAClients() {
      activeAppClient = .qa
      appInstallClient = .qa
      appsClient = .qa
      claudeCodeClient = .qa
      commandClient = .qa
      fileClient = .qa
      frontWindowClient = .qa
      hotkeyClient = .qa
      inputActivityClient = .qa
      internetClient = .qa
      internetGate = .qa
      keyboardLockClient = .qa
      keychainClient = .qa
      launchAtLoginClient = .qa
      localSocketClient = .qa
      notificationClient = .qa
      pasteboardClient = .qa
      permissionsClient = QAPermissions.client
      powerClient = .qa
      quickLookClient = .qa
      screenCaptureClient = .qa
      soundClient = .qa
      systemClient = .qa
      systemSettingsNamesClient = .qa
      textRecognitionClient = .qa
    }
  }

  private var simulation: QASimulation { QASimulation.current.value }

  extension ActiveAppClient {
    /// The app in front is `frontApp`; `app activate=`, `app quit=` and `app frames=` move apps and their windows.
    static let qa: ActiveAppClient = {
      var client = ActiveAppClient()
      client.activations = { QASystem.shared.activations() }
      client.terminations = { QASystem.shared.terminations() }
      client.frontmost = { simulation.frontApp }
      client.windowFrames = { bundleID in QASystem.shared.windowFrames(of: bundleID) }
      return client
    }()
  }

  extension AppInstallClient {
    /// Nothing moves: a QA run is a debug build, which never offers the move to /Applications. The app looks kept in
    /// /Applications already, any other app is missing, and every call is logged.
    static let qa: AppInstallClient = {
      var client = AppInstallClient()
      client.current = {
        QALog.record("appInstall", "current")
        return AppCopy(
          bundle: URL(fileURLWithPath: "/Applications/Vortex.app"),
          bundleID: Bundle.main.bundleIdentifier ?? "",
          version: AppVersion.current.short
        )
      }
      client.app = { url in
        QALog.record("appInstall", "app", ["path": url.path])
        return nil
      }
      client.move = { _, destination in
        QALog.record("appInstall", "move", ["destination": destination.path, "moved": "no"])
        throw QAError("a QA run never moves itself")
      }
      client.isMoveDeclined = { false }
      client.declineMove = { QALog.record("appInstall", "declineMove") }
      return client
    }()
  }

  extension AppsClient {
    /// Running apps from fixtures, the installed ones from `installedApps`; no process is real, so none runs in an app; the
    /// picker returns `chooseApp` without showing; opening an app is only logged.
    static let qa: AppsClient = {
      var client = AppsClient()
      client.running = { QAFixtures.runningApps }
      client.app = { id in QAFixtures.runningApps.first { $0.bundleID == id } }
      client.hosting = { _ in nil }
      client.isInstalled = { bundleID in simulation.installedApps.contains(bundleID) }
      client.choose = {
        let picked = simulation.chooseApp.map { AppInfo(bundleID: $0, name: QAFixtures.name(of: $0)) }
        QALog.record("apps", "choose", ["shown": "nothing", "picked": picked?.bundleID ?? "cancel"])
        return picked
      }
      client.open = { bundleID, url in
        QALog.record("apps", "open", ["bundleID": bundleID, "url": url?.absoluteString ?? ""])
      }
      return client
    }()
  }

  extension ClaudeCodeClient {
    /// `claude` is where the simulation says, and `sim shell` answers its commands. A process runs a program of the Claude
    /// app when `sim call` said so (`entry=claude-desktop`); as none is real, none ends.
    static let qa: ClaudeCodeClient = {
      let inTheApp = ClaudeFinder.appFolder.appending(path: "claude-code/2.1.355/qa/claude.app/Contents/MacOS/claude")
      var client = ClaudeCodeClient()
      client.copies = {
        switch simulation.claude {
        case "command": [URL(fileURLWithPath: "/opt/homebrew/bin/claude")]
        case "app": [inTheApp]
        default: []
        }
      }
      client.run = { await liveValue.run($0, $1) }
      client.program = { QASystem.shared.claudeAppProcesses.value.contains("\($0)") ? inTheApp : nil }
      client.ended = { _ in for await _ in AsyncStream<Never>.never {} }
      return client
    }()
  }

  // The type is named only on the next line and in `useQAClients`: scripts/check-no-network.sh allows those two.
  extension CommandClient {
    /// Nothing runs: the first `sim shell` script whose text the command contains answers, otherwise exit 0 and no
    /// output; only `claude mcp get` ends with 1 then, as it knows no server. A script whose delay reaches the time limit
    /// ends as the live client ends such a command: exit 143, timed out. Values in the simulated keychain are taken out of
    /// the log.
    static let qa = qa { simulation.commandRules }

    static func qa(scripts: @escaping @Sendable () -> [QASimulation.CommandRule]) -> Self {
      var client = Self()
      client.run = { command, directory, environment, timeout in
        let rule = scripts().first { command.contains($0.match) }
        let delay = rule?.delay ?? 0
        let timedOut = delay > 0 && delay >= timeout.inSeconds
        if delay > 0 {
          try await Task.sleep(for: .seconds(min(delay, timeout.inSeconds)))
        }
        let stdout = (rule?.echo == true ? command + "\n" : "") + (rule?.stdout ?? "")
        let exitCode = rule?.exitCode ?? (command.contains("'mcp' 'get'") ? 1 : 0)
        let output = timedOut
          ? Output(exitCode: 128 + SIGTERM, stdout: Data(stdout.utf8), stderr: Data((rule?.stderr ?? "").utf8), timedOut: true)
          : Output(exitCode: exitCode, stdout: Data(stdout.utf8), stderr: Data((rule?.stderr ?? "").utf8))
        QALog.record("command", "run", [
          "command": command,
          "directory": directory?.path ?? "~",
          "environment": environment.keys.sorted().joined(separator: " "),
          "exit": "\(output.exitCode)",
          "script": rule?.match ?? "",
        ])
        return output
      }
      return client
    }
  }

  extension FileClient {
    /// The real files inside the run's folder and the temporary folders; anything else is refused, as if missing.
    /// Finder, opening a file or page and the folder picker are only logged: the picker returns `chooseFolder`.
    static let qa: FileClient = {
      let live = FileClient.liveValue
      @Sendable func allowed(_ url: URL, _ operation: String) -> Bool {
        guard QAPaths.isSafe(url) else {
          QALog.record("files", "refused: \(operation) outside the QA folder", ["path": url.path])
          return false
        }
        return true
      }
      let refused = QAError("outside the QA folder")
      var client = FileClient()
      client.info = { url in allowed(url, "info") ? await live.info(url) : nil }
      client.contents = { folder in allowed(folder, "contents") ? await live.contents(folder) : [] }
      client.read = { url in
        guard allowed(url, "read") else { throw refused }
        return try await live.read(url)
      }
      client.write = { data, url in
        guard allowed(url, "write") else { throw refused }
        try await live.write(data, url)
      }
      client.copy = { from, to in
        guard allowed(from, "copy from"), allowed(to, "copy to") else { throw refused }
        try await live.copy(from, to)
      }
      client.remove = { url in
        guard allowed(url, "remove") else { return }
        await live.remove(url)
      }
      client.revealInFinder = { urls in
        QALog.record("files", "revealInFinder", ["paths": urls.map(\.path).joined(separator: "\n")])
      }
      client.open = { url in
        QALog.record("files", "open", ["url": url.isFileURL ? url.path : url.absoluteString])
      }
      client.chooseFolder = {
        let picked = simulation.chooseFolder.map { URL(fileURLWithPath: $0, isDirectory: true) }
        QALog.record("files", "chooseFolder", ["shown": "nothing", "picked": picked?.path ?? "cancel"])
        return picked
      }
      client.changes = { folder in allowed(folder, "watch") ? live.changes(folder) : .finished }
      client.folderSize = { folder in allowed(folder, "size") ? await live.folderSize(folder) : 0 }
      return client
    }()
  }

  extension FrontWindowClient {
    /// The app, title and page `sim set frontApp= frontTitle= frontURL=` give.
    static let qa: FrontWindowClient = {
      var client = FrontWindowClient()
      client.current = {
        let simulation = simulation
        QALog.record("frontWindow", "current", ["app": simulation.frontApp])
        return FrontWindow(
          app: AppInfo(bundleID: simulation.frontApp, name: QAFixtures.name(of: simulation.frontApp)),
          windowTitle: simulation.frontTitle,
          url: simulation.frontURL.flatMap(URL.init(string:))
        )
      }
      return client
    }()
  }

  extension HotkeyClient {
    /// Nothing is registered with the system; `entry kind=hotkey id=<name>` presses a shortcut.
    static let qa: HotkeyClient = {
      var client = HotkeyClient()
      client.presses = { hotkey in QASystem.shared.presses(hotkey.name) }
      // No shortcut is ever recorded in a run: the shared defaults may hold the user's.
      client.shortcut = { _ in nil }
      // Nor forgotten: the defaults are shared with every run and the `.check` build.
      client.reset = { hotkey in QALog.record("hotkeys", "reset", ["name": hotkey.name]) }
      return client
    }()
  }

  extension InputActivityClient {
    /// What the person does comes only from `sim set typing= away= mouseDown=`: at the Mac and typing nothing until it
    /// says otherwise, so what happens at the real Mac meanwhile changes nothing in a run.
    static let qa: InputActivityClient = {
      var client = InputActivityClient()
      client.sinceLastKey = { simulation.typing ? .zero : .seconds(3600) }
      client.sinceLastInput = { .seconds(simulation.away) }
      client.sinceLastPointing = client.sinceLastInput
      client.isMouseButtonDown = { simulation.mouseDown }
      return client
    }()
  }

  extension InternetClient {
    /// Never the network: the gatekeeper works as live, then the `sim internet` script for the URL answers, its body
    /// from the run's fixtures folder; without one the request fails as offline. Requests are logged by feature, host
    /// and path: never a query or a header.
    static let qa = Gatekeeper.qa.client
  }

  // The gate is named only on the next line and in `useQAClients`: scripts/check-no-network.sh allows those two.
  extension InternetGate {
    /// The QA client's gate, as live: each allow and revoke is logged by feature and hosts.
    static let qa: Self = {
      var gate = Gatekeeper.qa.gate
      let allow = gate.allow
      gate.allow = { feature, hosts in
        let names = (hosts ?? []).sorted().joined(separator: " ")
        QALog.record("internet", hosts == nil ? "revoke" : "allow", ["feature": feature, "hosts": names])
        await allow(feature, hosts)
      }
      return gate
    }()
  }

  extension Gatekeeper {
    static let qa = Gatekeeper { feature, request, _ in try answer(feature, request) }

    private static func answer(_ feature: FeatureID, _ request: InternetRequest) throws -> InternetResponse {
      let url = request.url.absoluteString
      let script = simulation.internetScripts.filter { url.hasPrefix($0.url) }.max { $0.url.count < $1.url.count }
      var detail = ["feature": feature, "host": request.url.host() ?? "", "path": request.url.path()]
      func fail(_ answer: String, _ error: any Error) -> any Error {
        detail["answer"] = answer
        QALog.record("internet", "get", detail)
        return error
      }
      guard let script else { throw fail("offline", URLError(.notConnectedToInternet)) }
      var body = Data()
      if let file = script.file {
        guard let data = QAPaths.fixture(file).flatMap({ FileManager.default.contents(atPath: $0.path) }) else {
          throw fail("no fixture \(file)", URLError(.fileDoesNotExist))
        }
        body = data
      }
      guard body.count <= request.maxBytes else { throw fail("too large", InternetRefusal.tooLarge) }
      detail["answer"] = "\(script.status)"
      QALog.record("internet", "get", detail)
      return InternetResponse(status: script.status, headers: script.headers, body: body)
    }
  }

  extension KeyboardLockClient {
    /// Never a real event tap: the lock holds while the simulated Accessibility is on in System Settings (`perm`), as
    /// a tap works exactly then, and `keyboardLockRefuses` is off. Keys are pressed only by the shell's
    /// `keyboard key=`; the keyboard's layout is `keyboardLayout`.
    static let qa: KeyboardLockClient = {
      var client = KeyboardLockClient()
      client.lock = {
        let isLocked = QAPermissions.accessibilityIsOn && !simulation.keyboardLockRefuses
        QALog.record("keyboardLock", "lock", ["locked": "\(isLocked)"])
        return isLocked
      }
      client.unlock = {
        QASystem.shared.endKeyPresses()
        QALog.record("keyboardLock", "unlock")
      }
      client.presses = { QASystem.shared.keyPresses() }
      // A run never holds the keyboard, so no key reaches it; one handed over goes to the listeners all the same.
      client.reportPassed = { key in _ = QASystem.shared.pressKey(key) }
      client.layout = { KeyboardLayout(rawValue: simulation.keyboardLayout) ?? .ansi }
      return client
    }()
  }

  extension KeychainClient {
    /// In memory, gone when the run quits. Every value is taken out of the log and the state.
    static let qa: KeychainClient = {
      var client = KeychainClient()
      client.save = { service, account, value, _ in
        QALog.secrets.withValue { _ = $0.insert(value) }
        QASystem.shared.keychain.withValue { $0[service, default: [:]][account] = value }
        QALog.record("keychain", "save", ["service": service, "account": account])
      }
      client.read = { service, account in QASystem.shared.keychain.value[service]?[account] }
      client.delete = { service, account in
        QASystem.shared.keychain.withValue { $0[service]?[account] = nil }
        QALog.record("keychain", "delete", ["service": service, "account": account])
      }
      client.accounts = { service in (QASystem.shared.keychain.value[service] ?? [:]).keys.sorted() }
      return client
    }()
  }

  extension LaunchAtLoginClient {
    /// The login item is `launchAtLogin` in the simulation; System Settings is only logged. The first launch registers
    /// it only with `--qa-release`, as only release builds do.
    static let qa: LaunchAtLoginClient = {
      @Sendable func status() -> LaunchAtLoginStatus {
        switch simulation.launchAtLogin {
        case "enabled": .enabled
        case "requiresApproval": .requiresApproval
        default: .disabled
        }
      }
      var client = LaunchAtLoginClient()
      client.status = { status() }
      client.setEnabled = { isEnabled in
        QASimulation.update { $0.launchAtLogin = isEnabled ? "enabled" : "disabled" }
        QALog.record("launchAtLogin", isEnabled ? "register" : "unregister")
        return status()
      }
      client.enableOnFirstLaunch = {
        guard QA.releaseBehavior, !simulation.launchAtLoginSetUp else {
          QALog.record("launchAtLogin", "enableOnFirstLaunch", ["registered": "no"])
          return
        }
        QASimulation.update {
          $0.launchAtLoginSetUp = true
          $0.launchAtLogin = "enabled"
        }
        QALog.record("launchAtLogin", "enableOnFirstLaunch", ["registered": "yes"])
      }
      client.isSetUp = { simulation.launchAtLoginSetUp }
      client.openSystemSettings = { QALog.record("launchAtLogin", "openSystemSettings") }
      return client
    }()
  }

  extension LocalSocketClient {
    /// No socket: only `sim call` calls, and what Vortex answers, and the lines it says on a call it holds, are logged.
    static let qa: LocalSocketClient = {
      var client = LocalSocketClient()
      client.calls = { _ in QASystem.shared.localCalls() }
      return client
    }()
  }

  extension NotificationClient {
    /// Nothing reaches Notification Center: requests answer `notificationsAllowed`, posts are logged, and
    /// `sim press` presses a button.
    static let qa: NotificationClient = {
      var client = NotificationClient()
      client.requestAuthorization = {
        let isAllowed = simulation.notificationsAllowed
        QALog.record("notifications", "requestAuthorization", ["shown": "nothing", "answer": "\(isAllowed)"])
        return isAllowed
      }
      client.post = { id, title, body, buttons in
        QALog.record("notifications", "post", [
          "id": id,
          "title": title,
          "body": body,
          "buttons": buttons.map(\.id).joined(separator: ","),
          // macOS shows a post only while Notifications are allowed now, in the simulated System Settings.
          "shown": "\(QAPermissions.simulated.state.settings[.notifications] == .granted)",
        ])
      }
      client.buttonPresses = { QASystem.shared.buttonPresses() }
      return client
    }()
  }

  extension PasteboardClient {
    /// In memory: `sim copy` copies in another app; what Vortex writes stays here; what it copies for the user comes
    /// back as a copy, as the real pasteboard reads it: from the app it names, a lone web address as a link.
    static let qa: PasteboardClient = {
      var client = PasteboardClient()
      client.copies = { QASystem.shared.copies() }
      client.write = { content, isConcealed, source in
        QASystem.shared.write(content, isConcealed: isConcealed, source: source)
      }
      client.copy = { content, isConcealed, sourceApp in
        let source = sourceApp ?? PasteboardFormat.ownBundleID
        var read = content
        if case let .text(text) = content, let link = PasteboardFormat.webLink(text.trimmingCharacters(in: .whitespacesAndNewlines)) {
          read = .link(link)
        }
        QASystem.shared.copy(
          PasteboardCopy(
            content: read,
            isConcealed: isConcealed,
            source: AppInfo(bundleID: source, name: sourceApp == nil ? "Vortex" : QAFixtures.name(of: source)),
            frontApps: [source]
          ),
          event: "copied for the user"
        )
      }
      return client
    }()
  }

  extension PowerClient {
    /// Never IOKit: the assertion is only logged; the battery, the lid and the heat are `sim set batteryLevel=
    /// onBattery= lidClosed= overheating=`, told at once and at each change.
    static let qa: PowerClient = {
      var client = PowerClient()
      client.preventIdleSleep = { isOn in QALog.record("power", "preventIdleSleep", ["on": "\(isOn)"]) }
      client.battery = { QASystem.shared.simulated { Battery(level: $0.batteryLevel, isOnBattery: $0.onBattery) } }
      client.lidClosed = { QASystem.shared.simulated { $0.lidClosed } }
      client.isOverheating = { QASystem.shared.simulated { $0.overheating } }
      return client
    }()
  }

  extension QuickLookClient {
    /// The Quick Look panel never shows.
    static let qa: QuickLookClient = {
      var client = QuickLookClient()
      client.toggle = { urls in QALog.record("quickLook", "toggle", ["paths": urls.map(\.path).joined(separator: "\n")]) }
      client.close = { QALog.record("quickLook", "close") }
      return client
    }()
  }

  extension ScreenCaptureClient {
    /// A capture sees fixtures/screen.png, or a plain picture, as the main display; only while the simulated Screen
    /// Recording works for this process (`QAPermissions.screenCaptureWorks`), and as plain Vortex never while a frozen
    /// screen shows.
    static let qa: ScreenCaptureClient = {
      var client = ScreenCaptureClient()
      client.captureScreenUnderPointer = {
        guard await !FrozenScreen.isShown else {
          QALog.record("screenCapture", "capture", ["result": "refused: a frozen screen shows"])
          throw ScreenCaptureError.frozenScreenShown
        }
        guard QAPermissions.screenCaptureWorks else {
          QALog.record("screenCapture", "capture", ["result": "no access"])
          throw QAError("Screen Recording is off in the simulation")
        }
        let screenshot = await QAFixtures.screenshot()
        QALog.record("screenCapture", "capture", [
          "size": "\(Int(screenshot.image.size.width))×\(Int(screenshot.image.size.height))",
        ])
        return screenshot
      }
      return client
    }()
  }

  extension SoundClient {
    /// The real list of names; nothing plays.
    static let qa: SoundClient = {
      var client = SoundClient()
      client.names = { SystemSounds.names() }
      client.play = { name in QALog.record("sound", "play", ["name": name]) }
      return client
    }()
  }

  extension SystemSettingsNamesClient {
    /// The names as this Mac's System Settings has them, in the system's language, as the live client reads them: only
    /// System Settings' files are read, so a run shows what plain Vortex would.
    static let qa = SystemSettingsNamesClient(
      names: { SystemSettingsStrings.names(languages: SystemSettingsStrings.systemLanguages()) }
    )
  }

  extension SystemClient {
    /// The theme as in the app, which touches only this process; the language from the launch arguments, a new one
    /// kept for the next relaunch; relaunch and quit through QA, after the reply; sleep and wake only by `sim sleep` and
    /// `sim wake`. `pmset`, `sudo` and the administrator's prompt never run: the rule is `sleepRule`, the prompt answers
    /// `adminPrompt` and changes the rule when it allows, macOS's SleepDisabled is `sleepDisabled`, which `sim set` turns
    /// on and off from outside and Vortex turns only with the rule, Vortex's record of it is `ownSleepDisabled`, and
    /// every call is logged.
    static let qa: SystemClient = {
      let live = SystemClient.liveValue
      var client = SystemClient()
      client.applyTheme = { theme in await live.applyTheme(theme) }
      client.language = { QALifecycle.launchLanguage() }
      client.setLanguage = { language in
        QALifecycle.nextLanguage.setValue(language)
        QALog.record("system", "setLanguage", ["language": language.rawValue])
      }
      client.relaunch = { await QA.relaunch() }
      // Logged, never run: a QA run never moves itself, and no helper outlives a run to open another app.
      client.relaunchFrom = { app in QALog.record("system", "relaunchFrom", ["path": app.path]) }
      client.quit = {
        QALog.record("system", "quit")
        await QA.quit()
      }
      // Logged, never run: no helper outlives a run to open Vortex.
      client.reopenAfterQuit = { QALog.record("system", "reopenAfterQuit") }
      client.powerEvents = { QASystem.shared.powerEvents() }
      client.displaysOn = {}
      client.hasSleepRule = { simulation.sleepRule }
      client.setSleepRule = { change, prompt in
        let answer = simulation.adminPrompt
        let result: AdminChange = switch answer {
        case "cancel": .cancelled
        case "fail": .failed
        default: .done
        }
        if result == .done {
          QASimulation.update { simulation in
            simulation.sleepRule = change != .remove
            // Installing for sleep turns it off whoever set it; removing, only Vortex's own.
            if change == .installAndTurnOff || (change == .remove && simulation.ownSleepDisabled) {
              simulation.sleepDisabled = false
              simulation.ownSleepDisabled = false
            }
          }
          QASystem.shared.simulationChanged()
        }
        QALog.record("system", "setSleepRule", ["change": "\(change)", "prompt": prompt, "answer": answer])
        return result
      }
      client.isSleepDisabled = { simulation.sleepDisabled }
      client.sleepDisabledChanges = {
        // As live: an off it reports, after the on it saw, clears Vortex's record; a read alone never does.
        let changes = QASystem.shared.simulated(includingNow: false) { $0.sleepDisabled }
        return AsyncStream { continuation in
          let telling = Task {
            for await isOn in changes {
              if !isOn { QASimulation.update { $0.ownSleepDisabled = false } }
              continuation.yield(isOn)
            }
            continuation.finish()
          }
          continuation.onTermination = { _ in telling.cancel() }
        }
      }
      client.setSleepDisabled = { isDisabled in
        let now = simulation
        let isDone: Bool
        if isDisabled, !now.ownSleepDisabled, now.sleepDisabled {
          // On already, from outside: no record.
          isDone = true
        } else if !isDisabled, !now.sleepDisabled {
          QASimulation.update { $0.ownSleepDisabled = false }
          isDone = true
        } else if now.sleepRule {
          QASimulation.update {
            $0.sleepDisabled = isDisabled
            $0.ownSleepDisabled = isDisabled
          }
          isDone = true
        } else {
          isDone = false
        }
        QASystem.shared.simulationChanged()
        QALog.record("system", "setSleepDisabled", ["disabled": "\(isDisabled)", "done": "\(isDone)"])
        return isDone
      }
      client.undoSleepDisabledLeftOn = {
        guard simulation.ownSleepDisabled else { return false }
        let isOff = !simulation.sleepDisabled || simulation.sleepRule
        if isOff {
          QASimulation.update {
            $0.sleepDisabled = false
            $0.ownSleepDisabled = false
          }
          QASystem.shared.simulationChanged()
        }
        QALog.record("system", "undoSleepDisabledLeftOn", ["done": "\(isOff)"])
        return !isOff
      }
      client.sleepNow = { QALog.record("system", "sleepNow") }
      client.darkenBuiltInDisplay = { QALog.record("system", "darkenBuiltInDisplay") }
      return client
    }()
  }

  extension TextRecognitionClient {
    /// Every image says `recognizedText` and holds the QR code `qrCode` (empty: none). With `live` either is read in the
    /// image itself with Apple Vision, as plain Vortex reads it, so a run can go end to end on images it renders itself,
    /// and the warm-up warms Vision up. A picture's read takes `readDelay` first, and stops when cancelled. Only sizes
    /// are logged, never the text.
    static let qa: TextRecognitionClient = {
      let live = TextRecognitionClient.liveValue
      @Sendable func wait() async throws {
        let delay = simulation.readDelay
        if delay > 0 { try await Task.sleep(for: .seconds(delay)) }
      }
      var client = TextRecognitionClient()
      client.recognize = { image in
        QALog.record("textRecognition", "recognize", ["size": "\(Int(image.size.width))×\(Int(image.size.height))"])
        try await wait()
        let text = simulation.recognizedText
        return text == "live" ? try await live.recognize(image) : text
      }
      client.recognizeAsWritten = { image in
        QALog.record("textRecognition", "recognizeAsWritten", ["size": "\(Int(image.size.width))×\(Int(image.size.height))"])
        try await wait()
        let text = simulation.recognizedText
        return text == "live" ? try await live.recognizeAsWritten(image) : text
      }
      client.readQRCode = { image in
        QALog.record("textRecognition", "readQRCode", ["size": "\(Int(image.size.width))×\(Int(image.size.height))"])
        try await wait()
        let code = simulation.qrCode
        if code == "live" { return try await live.readQRCode(image) }
        return code.isEmpty ? nil : code
      }
      client.recognizeForSearch = { imageData in
        QALog.record("textRecognition", "recognizeForSearch", ["bytes": "\(imageData.count)"])
        let text = simulation.recognizedText
        return text == "live" ? try await live.recognizeForSearch(imageData) : text
      }
      // Logged as it starts and ends, so a run can time it; with `live` reads, Vision is warmed up for real.
      client.warmUp = {
        QALog.record("textRecognition", "warmUp")
        if simulation.recognizedText == "live" || simulation.qrCode == "live" { await live.warmUp() }
        QALog.record("textRecognition", "warmedUp")
      }
      return client
    }()
  }

  private extension Duration {
    var inSeconds: Double {
      Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
  }
#endif
