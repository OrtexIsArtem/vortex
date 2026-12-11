import ComposableArchitecture
import Foundation
import VortexCore
import VortexPlatform

/// Stay Awake: one button in Home's utilities strip cycles how the Mac sleeps, Standard → Stay awake → Stay awake with
/// the lid closed → Standard, the cup brighter with each, and a caption beside it says which. Stay awake holds a power
/// assertion; with the lid closed SleepDisabled comes on too, through a sudoers rule macOS's administrator prompt
/// installs the first time. On battery at 15% or less, and in lid-closed mode when the Mac runs hot, a countdown over the
/// window lets the Mac sleep after 10 s unless cancelled. The mode is never saved: every launch and stop is Standard.
@Reducer
struct KeepAwakeFeature: Sendable {
  static let id: FeatureID = "keepawake"
  /// Its one utility action: the cup in the strip.
  static let actionID = "\(id).mode"
  /// How long the caption shows after a click.
  static let captionTime: Duration = .seconds(3)
  /// How long the first-time line shows before macOS's prompt comes.
  static let promptDelay: Duration = .milliseconds(1500)
  /// How long the countdown runs before the Mac sleeps.
  static let countdownSeconds = 10
  /// The battery levels at which the countdown comes, on battery while the Mac is kept awake: the first, then the next
  /// after each Cancel.
  static let batteryAlarms = [15, 10, 5]

  enum Mode: String, Equatable, Sendable {
    /// macOS decides, as without Vortex.
    case standard
    /// No idle sleep while the lid is open: a power assertion; the display still sleeps.
    case awake
    /// Neither the lid nor idleness: SleepDisabled through the rule, and the assertion.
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
    var mode = Mode.standard
    /// SleepDisabled stays on as Vortex turned it on, as `sudo -n` couldn't turn it off: the cup stays filled, and the
    /// next click turns it off through macOS's prompt, which removes the rule too.
    var isStillAwake = false
    /// A switch is under way: to lid-closed mode, macOS's prompt or the first `sudo -n`; out of it, the `sudo -n` that
    /// turns SleepDisabled off; or out of a Mac still awake, macOS's prompt. Clicks wait for it.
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
    /// macOS's prompt to install the rule ended.
    case ruleInstalled(AdminChange)
    /// SleepDisabled turned on through the rule, or didn't.
    case sleepDisabled(Bool)
    /// SleepDisabled went off (true), or stayed on (false), as the mode went back to Standard.
    case undone(Bool)
    /// SleepDisabled that Vortex left on stays on as the utility starts: `sudo -n` couldn't turn it off.
    case stillAwake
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
    /// The wait before the first prompt: a stop meanwhile keeps the prompt away.
    case prompt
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
        // What a crash or a force quit left on, as Vortex turned it on; the shell's launch tried already, before any
        // feature started. One set outside Vortex stays. Still on, the cup says so.
        return .run { send in
          if await system.undoSleepDisabledLeftOn() { await send(.stillAwake) }
        }

      case .stopped:
        guard state.isRunning else { return .none }
        state.isRunning = false
        state.showsCaption = false
        // A switch under way ends here; one that still turns SleepDisabled on turns it off as it lands. An undo that
        // fails leaves Vortex's record for the next launch.
        state.isSwitching = false
        return .merge(
          .cancel(id: CancelID.caption),
          .cancel(id: CancelID.prompt),
          standard(&state, undoSleepDisabled: state.mode == .lidClosed)
        )

      case .buttonTapped:
        guard state.isRunning, !state.isSwitching, state.countdown == nil else { return .none }
        switch state.mode {
        case .standard:
          state.mode = .awake
          return .merge(
            showCaption(.mode(.awake), &state),
            .run { _ in await power.preventIdleSleep(true) },
            watchBattery()
          )
        case .awake:
          state.isSwitching = true
          guard system.hasSleepRule() else {
            // The first time: the line says the password comes once, then macOS's prompt comes, and the line stays
            // while it shows.
            state.caption = .passwordOnce
            state.showsCaption = true
            let prompt = String(localized: "Vortex wants to keep your Mac awake with the lid closed.", bundle: .module)
            return .merge(
              .cancel(id: CancelID.caption),
              .run { send in
                try await clock.sleep(for: Self.promptDelay)
                await send(.ruleInstalled(await system.setSleepRule(true, prompt)))
              }
              .cancellable(id: CancelID.prompt)
            )
          }
          return turnSleepDisabledOn()
        case .lidClosed:
          guard state.isStillAwake else {
            return .merge(showCaption(.mode(.standard), &state), standard(&state, undoSleepDisabled: true))
          }
          // Only root can turn it off now: macOS's prompt runs the rule's remove script, SleepDisabled off first.
          state.isSwitching = true
          state.caption = .stillAwake
          state.showsCaption = true
          let prompt = String(localized: "Vortex wants to let your Mac sleep again.", bundle: .module)
          return .merge(
            .cancel(id: CancelID.caption),
            .run { send in await send(.ruleRemoved(await system.setSleepRule(false, prompt))) }
          )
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
          return showCaption(change == .cancelled ? .cancelled : .failed, &state)
        }

      case let .sleepDisabled(isDone):
        // Stopped meanwhile: what came on goes off again.
        guard state.isSwitching else { return undoSleepDisabled(if: isDone) }
        state.isSwitching = false
        guard isDone else { return showCaption(.failed, &state) }
        state.mode = .lidClosed
        state.isHot = false
        state.isHeatSeen = false
        state.isLidClosed = nil
        return .merge(showCaption(.mode(.lidClosed), &state), watchLidAndHeat(), countdownIfDue(&state))

      case let .undone(isOff):
        state.isSwitching = false
        guard !isOff else { return .none }
        return stillAwake(&state)

      case .stillAwake:
        return stillAwake(&state)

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
        // Nobody cancelled: back to Standard, and the Mac sleeps once SleepDisabled is off, as it can't before; still on,
        // it doesn't sleep, and the cup says so.
        return standard(&state, undoSleepDisabled: state.mode == .lidClosed, thenSleep: true)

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
        return .run { send in await send(.ruleRemoved(await system.setSleepRule(false, prompt))) }

      case let .ruleRemoved(change):
        state.isRemovingRule = false
        let wasStillAwake = state.isStillAwake
        if wasStillAwake, state.isSwitching {
          // From the cup: done, the Mac sleeps as usual again; else it still won't, and the caption says so again.
          state.isSwitching = false
          guard change == .done else { return showCaption(.stillAwake, &state) }
        }
        guard change == .done else { return .none }
        state.hasRule = false
        // SleepDisabled went off with it, as root.
        if wasStillAwake {
          state.isStillAwake = false
          return .merge(showCaption(.mode(.standard), &state), standard(&state, undoSleepDisabled: false))
        }
        guard state.mode == .lidClosed else { return .none }
        // SleepDisabled went with the rule: what is left is the assertion, Stay awake, which heat doesn't end.
        state.mode = .awake
        let heat = state.countdown?.reason == .heat ? endCountdown(&state) : .none
        return .merge(heat, .cancel(id: CancelID.lid), .cancel(id: CancelID.heat))
      }
    }
    // The cup in the strip follows the state: its look, its caption's words, whether the caption shows.
    Reduce { state, _ in
      let words = state.words
      let button = state.isRunning
        ? UtilityButtonState(look: state.mode.look, title: words.title, line: words.line, showsCaption: state.showsCaption)
        : nil
      if state.buttons[Self.actionID] != button {
        state.$buttons.withLock { $0[Self.actionID] = button }
      }
      return .none
    }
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

  /// SleepDisabled on through the rule; the switch lands in `sleepDisabled`.
  private func turnSleepDisabledOn() -> Effect<Action> {
    .run { send in await send(.sleepDisabled(await system.setSleepDisabled(true))) }
  }

  private func undoSleepDisabled(if isNeeded: Bool) -> Effect<Action> {
    guard isNeeded else { return .none }
    return .run { _ in _ = await system.setSleepDisabled(false) }
  }

  /// Back to Standard: the Mac sleeps as macOS decides. The assertion goes, and SleepDisabled with `undoSleepDisabled`,
  /// then with `thenSleep` the Mac sleeps; the watches go, and the countdown with its cover. Clicks wait while
  /// SleepDisabled goes off, which `undone` tells: one that fails leaves the Mac awake, which the cup says, and it doesn't
  /// sleep.
  private func standard(_ state: inout State, undoSleepDisabled undo: Bool, thenSleep: Bool = false) -> Effect<Action> {
    state.mode = .standard
    state.isStillAwake = false
    // A click meanwhile would ask for the assertion still held, which changes nothing, and lose it to the late release.
    if undo { state.isSwitching = true }
    state.battery = nil
    state.batteryAlarm = Self.batteryAlarms.first
    state.isHot = false
    state.isHeatSeen = false
    state.isLidClosed = nil
    return .merge(
      endCountdown(&state),
      .cancel(id: CancelID.battery),
      .cancel(id: CancelID.lid),
      .cancel(id: CancelID.heat),
      .run { send in
        let isOff = undo ? await system.setSleepDisabled(false) : true
        await power.preventIdleSleep(false)
        if isOff, thenSleep { await system.sleepNow() }
        if undo { await send(.undone(isOff)) }
      }
    )
  }

  /// SleepDisabled stays on: the cup stays filled, as the Mac does stay awake, and the next click asks for the password.
  private func stillAwake(_ state: inout State) -> Effect<Action> {
    guard state.isRunning else { return .none }
    state.mode = .lidClosed
    state.isStillAwake = true
    return showCaption(.stillAwake, &state)
  }

  /// The countdown, when one is due: on battery at the next alarm's level, in either mode; in lid-closed mode, in a hot
  /// spell not counted down yet. Never over another feature's cover, which it would take the place of, as keyboard
  /// cleaning's lock screen and its only way to unlock; nor while a switch is under way or one runs already. The next
  /// battery or heat notification tries again.
  private func countdownIfDue(_ state: inout State) -> Effect<Action> {
    guard state.countdown == nil, !state.isSwitching, state.cover == nil else { return .none }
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
    case .passwordOnce, .stillAwake: KeepAwakeFeature.Mode.lidClosed.name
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
    }
  }
}
