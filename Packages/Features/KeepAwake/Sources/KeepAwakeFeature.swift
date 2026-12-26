import ComposableArchitecture
import Foundation
import VortexCore
import VortexPlatform

/// Stay Awake: one button in Home's utilities strip shows how the Mac sleeps and cycles it, Standard → Stay awake →
/// Stay awake with the lid closed → Standard, the cup brighter with each, and a caption beside it says which. The cup
/// mirrors macOS: SleepDisabled on, whoever turned it on, is lid-closed mode; otherwise Stay awake while Vortex holds its
/// power assertion, and Standard if not. Lid-closed mode needs a sudoers rule, which macOS's administrator prompt
/// installs once, either way. On battery at 15% or less, and in lid-closed mode when the Mac runs hot, a countdown over
/// the window lets the Mac sleep after 10 s unless cancelled. The automatic undo, at launch, start and stop, turns off
/// only what Vortex turned on.
@Reducer
struct KeepAwakeFeature: Sendable {
  static let id: FeatureID = "keepawake"
  /// Its one utility action: the cup in the strip.
  static let actionID = "\(id).mode"
  /// How long the caption shows after a click.
  static let captionTime: Duration = .seconds(3)
  /// How long a first-time line shows before macOS's prompt comes.
  static let promptDelay: Duration = .milliseconds(1500)
  /// How long the countdown runs before the Mac sleeps.
  static let countdownSeconds = 10
  /// The battery levels at which the countdown comes, on battery while the Mac is kept awake: the first, then the next
  /// after each Cancel.
  static let batteryAlarms = [15, 10, 5]

  enum Mode: String, Equatable, Sendable {
    /// macOS decides, as without Vortex.
    case standard
    /// No idle sleep while the lid is open: Vortex's power assertion; the display still sleeps.
    case awake
    /// Neither the lid nor idleness: SleepDisabled, whoever turned it on.
    case lidClosed

    /// How lit the cup is: brighter with each mode.
    var look: UtilityButtonState.Look {
      switch self {
      case .standard: .plain
      case .awake: .ring
      case .lidClosed: .filled
      }
    }
  }

  /// What the caption beside the cup says: a name, and one line.
  enum Caption: Equatable, Sendable {
    /// The mode's name and what it does.
    case mode(Mode)
    /// Before macOS's prompt, the first time lid-closed mode turns on: the password comes once.
    case passwordOnce
    /// The prompt was cancelled: the mode stays Stay awake.
    case cancelled
    /// The rule didn't go in, or SleepDisabled didn't turn on: the mode stays Stay awake.
    case failed
    /// SleepDisabled stays on, as `sudo -n` couldn't turn it off: the next click asks macOS's prompt.
    case stillAwake
    /// Before macOS's prompt, as a click on the filled cup finds no rule: the password comes once, for sleep.
    case passwordForSleep
    /// That prompt was cancelled: SleepDisabled stays on.
    case sleepCancelled
    /// That prompt failed: SleepDisabled stays on.
    case sleepFailed
  }

  /// Why the Mac sleeps in a moment.
  enum Reason: Equatable, Sendable {
    /// On battery below this level, one of `batteryAlarms`.
    case battery(Int)
    /// Lid-closed mode, and the Mac runs hot.
    case heat
  }

  struct Countdown: Equatable, Sendable {
    var reason: Reason
    var secondsLeft: Int
  }

  @ObservableState
  struct State: Equatable {
    /// The utility runs: started at launch or as it is added, until it stops.
    var isRunning = false
    /// macOS's SleepDisabled, as last read, whoever turned it on.
    var isSleepDisabled = false
    /// Vortex holds its power assertion.
    var holdsAssertion = false
    /// `sudo -n` couldn't turn SleepDisabled off: the next click on the filled cup asks for the password instead.
    var isStillAwake = false
    /// A switch is under way: SleepDisabled going on or off, by `sudo -n` or macOS's prompt. Clicks wait for it, and
    /// macOS's word meanwhile waits for its landing, which settles the cup.
    var isSwitching = false
    /// What the caption says while it shows by itself; under the pointer otherwise, the mode's own words (`words`).
    var caption = Caption.mode(.standard)
    /// The caption shows without the pointer over the cup: for a moment after a click, and while macOS's prompt shows.
    var showsCaption = false
    /// The rule is in place, as last read: the settings page offers to remove it.
    var hasRule = false
    /// macOS's prompt to remove the rule shows.
    var isRemovingRule = false
    /// The battery as last told while the Mac is kept awake.
    var battery: Battery?
    /// The level the next countdown comes at, on battery; nil once the last was cancelled. Plugging in starts over.
    var batteryAlarm: Int? = KeepAwakeFeature.batteryAlarms.first
    /// The Mac runs hot, as last told in lid-closed mode.
    var isHot = false
    /// The countdown for this hot spell has started: after Cancel only a new one counts down again.
    var isHeatSeen = false
    /// Whether the lid is closed, as last told in lid-closed mode; nil before the first word.
    var isLidClosed: Bool?
    /// The countdown before the Mac sleeps, while its cover shows.
    var countdown: Countdown?
    /// The cup's look and caption in Home's strip: only this feature writes its own entry.
    @Shared(.utilityButtons) var buttons
    /// The cover over the window: the countdown. Only this feature writes its own.
    @Shared(.windowCover) var cover
    /// What stays on the Mac once it has stopped: the rule. Only this feature writes its own.
    @Shared(.leftovers) var leftovers

    /// The mode the cup shows: a function of macOS's SleepDisabled and Vortex's assertion.
    var mode: Mode {
      isSleepDisabled ? .lidClosed : holdsAssertion ? .awake : .standard
    }

    /// What the caption beside the cup says now: the caption while it shows by itself, else the mode's own words.
    var words: Caption {
      showsCaption ? caption : isStillAwake ? .stillAwake : .mode(mode)
    }
  }

  enum Action: Equatable {
    /// The utility starts, at launch or as it is added.
    case started
    /// It stops: turned off, removed or paused.
    case stopped
    /// The cup in the strip.
    case buttonTapped
    case captionEnded
    /// macOS's prompt to install the rule, for lid-closed mode, ended.
    case ruleInstalled(AdminChange)
    /// SleepDisabled turned on through the rule, or didn't.
    case sleepDisabled(Bool)
    /// SleepDisabled went off (true), or stayed on (false), as a click on the filled cup or a countdown's end asked.
    case undone(Bool)
    /// macOS's prompt that installs the rule and turns SleepDisabled off, for sleep, ended.
    case sleepAllowed(AdminChange)
    /// macOS's SleepDisabled as it changed, whoever changed it.
    case sleepDisabledChanged(Bool)
    case batteryChanged(Battery)
    case lidChanged(isClosed: Bool)
    case heatChanged(isHot: Bool)
    /// A second of the countdown went.
    case tick
    /// «Cancel» on the countdown.
    case cancelTapped
    /// Its settings page showed: whether the rule is in place is read again.
    case settingsShown
    /// «Remove permission» on its settings page.
    case removeRuleTapped
    /// macOS's prompt to remove the rule ended.
    case ruleRemoved(AdminChange)
  }

  @Dependency(\.continuousClock) var clock
  @Dependency(\.powerClient) var power
  @Dependency(\.systemClient) var system

  private enum CancelID {
    case caption
    /// The wait before a first-time prompt: a stop meanwhile keeps the prompt away.
    case prompt
    case sleepDisabled
    case battery
    case lid
    case heat
    case countdown
  }

  var body: some ReducerOf<Self> {
    Reduce { state, action in
      switch action {
      case .started:
        guard !state.isRunning else { return .none }
        state.isRunning = true
        return .merge(
          watchSleepDisabled(),
          // The automatic undo: what a crash or a force quit left on of Vortex's own goes. Then the cup mirrors macOS,
          // whoever turned SleepDisabled on.
          .run { send in
            _ = await system.undoSleepDisabledLeftOn()
            await send(.sleepDisabledChanged(system.isSleepDisabled()))
          }
        )

      case .stopped:
        guard state.isRunning else { return .none }
        state.isRunning = false
        state.hasRule = system.hasSleepRule()
        state.showsCaption = false
        // A switch under way ends here; one that still turns SleepDisabled on is undone as it lands.
        state.isSwitching = false
        state.isStillAwake = false
        let held = state.holdsAssertion
        state.holdsAssertion = false
        state.isSleepDisabled = false
        state.battery = nil
        state.batteryAlarm = Self.batteryAlarms.first
        state.isHot = false
        state.isHeatSeen = false
        state.isLidClosed = nil
        return .merge(
          endCountdown(&state),
          .cancel(id: CancelID.caption),
          .cancel(id: CancelID.prompt),
          .cancel(id: CancelID.sleepDisabled),
          .cancel(id: CancelID.battery),
          .cancel(id: CancelID.lid),
          .cancel(id: CancelID.heat),
          // The automatic undo: Vortex's own SleepDisabled goes, one set outside Vortex stays.
          .run { _ in
            _ = await system.undoSleepDisabledLeftOn()
            if held { await power.preventIdleSleep(false) }
          }
        )

      case .buttonTapped:
        // A switch, «Remove permission»'s prompt or the countdown under way: clicks wait.
        guard state.isRunning, !state.isSwitching, !state.isRemovingRule, state.countdown == nil else { return .none }
        // A stale cup: the click brings it to the truth, with that mode's caption, and does nothing else.
        let isOn = system.isSleepDisabled()
        guard isOn == state.isSleepDisabled else {
          let mirror = set(sleepDisabled: isOn, &state)
          return .merge(mirror, showCaption(.mode(state.mode), &state))
        }
        switch state.mode {
        case .standard:
          let assertion = set(assertion: true, &state)
          return .merge(assertion, showCaption(.mode(.awake), &state))
        case .awake:
          state.isSwitching = true
          guard system.hasSleepRule() else {
            // The first time: the line says the password comes once; macOS's prompt follows, the line staying.
            let prompt = String(localized: "Vortex wants to keep your Mac awake with the lid closed.", bundle: .module)
            return askLater(.passwordOnce, .install, prompt, &state) { .ruleInstalled($0) }
          }
          return turnSleepDisabledOn()
        case .lidClosed:
          state.isSwitching = true
          // Off for real, whoever turned it on: without a rule that works, through the password, once.
          guard system.hasSleepRule(), !state.isStillAwake else {
            let prompt = String(localized: "Vortex wants to let your Mac sleep again.", bundle: .module)
            return askLater(.passwordForSleep, .installAndTurnOff, prompt, &state) { .sleepAllowed($0) }
          }
          return .run { send in await send(.undone(await system.setSleepDisabled(false))) }
        }

      case .captionEnded:
        state.showsCaption = false
        return .none

      case let .ruleInstalled(change):
        if change == .done { state.hasRule = true }
        // Stopped meanwhile: nothing more turns on.
        guard state.isSwitching else { return .none }
        switch change {
        case .done:
          return turnSleepDisabledOn()
        case .cancelled, .failed:
          state.isSwitching = false
          // The landing reads macOS again: on meanwhile from outside, lid-closed mode is there anyway.
          let mirror = set(sleepDisabled: system.isSleepDisabled(), &state)
          let caption: Caption = state.mode == .lidClosed ? .mode(.lidClosed) : change == .cancelled ? .cancelled : .failed
          return .merge(mirror, showCaption(caption, &state))
        }

      case let .sleepDisabled(isDone):
        // Stopped meanwhile: what came on is Vortex's own, and goes again.
        guard state.isSwitching else {
          return isDone ? .run { _ in _ = await system.undoSleepDisabledLeftOn() } : .none
        }
        state.isSwitching = false
        // The landing settles the cup: on as `sudo` says, which macOS may apply a moment later, or as macOS reads.
        let isOn = isDone || system.isSleepDisabled()
        let mirror = set(sleepDisabled: isOn, &state)
        return .merge(mirror, showCaption(isOn ? .mode(.lidClosed) : .failed, &state))

      case let .undone(isOff):
        state.isSwitching = false
        guard state.isRunning else { return .none }
        guard isOff else {
          // Still on: the cup stays filled, and the next click asks for the password.
          state.isStillAwake = true
          let mirror = set(sleepDisabled: system.isSleepDisabled(), &state)
          return .merge(mirror, showCaption(.stillAwake, &state))
        }
        let mirror = set(sleepDisabled: false, assertion: false, &state)
        return .merge(mirror, showCaption(.mode(state.mode), &state))

      case let .sleepAllowed(change):
        if change == .done { state.hasRule = true }
        guard state.isSwitching else { return .none }
        state.isSwitching = false
        guard change == .done else {
          // The landing reads macOS again: off meanwhile from outside, the Mac sleeps anyway.
          let mirror = set(sleepDisabled: system.isSleepDisabled(), &state)
          let caption: Caption = state.isSleepDisabled ? change == .cancelled ? .sleepCancelled : .sleepFailed : .mode(state.mode)
          return .merge(mirror, showCaption(caption, &state))
        }
        let mirror = set(sleepDisabled: false, assertion: false, &state)
        return .merge(mirror, showCaption(.mode(state.mode), &state))

      case let .sleepDisabledChanged(isOn):
        // macOS's word moves the cup, without a caption; a switch under way settles as it lands.
        guard state.isRunning, !state.isSwitching else { return .none }
        return set(sleepDisabled: isOn, &state)

      case let .batteryChanged(battery):
        guard state.mode != .standard else { return .none }
        state.battery = battery
        // Plugged in: the alarms start over, and a battery's countdown ends.
        var ended = Effect<Action>.none
        if !battery.isOnBattery {
          state.batteryAlarm = Self.batteryAlarms.first
          if case .battery = state.countdown?.reason { ended = endCountdown(&state) }
        }
        return .merge(ended, countdownIfDue(&state))

      case let .lidChanged(isClosed):
        let wasClosed = state.isLidClosed
        state.isLidClosed = isClosed
        // Only as it closes: a lid closed already when the mode came on, as with a display of its own, stays as it is.
        guard state.mode == .lidClosed, isClosed, wasClosed == false else { return .none }
        return .run { _ in await system.darkenBuiltInDisplay() }

      case let .heatChanged(isHot):
        state.isHot = isHot
        // Cooled: the next critical spell counts down again.
        if !isHot { state.isHeatSeen = false }
        return countdownIfDue(&state)

      case .tick:
        guard var countdown = state.countdown else { return .none }
        countdown.secondsLeft -= 1
        guard countdown.secondsLeft <= 0 else {
          state.countdown = countdown
          return .none
        }
        // Nobody cancelled: back to Standard, and the Mac sleeps. In lid-closed mode SleepDisabled goes off first,
        // whoever turned it on, as macOS sleeps no Mac with it on; still on, it doesn't sleep, and the cup says so.
        let old = state.mode
        let undo = old == .lidClosed
        let held = state.holdsAssertion
        state.holdsAssertion = false
        if undo { state.isSwitching = true }
        let ended = endCountdown(&state)
        let follow = follow(from: old, &state)
        return .merge(
          ended,
          follow,
          .run { send in
            let isOff = undo ? await system.setSleepDisabled(false) : true
            if held { await power.preventIdleSleep(false) }
            if isOff { await system.sleepNow() }
            if undo { await send(.undone(isOff)) }
          }
        )

      case .cancelTapped:
        guard let countdown = state.countdown else { return .none }
        if case let .battery(threshold) = countdown.reason {
          state.batteryAlarm = Self.batteryAlarms.first { $0 < threshold }
        }
        return endCountdown(&state)

      case .settingsShown:
        state.hasRule = system.hasSleepRule()
        return .none

      case .removeRuleTapped:
        guard state.hasRule, !state.isRemovingRule else { return .none }
        state.isRemovingRule = true
        let prompt = String(
          localized: "Vortex wants to remove its permission to keep your Mac awake with the lid closed.",
          bundle: .module
        )
        return .run { send in await send(.ruleRemoved(await system.setSleepRule(.remove, prompt))) }

      case let .ruleRemoved(change):
        state.isRemovingRule = false
        guard change == .done else { return .none }
        state.hasRule = false
        // Vortex's own SleepDisabled went with the rule; one set outside Vortex stays, and the cup stays filled.
        guard state.isRunning, !state.isSwitching else { return .none }
        return set(sleepDisabled: system.isSleepDisabled(), &state)
      }
    }
    // The cup in the strip follows the state: its look, its caption's words, whether the caption shows. So does what its
    // catalog page says once it has stopped: that the rule stays, while it does, and how to delete it.
    Reduce { state, _ in
      let words = state.words
      let button = state.isRunning
        ? UtilityButtonState(look: state.mode.look, title: words.title, line: words.line, showsCaption: state.showsCaption)
        : nil
      if state.buttons[Self.actionID] != button {
        state.$buttons.withLock { $0[Self.actionID] = button }
      }
      let leftover = state.isRunning || !state.hasRule ? nil : Leftover(
        text: String(localized: "The administrator permission stays on this Mac: a small file that lets sleep be turned on and off without a password. To delete it, run this in Terminal:", bundle: .module),
        command: SystemClient.sleepRuleRemoval
      )
      if state.leftovers[Self.id] != leftover {
        state.$leftovers.withLock { $0[Self.id] = leftover }
      }
      return .none
    }
  }

  /// What the cup follows: macOS's SleepDisabled, whoever set it, and Vortex's assertion, which the client takes or lets
  /// go. The watches and the countdown follow the mode they make.
  private func set(sleepDisabled: Bool? = nil, assertion: Bool? = nil, _ state: inout State) -> Effect<Action> {
    let old = state.mode
    var effects: [Effect<Action>] = []
    if let sleepDisabled {
      state.isSleepDisabled = sleepDisabled
      if !sleepDisabled { state.isStillAwake = false }
    }
    if let assertion, assertion != state.holdsAssertion {
      state.holdsAssertion = assertion
      effects.append(.run { _ in await power.preventIdleSleep(assertion) })
    }
    effects.append(follow(from: old, &state))
    return .merge(effects)
  }

  /// The watches and the countdown follow the mode: the battery outside Standard; the lid and the heat in lid-closed
  /// mode, whose heat countdown ends with it; a countdown due now starts.
  private func follow(from old: Mode, _ state: inout State) -> Effect<Action> {
    let new = state.mode
    guard new != old else { return .none }
    var effects: [Effect<Action>] = []
    if old == .lidClosed || new == .lidClosed {
      if state.countdown?.reason == .heat { effects.append(endCountdown(&state)) }
      state.isHot = false
      state.isHeatSeen = false
      state.isLidClosed = nil
      effects.append(new == .lidClosed ? watchLidAndHeat() : .merge(.cancel(id: CancelID.lid), .cancel(id: CancelID.heat)))
    }
    if new == .standard {
      state.battery = nil
      state.batteryAlarm = Self.batteryAlarms.first
      effects += [endCountdown(&state), .cancel(id: CancelID.battery)]
    } else if old == .standard {
      effects.append(watchBattery())
    }
    // Lid-closed mode without the rule: a countdown under way can't end in sleep, as only the rule lets Vortex turn
    // SleepDisabled off; it ends here, and Vortex's assertion stays as it is.
    if new == .lidClosed, state.countdown != nil, !system.hasSleepRule() {
      effects.append(endCountdown(&state))
    }
    effects.append(countdownIfDue(&state))
    return .merge(effects)
  }

  /// The caption for a moment; a new one starts the moment again.
  private func showCaption(_ caption: Caption, _ state: inout State) -> Effect<Action> {
    state.caption = caption
    state.showsCaption = true
    return .run { send in
      try await clock.sleep(for: Self.captionTime)
      await send(.captionEnded)
    }
    .cancellable(id: CancelID.caption, cancelInFlight: true)
  }

  /// A first-time line, then, a moment later, macOS's prompt for `change`, the line staying while it shows; the prompt
  /// lands in `landing`. A stop meanwhile keeps it away.
  private func askLater(
    _ line: Caption,
    _ change: SleepRuleChange,
    _ prompt: String,
    _ state: inout State,
    landing: @escaping @Sendable (AdminChange) -> Action
  ) -> Effect<Action> {
    state.caption = line
    state.showsCaption = true
    return .merge(
      .cancel(id: CancelID.caption),
      .run { send in
        try await clock.sleep(for: Self.promptDelay)
        await send(landing(await system.setSleepRule(change, prompt)))
      }
      .cancellable(id: CancelID.prompt)
    )
  }

  /// SleepDisabled on through the rule; the switch lands in `sleepDisabled`.
  private func turnSleepDisabledOn() -> Effect<Action> {
    .run { send in await send(.sleepDisabled(await system.setSleepDisabled(true))) }
  }

  /// The countdown, when one is due: on battery at the next alarm's level, in either mode; in lid-closed mode, in a hot
  /// spell not counted down yet. In lid-closed mode only with the rule, as its end turns SleepDisabled off. Never over
  /// another feature's cover, which it would take the place of, as keyboard cleaning's lock screen and its only way to
  /// unlock; nor while a switch is under way or one runs already. The next battery or heat notification tries again.
  private func countdownIfDue(_ state: inout State) -> Effect<Action> {
    guard state.countdown == nil, !state.isSwitching, state.cover == nil else { return .none }
    guard state.mode != .lidClosed || system.hasSleepRule() else { return .none }
    if state.mode != .standard, let battery = state.battery, battery.isOnBattery,
       let alarm = state.batteryAlarm, battery.level <= alarm,
       let threshold = Self.batteryAlarms.last(where: { $0 >= battery.level }) {
      return startCountdown(.battery(threshold), &state)
    }
    if state.mode == .lidClosed, state.isHot, !state.isHeatSeen {
      state.isHeatSeen = true
      return startCountdown(.heat, &state)
    }
    return .none
  }

  /// The countdown over the window, which the shell opens for it.
  private func startCountdown(_ reason: Reason, _ state: inout State) -> Effect<Action> {
    state.countdown = Countdown(reason: reason, secondsLeft: Self.countdownSeconds)
    state.$cover.withLock { $0 = WindowCover(feature: Self.id) }
    return .run { send in
      for await _ in clock.timer(interval: .seconds(1)) {
        await send(.tick)
      }
    }
    .cancellable(id: CancelID.countdown, cancelInFlight: true)
  }

  /// The countdown ends, and its cover with it, which closes the window.
  private func endCountdown(_ state: inout State) -> Effect<Action> {
    guard state.countdown != nil else { return .none }
    state.countdown = nil
    if state.cover?.feature == Self.id { state.$cover.withLock { $0 = nil } }
    return .cancel(id: CancelID.countdown)
  }

  /// macOS's SleepDisabled as it changes, whoever changes it, while the utility runs.
  private func watchSleepDisabled() -> Effect<Action> {
    .run { send in
      for await isOn in system.sleepDisabledChanges() {
        await send(.sleepDisabledChanged(isOn))
      }
    }
    .cancellable(id: CancelID.sleepDisabled, cancelInFlight: true)
  }

  /// The battery while the Mac is kept awake: each change from now on.
  private func watchBattery() -> Effect<Action> {
    .run { send in
      for await battery in power.battery() {
        await send(.batteryChanged(battery))
      }
    }
    .cancellable(id: CancelID.battery, cancelInFlight: true)
  }

  /// The lid and the heat while lid-closed mode is on.
  private func watchLidAndHeat() -> Effect<Action> {
    .merge(
      .run { send in
        for await isClosed in power.lidClosed() {
          await send(.lidChanged(isClosed: isClosed))
        }
      }
      .cancellable(id: CancelID.lid, cancelInFlight: true),
      .run { send in
        for await isHot in power.isOverheating() {
          await send(.heatChanged(isHot: isHot))
        }
      }
      .cancellable(id: CancelID.heat, cancelInFlight: true)
    )
  }
}

extension KeepAwakeFeature.Mode {
  /// The mode's name, the caption's first line.
  var name: LocalizedStringResource {
    switch self {
    case .standard: LocalizedStringResource("Standard", bundle: .atURL(Bundle.module.bundleURL))
    case .awake: LocalizedStringResource("Stay awake", bundle: .atURL(Bundle.module.bundleURL))
    case .lidClosed: LocalizedStringResource("Stay awake, lid closed", bundle: .atURL(Bundle.module.bundleURL))
    }
  }

  /// What the mode does, in one line.
  var line: LocalizedStringResource {
    switch self {
    case .standard: LocalizedStringResource("Your Mac sleeps as usual.", bundle: .atURL(Bundle.module.bundleURL))
    case .awake: LocalizedStringResource("Won't sleep while the lid is open.", bundle: .atURL(Bundle.module.bundleURL))
    case .lidClosed:
      LocalizedStringResource(
        "Won't sleep, even with the lid closed, until you turn it off.", bundle: .atURL(Bundle.module.bundleURL)
      )
    }
  }
}

extension KeepAwakeFeature.Caption {
  /// The caption's first line: the mode it is about.
  var title: LocalizedStringResource {
    switch self {
    case let .mode(mode): mode.name
    case .passwordOnce, .stillAwake, .passwordForSleep, .sleepCancelled, .sleepFailed: KeepAwakeFeature.Mode.lidClosed.name
    case .cancelled, .failed: KeepAwakeFeature.Mode.awake.name
    }
  }

  var line: LocalizedStringResource {
    switch self {
    case let .mode(mode):
      mode.line
    case .passwordOnce:
      LocalizedStringResource(
        "To keep your Mac awake with the lid closed, macOS asks for an administrator password once.",
        bundle: .atURL(Bundle.module.bundleURL)
      )
    case .cancelled:
      LocalizedStringResource(
        "The password wasn't entered, so your Mac still sleeps when the lid closes.",
        bundle: .atURL(Bundle.module.bundleURL)
      )
    case .failed:
      LocalizedStringResource(
        "It couldn't be turned on, so your Mac still sleeps when the lid closes.", bundle: .atURL(Bundle.module.bundleURL)
      )
    case .stillAwake:
      LocalizedStringResource(
        "Your Mac still won't sleep. Click again, and macOS asks for an administrator password to let it sleep.",
        bundle: .atURL(Bundle.module.bundleURL)
      )
    case .passwordForSleep:
      LocalizedStringResource(
        "To let your Mac sleep again, macOS asks for an administrator password once.",
        bundle: .atURL(Bundle.module.bundleURL)
      )
    case .sleepCancelled:
      LocalizedStringResource(
        "The password wasn't entered, so your Mac still won't sleep.", bundle: .atURL(Bundle.module.bundleURL)
      )
    case .sleepFailed:
      LocalizedStringResource(
        "It couldn't be turned off, so your Mac still won't sleep.", bundle: .atURL(Bundle.module.bundleURL)
      )
    }
  }
}
