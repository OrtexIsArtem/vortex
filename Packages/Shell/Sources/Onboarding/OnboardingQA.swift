#if DEBUG
  import AppKit
  import ComposableArchitecture
  import VortexCore
  import VortexPlatform

  /// The onboarding's part of QA mode: `onboarding press=…`, `onboarding open`, `onboarding reset`, and the
  /// `onboarding` section of the state dump. Presses do only what the user could: the window must show, and the
  /// button must be there.
  @MainActor
  enum OnboardingQA {
    static func install(store: StoreOf<ShellFeature>) {
      QA.registerState(section: "onboarding") { State(store.onboarding) }
      QA.register(command: "onboarding") { arguments in
        if let press = arguments["press"] {
          try self.press(press, store: store)
        } else if arguments["open"] != nil {
          guard !store.onboarding.progress.completed else {
            throw QAError("the onboarding is completed; `onboarding reset` starts it again")
          }
          store.send(.continueSetupTapped)
        } else if arguments["reset"] != nil {
          store.send(.onboarding(.reset))
        } else {
          throw QAError(
            "onboarding takes press=next|skip|connect|close|escape|start|restart|restartNow|later|back|getStarted|turnOn:<p>|"
              + "row:<p>|pane:<p>|loginItem:on|off|loginItems|feature:<id>, open, or reset"
          )
        }
      }
    }

    /// Presses a button the way the user would, or throws when the button isn't there.
    static func press(_ button: String, store: StoreOf<ShellFeature>) throws {
      let state = store.onboarding
      guard state.isVisible else { throw QAError("the onboarding window is hidden") }
      let parts = button.split(separator: ":", maxSplits: 1).map(String.init)
      let name = parts[0]
      let permission = parts.count > 1 ? Permission(rawValue: parts[1]) : nil
      func need(_ condition: Bool, _ reason: String) throws {
        guard condition else { throw QAError(reason) }
      }
      let isFlow = state.presentation == .flow(.window)
      let isSingle = state.single != nil && !state.isPanel
      let action: OnboardingFeature.Action
      switch name {
      case "next":
        try need(isFlow && state.buttons.nextVisible && !state.leavingFinishes, "Next isn't shown")
        action = .nextTapped
      case "skip":
        try need(isFlow && state.buttons.skipVisible, "Skip isn't shown")
        action = .skipTapped
      case "connect":
        // "Connect Claude Code": on the page of a program's features, while one isn't connected, and once at a time.
        guard case let .step(id) = state.page, state.choosable.contains(where: { $0.id == id && $0.companion != nil })
        else { throw QAError("Connect is only on the page of a program's features") }
        try need(isFlow && state.buttons.skipVisible && state.connecting.isEmpty, "Connect isn't shown, or connects already")
        action = .connectTapped
      case "close":
        try need(!state.isPanel, "the panel has no close control")
        action = .closeTapped
      case "escape":
        try need(isSingle, "Esc closes only a single page")
        action = .escapePressed
      case "getStarted":
        try need(isFlow && state.page == .welcome, "Get started is only on Welcome")
        action = .getStartedTapped
      case "start":
        if isFlow, state.page == .welcome {
          action = .getStartedTapped
        } else if isFlow, state.leavingFinishes, state.buttons.nextVisible {
          // The last page's Next.
          action = .nextTapped
        } else {
          try need(isFlow && state.page == .done && !state.finishRestarts, "Start using Vortex isn't shown")
          action = .finishTapped
        }
      case "restart":
        if isFlow, state.page == .done {
          try need(state.finishRestarts, "Done's button reads Start using Vortex")
          action = .finishTapped
        } else {
          // "Restart now", "Restart to check", or a single page's "Restart Vortex": only where one shows.
          let shown = state.shownPermission.map { state.showsRestartToCheck($0) } == true
          try need(
            (isFlow && (state.showsRestartNow || shown)) || (isSingle && (state.waitsForRelaunch || shown)),
            "no restart button or link shows here"
          )
          action = .restartTapped
        }
      case "restartNow":
        try need(isFlow && state.showsRestartNow, "Restart now isn't shown")
        action = .restartTapped
      case "later":
        try need(isSingle && state.waitsForRelaunch, "Later shows only on a single page that waits for a relaunch")
        action = .laterTapped
      case "back":
        try need(state.isPanel, "Back is only on the guide panel")
        action = .backTapped
      case "turnOn":
        guard let permission else { throw QAError("turnOn:<notifications|accessibility|screenRecording|pasteboard>") }
        let hasRow = state.isPanel
          ? state.guided == permission
          : state.single?.permission == permission || (isFlow && state.rows(on: state.page).contains(permission))
        try need(hasRow, "\(permission) has no row here")
        action = .turnOnTapped(permission)
      case "row":
        guard let permission else { throw QAError("row:<permission>") }
        try need(isFlow && state.page == .done && state.rowState(permission) == .off, "\(permission)'s row isn't a button")
        action = .doneRowTapped(permission)
      case "pane":
        guard let permission else { throw QAError("pane:<permission>") }
        try need(!state.isPanel && state.showsRecheckHint(permission), "the pane button isn't shown")
        action = .openPaneTapped(permission)
      case "loginItem":
        try need(isFlow && state.page == .basics, "Open at login is only on Basics")
        action = .loginItemToggled(parts.count > 1 && parts[1] == "on")
      case "feature":
        // A feature's checkbox on the Features page.
        guard parts.count > 1 else { throw QAError("feature:<feature id>") }
        try need(isFlow && state.page == .features, "feature checkboxes are only on the Features page")
        try need(state.choosable.contains { $0.id == parts[1] }, "\(parts[1]) isn't on the Features page")
        action = .featureToggled(parts[1])
      case "loginItems":
        try need(isFlow && state.page == .basics && state.loginItem == .requiresApproval, "the login item's Open System Settings isn't shown")
        action = .openLoginItemsTapped
      default:
        throw QAError("unknown button \(button)")
      }
      store.send(.onboarding(action))
    }

    /// The `onboarding` section of the state dump.
    struct State: Encodable {
      struct Row: Encodable {
        var permission: Permission
        var status: PermissionStatus?
        /// unknown, off, on, afterRestart.
        var checkbox: PermissionRowState
        var required: Bool
        /// "required" or "optional" while the row shows that tag.
        var tag: String?
      }

      struct Frame: Encodable {
        var x, y, width, height: Double
        var visible: Bool
      }

      var page: String
      /// window, guide, single, blocked or hidden.
      var mode: String
      var single: String?
      var singleKind: String?
      var closing: Bool
      var rows: [Row]
      var doneRows: [Row]
      var skipVisible: Bool
      var nextVisible: Bool
      var nextEnabled: Bool
      /// Leaving the page ends the onboarding: Next reads "Start using Vortex".
      var leavingFinishes: Bool
      var navigationLocked: Bool
      /// Done's button: start or restartAndStart; enabled only when nothing required is missing.
      var finish: String
      var finishEnabled: Bool
      var restartNow: Bool
      var notificationHint: Bool
      var recheckHint: [Permission]
      var guided: Permission?
      /// The panel stepped aside while another app is in front.
      var panelHidden: Bool
      var guideArmed: Permission?
      /// A relaunch was asked for; nothing else is taken until the process is gone.
      var relaunching: Bool
      var loginItem: String
      /// "Open at login" as Basics shows it, and whether the user set it there.
      var openAtLogin: Bool
      var openAtLoginTouched: Bool
      /// What Done's hint says: hoverOrIcon, hoverOrShortcut, hover, clickOrIcon, clickOrShortcut, click or icon.
      var doneHint: String
      var completed: Bool
      /// After an update, the pages still to show, the next as a single page closes.
      var afterUpdate: [Permission]
      /// The Features page: what it offers, in order, and what is checked.
      var choosable: [FeatureID]
      var chosen: [FeatureID]
      /// The last click on "Connect Claude Code": what it still has to connect, and why it couldn't connect a feature.
      var connecting: [FeatureID]
      var connectProblems: [FeatureID: String]
      var saved: OnboardingProgress
      var windows: [String: Frame]
      /// For each illustration mounted in the window or the panel: whether Core Animation plays its pointer and switch.
      var illustrationsAnimating: [Bool]

      @MainActor init(_ state: OnboardingFeature.State) {
        func row(_ permission: Permission) -> Row {
          Row(
            permission: permission,
            status: state.statuses[permission],
            checkbox: state.rowState(permission),
            required: state.catalog.entry(for: permission)?.isRequired == true,
            tag: state.rowTag(permission)?.rawValue
          )
        }
        page = state.page.id
        mode = state.mode
        if let single = state.single {
          self.single = single.permission.rawValue
          singleKind = single.kind.rawValue
          closing = single.isClosing
          rows = [row(single.permission)]
        } else {
          single = nil
          singleKind = nil
          closing = false
          rows = state.rows(on: state.page).map(row)
        }
        doneRows = state.doneRows.map(row)
        let buttons = state.buttons
        skipVisible = buttons.skipVisible
        nextVisible = buttons.nextVisible
        nextEnabled = buttons.nextEnabled
        leavingFinishes = state.leavingFinishes
        navigationLocked = state.isNavigationLocked
        finish = state.finishRestarts ? "restartAndStart" : "start"
        finishEnabled = state.finishEnabled
        restartNow = state.showsRestartNow
        notificationHint = state.isNotificationHintVisible
        recheckHint = Permission.allCases.filter(state.showsRecheckHint)
        guided = state.guided
        panelHidden = state.isPanelHidden
        guideArmed = state.guideArmed
        relaunching = state.isRelaunching
        loginItem = "\(state.loginItem)"
        openAtLogin = state.openAtLoginShown
        openAtLoginTouched = state.openAtLoginChoice != nil
        doneHint = switch state.doneHintText {
        case .hoverOrIcon: "hoverOrIcon"
        case .hoverOrShortcut: "hoverOrShortcut"
        case .hover: "hover"
        case .clickOrIcon: "clickOrIcon"
        case .clickOrShortcut: "clickOrShortcut"
        case .click: "click"
        case .icon: "icon"
        }
        completed = state.progress.completed
        afterUpdate = state.afterUpdate
        choosable = state.choosable.map(\.id)
        chosen = state.choosable.map(\.id).filter(state.chosen.contains)
        connecting = state.connecting
        connectProblems = state.connectProblems
        saved = state.progress
        var windows: [String: Frame] = [:]
        let controller = OnboardingWindowController.shared
        for (id, window) in [("onboarding", controller.window as NSWindow?), ("onboarding-panel", controller.panel)] {
          guard let window else { continue }
          let frame = window.frame
          windows[id] = Frame(
            x: frame.minX, y: frame.minY, width: frame.width, height: frame.height, visible: window.isVisible
          )
        }
        self.windows = windows
        func flipViews(in view: NSView?) -> [SwitchFlipView] {
          guard let view else { return [] }
          return ((view as? SwitchFlipView).map { [$0] } ?? []) + view.subviews.flatMap { flipViews(in: $0) }
        }
        illustrationsAnimating = (flipViews(in: controller.window?.contentView) + flipViews(in: controller.panel?.contentView))
          .map(\.isAnimating)
      }
    }
  }
#endif
