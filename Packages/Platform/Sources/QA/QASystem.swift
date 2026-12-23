#if DEBUG
  import AppKit
  import ComposableArchitecture
  import VortexCore

  /// The simulated system of a QA run: the pasteboard and the keychain in memory, shortcuts and notification buttons
  /// pressed by commands. `sim` scripts it.
  final class QASystem: Sendable {
    static let shared = QASystem()

    struct Clip: Sendable {
      var content: PasteboardContent
      var isConcealed: Bool
      var source: AppInfo?
      var changeCount: Int
    }

    /// What the simulated pasteboard holds; nil until something is copied.
    let pasteboard = LockIsolated<Clip?>(nil)
    /// Values by service, then account.
    let keychain = LockIsolated<[String: [String: String]]>([:])
    private let copyListeners = LockIsolated<[UUID: AsyncStream<PasteboardCopy>.Continuation]>([:])
    private let hotkeyListeners = LockIsolated<[UUID: (name: String, continuation: AsyncStream<Void>.Continuation)]>([:])
    private let pressListeners = LockIsolated<[UUID: AsyncStream<NotificationClient.Press>.Continuation]>([:])

    // MARK: - Pasteboard

    /// Copies made in other apps: only those `sim copy` makes.
    func copies() -> AsyncStream<PasteboardCopy> {
      AsyncStream { continuation in
        let id = UUID()
        copyListeners.withValue { $0[id] = continuation }
        continuation.onTermination = { _ in QASystem.shared.copyListeners.withValue { $0[id] = nil } }
      }
    }

    /// What Vortex puts on the pasteboard; like the real one, it never comes back as a copy.
    func write(_ content: PasteboardContent, isConcealed: Bool, source: AppInfo?) {
      let clip = pasteboard.withValue { clip in
        clip = Clip(content: content, isConcealed: isConcealed, source: source, changeCount: (clip?.changeCount ?? 0) + 1)
        return clip!
      }
      QALog.record("pasteboard", "write", ["content": Self.describe(clip), "source": source?.bundleID ?? ""])
    }

    /// A copy made in another app, or one Vortex made for the user (`event`), which listeners get alike.
    func copy(_ copy: PasteboardCopy, event: String = "copied in another app") {
      let clip = pasteboard.withValue { clip in
        clip = Clip(
          content: copy.content,
          isConcealed: copy.isConcealed,
          source: copy.source,
          changeCount: (clip?.changeCount ?? 0) + 1
        )
        return clip!
      }
      let listeners = copyListeners.value.values
      listeners.forEach { $0.yield(copy) }
      QALog.record("pasteboard", event, [
        "content": Self.describe(clip),
        "source": copy.source?.bundleID ?? "",
        "listeners": "\(listeners.count)",
      ])
    }

    func pasteboardDump() -> Any {
      guard let clip = pasteboard.value else { return NSNull() }
      return [
        "changeCount": clip.changeCount,
        "concealed": clip.isConcealed,
        "source": clip.source?.bundleID ?? NSNull(),
        "content": Self.describe(clip),
      ] as [String: Any]
    }

    /// For the log and the state: never what a concealed item holds, never a secret.
    private static func describe(_ clip: Clip) -> String {
      guard !clip.isConcealed else { return "<concealed>" }
      let text = switch clip.content {
      case let .text(text): "text: " + (text.count > 200 ? text.prefix(200) + "…" : text)
      case let .link(url): "link: " + url.absoluteString
      case let .image(data): "image: \(data.count) bytes"
      case let .files(urls): "files: " + urls.map(\.path).joined(separator: ", ")
      }
      return QALog.redact(text)
    }

    // MARK: - Shortcuts

    /// Presses of a shortcut: only those `entry kind=hotkey` makes. Nothing is registered with the system.
    func presses(_ name: String) -> AsyncStream<Void> {
      AsyncStream { continuation in
        let id = UUID()
        hotkeyListeners.withValue { $0[id] = (name, continuation) }
        continuation.onTermination = { _ in QASystem.shared.hotkeyListeners.withValue { $0[id] = nil } }
      }
    }

    func pressHotkey(_ name: String) -> Int {
      let listeners = hotkeyListeners.value.values.filter { $0.name == name }
      listeners.forEach { $0.continuation.yield() }
      QALog.record("hotkey", "press", ["name": name, "listeners": "\(listeners.count)"])
      return listeners.count
    }

    /// The shortcuts someone listens for now.
    func hotkeyNames() -> [String] {
      Set(hotkeyListeners.value.values.map(\.name)).sorted()
    }

    // MARK: - Keys under the keyboard lock

    private let keyListeners = LockIsolated<[UUID: AsyncStream<KeyboardKey>.Continuation]>([:])

    /// Keys pressed while the keyboard is locked: only those the shell's `keyboard key=` presses. A run never taps, so
    /// it never sees a real key.
    func keyPresses() -> AsyncStream<KeyboardKey> {
      AsyncStream { continuation in
        let id = UUID()
        keyListeners.withValue { $0[id] = continuation }
        continuation.onTermination = { _ in QASystem.shared.keyListeners.withValue { $0[id] = nil } }
      }
    }

    /// Logs the simulated key by name, as every simulated press is logged.
    func pressKey(_ key: KeyboardKey) -> Int {
      let listeners = keyListeners.value.values
      listeners.forEach { $0.yield(key) }
      QALog.record("keyboardLock", "press", ["key": "\(key)", "listeners": "\(listeners.count)"])
      return listeners.count
    }

    /// The lock ended: its keys end too, as the live client's do.
    func endKeyPresses() {
      let listeners = keyListeners.withValue { listeners in
        defer { listeners = [:] }
        return Array(listeners.values)
      }
      listeners.forEach { $0.finish() }
    }

    // MARK: - Notification buttons

    func buttonPresses() -> AsyncStream<NotificationClient.Press> {
      AsyncStream { continuation in
        let id = UUID()
        pressListeners.withValue { $0[id] = continuation }
        continuation.onTermination = { _ in QASystem.shared.pressListeners.withValue { $0[id] = nil } }
      }
    }

    func press(_ press: NotificationClient.Press) -> Int {
      let listeners = pressListeners.value.values
      listeners.forEach { $0.yield(press) }
      QALog.record("notifications", "button pressed", [
        "notification": press.notification,
        "button": press.button,
        "listeners": "\(listeners.count)",
      ])
      return listeners.count
    }

    // MARK: - Sleep and wake

    private let powerListeners = LockIsolated<[UUID: AsyncStream<PowerEvent>.Continuation]>([:])

    /// The Mac going to sleep and waking: only as `sim sleep` and `sim wake` say.
    func powerEvents() -> AsyncStream<PowerEvent> {
      AsyncStream { continuation in
        let id = UUID()
        powerListeners.withValue { $0[id] = continuation }
        continuation.onTermination = { _ in QASystem.shared.powerListeners.withValue { $0[id] = nil } }
      }
    }

    func power(_ event: PowerEvent) -> Int {
      let listeners = powerListeners.value.values
      listeners.forEach { $0.yield(event) }
      QALog.record("system", event == .willSleep ? "sleep" : "wake", ["listeners": "\(listeners.count)"])
      return listeners.count
    }

    // MARK: - Calls of local programs

    private let localCallListeners = LockIsolated<[UUID: AsyncStream<LocalCall>.Continuation]>([:])
    /// The processes that said they are chats of the Claude app.
    let claudeAppProcesses = LockIsolated<Set<String>>([])

    /// Calls at the socket file: only those `sim call` makes. A run opens no socket.
    func localCalls() -> AsyncStream<LocalCall> {
      AsyncStream { continuation in
        let id = UUID()
        localCallListeners.withValue { $0[id] = continuation }
        continuation.onTermination = { _ in QASystem.shared.localCallListeners.withValue { $0[id] = nil } }
      }
    }

    func call(_ request: HTTPRequest) -> Int {
      let listeners = localCallListeners.value.values
      @Sendable func log(_ event: String, _ detail: [String: String]) {
        let from = ["path": request.path, "pid": request.headers["x-pid"] ?? ""]
        QALog.record("localSocket", event, from.merging(detail) { $1 })
      }
      log("call", ["listeners": "\(listeners.count)"])
      if request.headers["x-entry"] == "claude-desktop", let pid = request.headers["x-pid"] {
        claudeAppProcesses.withValue { _ = $0.insert(pid) }
      }
      let call = LocalCall(
        request: request,
        answer: { log("answer", ["status": "\($0.status)"]) },
        hold: {
          let (closed, end) = AsyncStream.makeStream(of: Never.self)
          return LocalLine(
            send: { log("line", ["line": $0]) },
            end: {
              log("line", ["line": $0])
              end.finish()
            },
            closed: { for await _ in closed {} }, close: { end.finish() }
          )
        }
      )
      listeners.forEach { $0.yield(call) }
      return listeners.count
    }

    // MARK: - The battery, the lid and the heat

    private let simulationListeners = LockIsolated<[UUID: @Sendable (QASimulation) -> Void]>([:])

    /// What `read` takes from the simulation: now, unless `includingNow` is false, then each change to it.
    func simulated<Value: Equatable & Sendable>(
      includingNow: Bool = true,
      _ read: @escaping @Sendable (QASimulation) -> Value
    ) -> AsyncStream<Value> {
      AsyncStream { continuation in
        let id = UUID()
        let last = LockIsolated(read(QASimulation.current.value))
        if includingNow { continuation.yield(last.value) }
        simulationListeners.withValue {
          $0[id] = { simulation in
            let value = read(simulation)
            let isNew = last.withValue { last in
              defer { last = value }
              return last != value
            }
            if isNew { continuation.yield(value) }
          }
        }
        continuation.onTermination = { _ in QASystem.shared.simulationListeners.withValue { $0[id] = nil } }
      }
    }

    /// `sim set`, or a simulated client, changed the simulation: whoever listens to a value of it hears it, if it
    /// changed.
    func simulationChanged() {
      let simulation = QASimulation.current.value
      simulationListeners.value.values.forEach { $0(simulation) }
    }

    // MARK: - The `sim` command

    /// `sim` shows the simulation; `sim set key=value…` changes it; `sim copy text=|link=|file=|image= [concealed=true]
    /// [source=<bundle id>]` copies in another app; `sim press notification=<id> button=<id>` presses a notification's
    /// button; `sim shell match=<text> exit=<code> [stdout=] [stderr=] [delay=<seconds>] [echo=true]` scripts the commands
    /// that contain the text (a delay that reaches the time limit ends it there: exit 143, timed out);
    /// `sim shell clear` forgets the scripts. `sim internet url=<start> [status=<code>] [file=<fixture>]
    /// [headers=<Name: value; …>]` scripts the answer to requests whose URL starts so, in place of a script for the same
    /// start, the body read from the run's fixtures folder at each request; `sim internet clear` forgets them.
    /// `sim sleep` and `sim wake` put the Mac to sleep and wake it, for whoever listens. `sim call path=<path> [pid=]
    /// [attended=] [entry=] [app=] [file=<fixture>]` is a program's call at the socket file, its body the file's in the
    /// run's fixtures folder and the rest its `x-…` headers; the log shows the answer, and each line said on a held one.
    @MainActor
    func simulate(_ arguments: [String: String]) throws -> Any? {
      var values = arguments
      let actions = ["set", "copy", "press", "shell", "internet", "call", "sleep", "wake"].filter { values[$0] == "" }
      guard actions.count <= 1 else { throw QAError("sim takes one of set, copy, press, shell, internet, call, sleep or wake") }
      actions.first.map { values[$0] = nil }
      switch actions.first {
      case nil:
        guard values.isEmpty else { throw QAError("sim takes set, copy, press, shell, internet, call, sleep or wake") }
        return QAState.json(QASimulation.current.value)

      case "internet":
        if values["clear"] != nil {
          QASimulation.update { $0.internetScripts = [] }
          return nil
        }
        let script = try Self.internetScript(from: values)
        QASimulation.update { simulation in
          simulation.internetScripts.removeAll { $0.url == script.url }
          simulation.internetScripts.append(script)
        }
        return QAState.json(QASimulation.current.value.internetScripts)

      case "call":
        guard call(try Self.localCall(from: values)) > 0 else { throw QAError("nothing listens at the socket file") }
        return nil

      case "sleep":
        return ["listeners": power(.willSleep)]

      case "wake":
        return ["listeners": power(.didWake)]

      case "set":
        let changes = values
        try QASimulation.update { try $0.set(changes) }
        QALog.record("qa", "sim set", changes)
        simulationChanged()
        return QAState.json(QASimulation.current.value)

      case "copy":
        copy(try Self.copy(from: values))
        return nil

      case "press":
        guard let notification = values["notification"], let button = values["button"] else {
          throw QAError("sim press needs notification=<id> button=<id>")
        }
        guard press(NotificationClient.Press(notification: notification, button: button)) > 0 else {
          throw QAError("nothing listens for notification buttons")
        }
        return nil

      default:
        if values["clear"] != nil {
          QASimulation.update { $0.commandRules = [] }
          return nil
        }
        let rule = try Self.rule(from: values)
        QASimulation.update { $0.commandRules.append(rule) }
        return QAState.json(QASimulation.current.value.commandRules)
      }
    }

    static func copy(from values: [String: String]) throws -> PasteboardCopy {
      let content: PasteboardContent
      if let text = values["text"] {
        content = .text(text)
      } else if let link = values["link"] {
        guard let url = URL(string: link), url.scheme != nil else { throw QAError("not a link: \(link)") }
        content = .link(url)
      } else if let file = values["file"] {
        // Like image=: a copied file is drawn and looked at, so it must be QA's.
        guard QAPaths.isSafe(file) else { throw QAError("file= takes a file inside the QA folder or a temporary folder") }
        content = .files([URL(fileURLWithPath: file)])
      } else if let image = values["image"] {
        guard QAPaths.isSafe(image), let data = FileManager.default.contents(atPath: image) else {
          throw QAError("image= takes a PNG file inside the QA folder or a temporary folder")
        }
        content = .image(data)
      } else {
        throw QAError("sim copy needs text=, link=, file= or image=")
      }
      let source = values["source"].map { AppInfo(bundleID: $0, name: QAFixtures.name(of: $0)) }
      let front = values["source"] ?? QASimulation.current.value.frontApp
      return PasteboardCopy(content: content, isConcealed: values["concealed"] == "true", source: source, frontApps: [front])
    }

    static func rule(from values: [String: String]) throws -> QASimulation.CommandRule {
      guard let match = values["match"], !match.isEmpty else {
        throw QAError("sim shell needs match=<text> and exit=<code>, or clear")
      }
      guard let exitCode = values["exit"].flatMap({ Int32($0) }) else { throw QAError("sim shell needs exit=<code>") }
      let delay = try values["delay"].map { text in
        guard let seconds = Double(text), seconds.isFinite, seconds >= 0 else {
          throw QAError("delay= takes seconds, not \(text)")
        }
        return seconds
      }
      return QASimulation.CommandRule(
        match: match,
        exitCode: exitCode,
        stdout: values["stdout"] ?? "",
        stderr: values["stderr"] ?? "",
        delay: delay ?? 0,
        echo: values["echo"] == "true"
      )
    }

    static func internetScript(from values: [String: String]) throws -> QASimulation.InternetScript {
      guard let url = values["url"], url.hasPrefix("https://") else {
        throw QAError("sim internet needs url=<the start of https URLs> [status=] [file=] [headers=], or clear")
      }
      let status = try values["status"].map { text in
        guard let status = Int(text), (100...599).contains(status) else {
          throw QAError("status= takes an HTTP status, not \(text)")
        }
        return status
      }
      if let file = values["file"], QAPaths.fixture(file) == nil {
        throw QAError("file= takes a file in the run's fixtures folder, by its path there, not \(file)")
      }
      var headers: [String: String] = [:]
      for header in (values["headers"] ?? "").split(separator: ";") {
        guard let colon = header.firstIndex(of: ":") else { throw QAError("headers= takes Name: value; …, not \(header)") }
        let name = header[..<colon].trimmingCharacters(in: .whitespaces)
        headers[name] = header[header.index(after: colon)...].trimmingCharacters(in: .whitespaces)
      }
      return QASimulation.InternetScript(url: url, status: status ?? 200, headers: headers, file: values["file"])
    }

    static func localCall(from values: [String: String]) throws -> HTTPRequest {
      guard let path = values["path"], path.hasPrefix("/") else {
        throw QAError("sim call needs path=</path> [pid=] [attended=] [entry=] [app=] [file=]")
      }
      var body = Data()
      if let file = values["file"] {
        guard let data = QAPaths.fixture(file).flatMap({ FileManager.default.contents(atPath: $0.path) }) else {
          throw QAError("file= takes a file in the run's fixtures folder, by its path there, not \(file)")
        }
        body = data
      }
      var headers: [String: String] = [:]
      for name in ["pid", "attended", "entry", "app"] { headers["x-\(name)"] = values[name] }
      return HTTPRequest(method: "POST", path: path, headers: headers, body: body)
    }

    // MARK: - Apps in front

    private let activationListeners = LockIsolated<[UUID: AsyncStream<String>.Continuation]>([:])
    private let terminationListeners = LockIsolated<[UUID: AsyncStream<String>.Continuation]>([:])

    func activations() -> AsyncStream<String> {
      AsyncStream { continuation in
        let id = UUID()
        activationListeners.withValue { $0[id] = continuation }
        continuation.onTermination = { _ in QASystem.shared.activationListeners.withValue { $0[id] = nil } }
      }
    }

    func terminations() -> AsyncStream<String> {
      AsyncStream { continuation in
        let id = UUID()
        terminationListeners.withValue { $0[id] = continuation }
        continuation.onTermination = { _ in QASystem.shared.terminationListeners.withValue { $0[id] = nil } }
      }
    }

    /// The frames `app frames=` gave the app's windows.
    func windowFrames(of bundleID: String) -> [CGRect] {
      (QASimulation.current.value.windowFrames[bundleID] ?? []).compactMap { values in
        values.count == 4 ? CGRect(x: values[0], y: values[1], width: values[2], height: values[3]) : nil
      }
    }

    /// `app activate=<bundle id>` brings an app to the front; `app quit=<bundle id>` quits it, and Finder comes to the
    /// front if it was there; `app frames=<bundle id>:<x,y,w,h;…>` sets where its windows are, front to back, in AppKit's
    /// screen coordinates (nothing after the colon: no windows).
    @MainActor
    func app(_ arguments: [String: String]) throws {
      let known = Set(["activate", "quit", "frames"])
      guard !arguments.isEmpty, Set(arguments.keys).isSubset(of: known) else {
        throw QAError("app takes activate=<bundle id>, quit=<bundle id> or frames=<bundle id>:<x,y,w,h;…>")
      }
      if let frames = arguments["frames"] {
        let (bundleID, rects) = try Self.frames(frames)
        QASimulation.update { $0.windowFrames[bundleID] = rects.isEmpty ? nil : rects.map { [$0.minX, $0.minY, $0.width, $0.height] } }
        QALog.record("apps", "windows", ["bundleID": bundleID, "frames": "\(rects.count)"])
      }
      if let bundleID = arguments["quit"] {
        let wasInFront = QASimulation.current.value.frontApp == bundleID
        QASimulation.update { $0.windowFrames[bundleID] = nil }
        terminationListeners.value.values.forEach { $0.yield(bundleID) }
        QALog.record("apps", "quit", ["bundleID": bundleID])
        if wasInFront { activate(QAFixtures.finder) }
      }
      if let bundleID = arguments["activate"] {
        activate(bundleID)
      }
    }

    private func activate(_ bundleID: String) {
      QASimulation.update { $0.frontApp = bundleID }
      activationListeners.value.values.forEach { $0.yield(bundleID) }
      QALog.record("apps", "activate", ["bundleID": bundleID])
    }

    /// `com.apple.systempreferences:100,200,800,600;0,0,10,10` → the bundle id and its frames.
    static func frames(_ text: String) throws -> (bundleID: String, frames: [CGRect]) {
      guard let colon = text.firstIndex(of: ":"), colon != text.startIndex else {
        throw QAError("frames= takes <bundle id>:<x,y,w,h;…>, not \(text)")
      }
      let bundleID = String(text[..<colon])
      let list = text[text.index(after: colon)...]
      let frames = try list.split(separator: ";").map { part -> CGRect in
        let numbers = part.split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard numbers.count == 4, let x = numbers[0], let y = numbers[1], let width = numbers[2], let height = numbers[3],
              [x, y, width, height].allSatisfy(\.isFinite), width > 0, height > 0
        else { throw QAError("a frame is x,y,width,height with a positive size, not \(part)") }
        return CGRect(x: x, y: y, width: width, height: height)
      }
      return (bundleID, frames)
    }
  }
#endif
