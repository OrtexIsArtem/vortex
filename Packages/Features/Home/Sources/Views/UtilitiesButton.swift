import SwiftUI
import VortexCore

/// Home's utilities button, in its slot at the right end of the notch row or wherever the editor put it: the utilities,
/// whose strip comes out at the window's right, or the pencil, Edit Home itself, while the dock offers nothing. What a
/// click on the utilities does is the shell's.
struct UtilitiesButton: View {
  /// Its slot at the row's right end, as wide as its target: the 28 pt circle in the middle, 8 pt from the window's edge.
  static let slot = VortexMetrics.hitTarget

  /// What the button is.
  enum Mode: Equatable {
    case utilities
    case pencil

    /// The pencil while the dock has no button, as without the shell.
    init(_ dock: UtilitiesDock?) {
      self = (dock?.buttons.isEmpty ?? true) ? .pencil : .utilities
    }
  }

  let dock: UtilitiesDock?
  /// Out of its slot, over the row and the widgets.
  var isFloating = false
  let edit: @MainActor () -> Void

  var body: some View {
    switch Mode(dock) {
    case .pencil:
      RoundButton(symbol: "pencil", label: Text("Edit Home", bundle: .module), isFloating: isFloating, action: edit)
    case .utilities:
      if let dock {
        // A permission one of them needs is off: the yellow dot of the first, as the strip marks its button.
        let warning = dock.buttons.lazy.compactMap(\.warning).first
        RoundButton(
          symbol: "wrench.and.screwdriver",
          label: Text("Utilities", bundle: .module),
          isSelected: dock.isOpen,
          isFloating: isFloating,
          action: dock.toggle
        ) {
          if let warning {
            WarningMark(warning, style: .dot, size: 7).offset(x: 1, y: -1)
          }
        }
      }
    }
  }
}

/// The dock's strip at the window's right: its buttons in one column, the first beside the utilities button, then, set
/// apart, the pencil, which is Home's own and no utility. Each button puts the strip away as it runs, but one that shows
/// the state its action switches, which stays, lit as its state says, its caption beside it.
struct UtilitiesStrip: View {
  let dock: UtilitiesDock
  /// The utilities button's middle, from the window's top.
  let buttonY: CGFloat
  let edit: @MainActor () -> Void

  var body: some View {
    VStack(spacing: 0) {
      ForEach(dock.buttons) { button in
        StripButton(button: button) { dock.run(button.id) }
      }
      Rectangle()
        .fill(VortexColor.line)
        .frame(width: 20, height: 1)
        .padding(.vertical, 6)
        .accessibilityHidden(true)
      RoundButton(symbol: "pencil", label: Text("Edit Home", bundle: .module), action: edit)
    }
    .padding(.top, Self.top(buttonY: buttonY, buttons: dock.buttons.count))
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(VortexColor.panel)
    .overlay(alignment: .leading) {
      Rectangle().fill(VortexColor.line).frame(width: 1)
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Text("Utilities", bundle: .module))
  }

  /// The column's top: its first button's middle at the utilities button's, `buttonY`, moved up only as far as the
  /// column, its buttons, the 13 pt line and the pencil, needs to stay inside the window.
  static func top(buttonY: CGFloat, buttons: Int) -> CGFloat {
    let height = CGFloat(buttons + 1) * VortexMetrics.hitTarget + 13
    return min(buttonY - VortexMetrics.hitTarget / 2, WindowSize.regular.size.height - height)
  }

  /// "Copy Text (⌃⌥T)", and on a second line the permission that is off.
  static func help(_ button: UtilitiesDockButton) -> Text {
    var text = Text(button.label)
    if let keys = button.keys { text = text + Text(verbatim: " (\(keys))") }
    if let warning = button.warning { text = text + Text(verbatim: "\n") + Text(warning.offLabel) }
    return text
  }
}

/// A button of the strip: its action's round button, with its warning, and, for one that shows a state, lit as the state
/// says, its caption beside it while the pointer is over it and while the state shows it, which Home draws over
/// everything (`StripCaption`).
private struct StripButton: View {
  let button: UtilitiesDockButton
  let action: @MainActor () -> Void
  @State private var isHovered = false

  var body: some View {
    RoundButton(
      symbol: button.symbol,
      label: Text(button.label),
      help: UtilitiesStrip.help(button),
      // The caption says more: no tooltip over it.
      showsHelp: button.state == nil,
      look: button.state?.look ?? .plain,
      action: action
    ) {
      if let warning = button.warning {
        WarningMark(warning, size: 9).offset(x: 3, y: -2)
      }
    }
    .onHover { isHovered = $0 }
    .accessibilityValue(button.warning.map { Text($0.offLabel) } ?? button.state.map { Text($0.title) } ?? Text(verbatim: ""))
    .anchorPreference(key: StripCaption.Key.self, value: .bounds) { anchor in
      guard let state = button.state, state.showsCaption || isHovered else { return [] }
      return [StripCaption(button: anchor, title: state.title, line: state.line)]
    }
  }
}

/// The caption of a strip's button that shows a state, the state's name and a line on what it does, left of the strip
/// at the button's height. Home draws it over the widgets and its utilities button, and it takes no click.
struct StripCaption {
  /// Where its button is.
  var button: Anchor<CGRect>
  var title: LocalizedStringResource
  var line: LocalizedStringResource

  static let width: CGFloat = 232
  /// From the button's target to the caption: past the strip's edge, and a little more.
  static let gap: CGFloat = 10

  struct Key: PreferenceKey {
    static var defaultValue: [StripCaption] { [] }

    static func reduce(value: inout [StripCaption], nextValue: () -> [StripCaption]) {
      value += nextValue()
    }
  }

  /// The captions to show, over `content`, in its coordinates.
  @MainActor
  static func overlay(_ captions: [StripCaption]) -> some View {
    GeometryReader { proxy in
      ForEach(captions.indices, id: \.self) { index in
        let caption = captions[index]
        let button = proxy[caption.button]
        caption.view
          .position(x: button.minX - gap - width / 2, y: button.midY)
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  private var view: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(title)
        .font(.system(size: 12.5, weight: .semibold))
        .foregroundStyle(VortexColor.primaryText)
      Text(line)
        .font(.system(size: 11.5))
        .foregroundStyle(VortexColor.secondaryText)
    }
    .fixedSize(horizontal: false, vertical: true)
    .padding(.horizontal, 12)
    .padding(.vertical, 9)
    .frame(width: Self.width, alignment: .leading)
    .background(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .fill(VortexColor.panel)
        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
    )
    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(VortexColor.line))
  }
}

/// A round button of the quiet style, a quarter smaller than the capsule's were: a 28 pt circle, lit while the pointer
/// is over it or while what it opens is out, in a 44 pt target. A button that shows a state is lit as it says: gray, a
/// ring with the symbol in the text's color, or filled in it with the symbol cut out.
struct RoundButton<Badge: View>: View {
  let symbol: String
  let label: Text
  /// The tooltip, when it says more than the label.
  var help: Text?
  /// Without one where a caption says more.
  var showsHelp = true
  var look = UtilityButtonState.Look.plain
  var isSelected = false
  /// Over other content: a soft shadow sets it off, as the app's floating toasts have.
  var isFloating = false
  let action: @MainActor () -> Void
  @ViewBuilder var badge: Badge
  @State private var isHovered = false

  var body: some View {
    let isLit = isHovered || isSelected
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(look == .filled ? VortexColor.onAccent : isLit || look == .ring ? VortexColor.primaryText : VortexColor.secondaryText)
        .frame(width: 28, height: 28)
        .background(
          Circle()
            .fill(look == .filled ? VortexColor.accent : isLit ? VortexColor.track : VortexColor.raised)
            .opacity(look == .filled && isHovered ? 0.85 : 1)
            .shadow(color: .black.opacity(isFloating ? 0.25 : 0), radius: 12, y: 4)
        )
        .overlay {
          if look == .ring {
            Circle().strokeBorder(VortexColor.primaryText, lineWidth: 1.5)
          }
        }
        .overlay(alignment: .topTrailing) { badge }
        .frame(width: VortexMetrics.hitTarget, height: VortexMetrics.hitTarget)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
    .help(showsHelp ? help ?? label : Text(verbatim: ""))
    .accessibilityLabel(label)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

extension RoundButton where Badge == EmptyView {
  init(
    symbol: String,
    label: Text,
    help: Text? = nil,
    isSelected: Bool = false,
    isFloating: Bool = false,
    action: @escaping @MainActor () -> Void
  ) {
    self.init(
      symbol: symbol, label: label, help: help, isSelected: isSelected, isFloating: isFloating, action: action
    ) { EmptyView() }
  }
}
