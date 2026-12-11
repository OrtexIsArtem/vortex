#if DEBUG
  import ComposableArchitecture
  import VortexCore
  import VortexPlatform

  extension KeepAwakeModule {
    private static var isRegistered = false

    /// QA mode's `keepawake` command, which stands for the user:
    /// - `press=cancel`: «Cancel» on the countdown;
    /// - `press=remove`: «Remove permission» on its settings page, read as the page showed.
    /// The cup is the shell's `utilities press id=keepawake.mode`; the battery, the lid, the heat, the rule and the
    /// administrator's prompt are `sim set`. The state section `keepawake` has the mode, the caption and whether it shows,
    /// whether a switch is under way, whether the rule is in place, the next battery alarm and the countdown.
    static func registerQACommands() {
      guard QA.isActive, !isRegistered else { return }
      isRegistered = true
      QA.registerState(section: "keepawake") { QAState(store.state) }
      QA.register(command: "keepawake") { arguments in
        switch arguments["press"] {
        case "cancel":
          guard store.countdown != nil else { throw QAError("no countdown runs") }
          store.send(.cancelTapped)
        case "remove":
          guard store.hasRule else { throw QAError("no permission to remove: its settings page shows none") }
          store.send(.removeRuleTapped)
        default:
          throw QAError("keepawake takes press=cancel|remove")
        }
      }
    }

    /// Stay Awake in the state dump.
    struct QAState: Encodable {
      var mode: String
      /// What the caption says now, shown or under the pointer: "mode:<mode>", "passwordOnce", "cancelled", "failed" or
      /// "stillAwake".
      var caption: String
      var showsCaption: Bool
      var isSwitching: Bool
      var hasRule: Bool
      var batteryAlarm: Int?
      /// "battery <level> <seconds left>s" or "heat <seconds left>s"; nil without one.
      var countdown: String?

      init(_ state: KeepAwakeFeature.State) {
        mode = state.mode.rawValue
        caption = switch state.words {
        case let .mode(mode): "mode:\(mode.rawValue)"
        case .passwordOnce: "passwordOnce"
        case .cancelled: "cancelled"
        case .failed: "failed"
        case .stillAwake: "stillAwake"
        }
        showsCaption = state.showsCaption
        isSwitching = state.isSwitching
        hasRule = state.hasRule
        batteryAlarm = state.batteryAlarm
        countdown = state.countdown.map { countdown in
          switch countdown.reason {
          case let .battery(level): "battery \(level) \(countdown.secondsLeft)s"
          case .heat: "heat \(countdown.secondsLeft)s"
          }
        }
      }
    }
  }
#endif
