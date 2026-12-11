import SwiftUI
import VortexCore

/// A widget on the grid: its card at its cells, the widget laid out inside at its size. Outside the editor a click on
/// the card's own spots opens its feature's tab where the widget opts in, and a hold the editor with the widget
/// selected; in the editor it can be dragged to other cells.
struct HomeWidgetCard: View {
  let widget: HomeWidget
  let placement: Placement
  let isEditing: Bool
  /// How far the pointer has dragged the card so far.
  var dragOffset: CGSize = .zero
  var onDrag: (CGSize) -> Void = { _ in }
  var onDrop: (CGSize) -> Void = { _ in }
  /// A click on the card's own spots, outside the editor: the widget's feature's tab, where it opts in.
  var open: (@MainActor () -> Void)?
  /// A hold on the card's own spots, outside the editor: the editor opens with the widget selected.
  var edit: @MainActor () -> Void = {}
  /// In the editor: whether the widget is selected, its ring kept, and a click that selects it.
  var isSelected = false
  var select: () -> Void = {}
  let remove: () -> Void

  var body: some View {
    let frame = HomeGrid.frame(column: placement.column, row: placement.row, size: placement.size)
    WidgetFace(view: widget.view, size: placement.size)
      .modifier(EditorChrome(
        isEditing: isEditing, isSelected: isSelected, cornerRadius: 18, inset: 0, widget: widget, select: select,
        remove: remove
      ))
      .press(isEnabled: !isEditing, click: open, hold: edit)
      .offset(x: frame.minX + dragOffset.width, y: frame.minY + dragOffset.height)
      .gesture(
        DragGesture(minimumDistance: 3, coordinateSpace: .global)
          .onChanged { onDrag($0.translation) }
          .onEnded { onDrop($0.translation) },
        including: isEditing ? .all : .subviews
      )
  }
}

/// A widget's view, the widget itself or its sample, laid out at its size on its card, as `HomeWidgetPreview` shows it
/// too.
struct WidgetFace: View {
  let view: AnyView
  let size: HomeWidgetSize

  var body: some View {
    view.homeWidgetCard(size: size)
  }
}

extension HomeWidget {
  /// What the editor's panel and the copy where Add would put the widget show: its sample, else the widget itself.
  var editorView: AnyView {
    sample ?? view
  }

  /// What a click on the widget's own spots does outside the editor: shows its feature's tab where the widget opts in
  /// (`opensTab`) and the shell can; nothing otherwise.
  @MainActor
  func open(_ showFeature: (@MainActor (FeatureID) -> Void)?) -> (@MainActor () -> Void)? {
    guard opensTab, let showFeature else { return nil }
    return { showFeature(feature) }
  }
}

/// The copy of a widget from the panel, at its real size where it would go: faint, outlined, with its name and size.
struct WidgetCopy: View {
  let widget: HomeWidget
  let size: HomeWidgetSize

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
    WidgetFace(view: widget.editorView, size: size)
      .opacity(0.45)
      .overlay(shape.strokeBorder(VortexColor.secondaryText, style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
      .overlay(alignment: .bottom) {
        Text(verbatim: "\(String(localized: widget.title)) · \(size.label)")
          .font(.system(size: 11).monospacedDigit())
          .foregroundStyle(VortexColor.secondaryText)
          .padding(.horizontal, 8)
          .padding(.vertical, 3)
          .background(Capsule().fill(VortexColor.windowBackground.opacity(0.85)))
          .padding(.bottom, 10)
      }
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }
}

/// The copy of a notch row widget from the panel, in the free row it would go to: faint, outlined.
struct NotchRowCopy: View {
  let widget: HomeWidget

  var body: some View {
    widget.editorView
      .opacity(0.45)
      .overlay(
        RoundedRectangle(cornerRadius: 14, style: .continuous)
          .strokeBorder(VortexColor.secondaryText, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
          .padding(8)
      )
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }
}

/// In the editor a widget doesn't answer the pointer: a click selects it. Under the pointer, or with the keyboard's focus
/// (Tab), it shows a 1 pt ring and "−" at its top left corner, and the ring stays while it is selected; Delete removes
/// it too.
struct EditorChrome: ViewModifier {
  let isEditing: Bool
  var isSelected = false
  let cornerRadius: CGFloat
  /// How far inside the widget's edges the ring is drawn.
  let inset: CGFloat
  let widget: HomeWidget
  var select: () -> Void = {}
  let remove: () -> Void
  @State private var isHovered = false
  @FocusState private var isFocused: Bool

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    let showsChrome = isEditing && (isHovered || isFocused)
    content
      .allowsHitTesting(!isEditing)
      .accessibilityHidden(isEditing)
      .overlay {
        if isEditing {
          // Takes the pointer, and VoiceOver, instead of the widget.
          Color.clear
            .contentShape(shape)
            .onTapGesture(perform: select)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: "\(String(localized: widget.featureTitle)), \(String(localized: widget.title))"))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityAction(named: Text("Remove from Home", bundle: .module), remove)
        }
      }
      .overlay {
        if showsChrome || isEditing && isSelected {
          shape.fill(VortexColor.primaryText.opacity(0.02))
            .overlay(shape.strokeBorder(VortexColor.primaryText.opacity(0.28), lineWidth: 1))
            .padding(inset)
            .allowsHitTesting(false)
        }
      }
      .overlay(alignment: .topLeading) {
        if showsChrome {
          // The circle 8 pt out of the corner, its 44 pt target around it.
          RemoveButton(action: remove).offset(x: inset - 20, y: inset - 20)
        }
      }
      // After the "−", so reaching for it keeps the widget under the pointer.
      .onHover { isHovered = $0 }
      .focusable(isEditing)
      .focused($isFocused)
      .focusEffectDisabled()
      .onKeyPress(keys: [.delete, .deleteForward]) { _ in
        guard isEditing else { return .ignored }
        remove()
        return .handled
      }
  }
}

/// The widget's "−" in the editor.
private struct RemoveButton: View {
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: "minus")
        .font(.system(size: 9, weight: .bold))
        .foregroundStyle(VortexColor.windowBackground)
        .frame(width: 20, height: 20)
        .background(Circle().fill(VortexColor.tertiaryText))
        .frame(width: VortexMetrics.hitTarget, height: VortexMetrics.hitTarget)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help(Text("Remove from Home", bundle: .module))
    .accessibilityLabel(Text("Remove from Home", bundle: .module))
  }
}
