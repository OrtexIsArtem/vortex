import ComposableArchitecture
import SwiftUI

/// A button of Home's utilities dock: one running utility action as the shell offers it, with its marks. Home draws it;
/// what a click does is the shell's (`UtilitiesDock.run`).
public struct UtilitiesDockButton: Identifiable, Equatable {
  /// The action's id, `<feature id>.<name>`.
  public var id: String
  /// The SF Symbol on its round button.
  public var symbol: String
  /// Its name, for VoiceOver and its tooltip: "Copy Text".
  public var label: LocalizedStringResource
  /// The keys of the action's shortcut, as the menus show them ("⌃⌥T"), which its tooltip names; nil while none is set.
  public var keys: String?
  /// The permission the action needs, while it reads `notGranted`: the button's yellow warning.
  public var warning: Permission?
  /// The state the action switches, as its feature shows it (`UtilityButtonState`); nil for an action that just runs.
  public var state: UtilityButtonState?

  public init(
    id: String,
    symbol: String,
    label: LocalizedStringResource,
    keys: String? = nil,
    warning: Permission? = nil,
    state: UtilityButtonState? = nil
  ) {
    self.id = id
    self.symbol = symbol
    self.label = label
    self.keys = keys
    self.warning = warning
    self.state = state
  }
}

/// What a utility's button shows of the state its action switches, as Stay Awake's cup shows its mode: how lit it is,
/// and a caption beside it, the state's name and a line on what it does, while the pointer is over the button and while
/// `showsCaption` says, as for a moment after a click. The feature writes its own action's entry, by the action's id, in
/// `@Shared(.utilityButtons)` from its reducer, and takes it out as it stops; the shell hands it to Home's strip with
/// the button. A click on a button that shows a state leaves the strip out, so the new state shows where the user
/// clicked.
public struct UtilityButtonState: Equatable, Sendable {
  /// How lit the button is, from gray to full.
  public enum Look: String, Equatable, Sendable {
    /// Gray, as the strip's other buttons.
    case plain
    /// A ring and the symbol in the text's color.
    case ring
    /// Filled in the text's color, the symbol in the window's.
    case filled
  }

  public var look: Look
  /// The caption's first line, the state's name: "Stay awake".
  public var title: LocalizedStringResource
  /// Its second, what the state does: "Won't sleep while the lid is open."
  public var line: LocalizedStringResource
  /// The caption shows without the pointer over the button.
  public var showsCaption: Bool

  public init(look: Look, title: LocalizedStringResource, line: LocalizedStringResource, showsCaption: Bool = false) {
    self.look = look
    self.title = title
    self.line = line
    self.showsCaption = showsCaption
  }
}

extension SharedReaderKey where Self == InMemoryKey<[String: UtilityButtonState]>.Default {
  /// The utility buttons that show a state, by action id (`UtilityButtonState`). A feature writes only its own actions'
  /// entries, from its reducer; nil takes one out.
  public static var utilityButtons: Self {
    Self[.inMemory("utilityButtons"), default: [:]]
  }
}

/// Home's utilities dock, as the shell gives it to Home's tab: the running utility actions, in catalog order, whether the
/// strip is out, and what the clicks do.
///
/// Home draws the button at the right end of its notch row, which is the pencil (Edit Home) itself while the dock has
/// no button, and the strip at the window's right: the buttons in one column, then the pencil, set apart. The shell owns
/// whether the strip is out, grows the window by it (`WindowSize.dock`), puts it away on the button again, Esc, a click
/// outside, another tab or the window closing, and runs what is chosen after making the window what it needs.
public struct UtilitiesDock {
  public var buttons: [UtilitiesDockButton]
  /// The strip is out at the window's right.
  public var isOpen: Bool
  /// The utilities button: the strip comes out, or goes.
  public var toggle: @MainActor () -> Void
  /// A click on Home outside the strip: it goes.
  public var close: @MainActor () -> Void
  /// A button of the strip, by its action's id: the strip goes, then the action runs as its shortcut runs it.
  public var run: @MainActor (_ id: String) -> Void

  public init(
    buttons: [UtilitiesDockButton],
    isOpen: Bool,
    toggle: @escaping @MainActor () -> Void,
    close: @escaping @MainActor () -> Void,
    run: @escaping @MainActor (_ id: String) -> Void
  ) {
    self.buttons = buttons
    self.isOpen = isOpen
    self.toggle = toggle
    self.close = close
    self.run = run
  }
}

extension EnvironmentValues {
  /// Home's utilities dock, from the shell; nil outside it, as in a preview, where Home's button is the pencil.
  @Entry public var utilitiesDock: UtilitiesDock? = nil
}
