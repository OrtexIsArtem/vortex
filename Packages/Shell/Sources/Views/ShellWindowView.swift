import ComposableArchitecture
import SwiftUI
import VortexCore

/// Everything inside the window: the sidebar and the selected tab, or a utility's cover over them, as keyboard
/// cleaning's lock screen.
struct ShellWindowView: View {
  let store: StoreOf<ShellFeature>
  @Environment(\.notchCutout) private var notchCutout
  @Environment(\.sidebarColumns) private var sidebarColumns

  var body: some View {
    let cover = store.windowCover.flatMap { FeatureViews.shared.windowCover($0.feature) }
    let isCovered = cover != nil
    let isSidebarWaiting = store.focusedFeature != nil
    ZStack {
      HStack(spacing: 0) {
        SidebarView(store: store)
          // While a tab has the focus, as Home's editor does, the sidebar dims and waits.
          .opacity(isSidebarWaiting ? 0.35 : 1)
          .allowsHitTesting(!isSidebarWaiting)
          .disabled(isSidebarWaiting)
          .animation(.easeOut(duration: 0.2), value: isSidebarWaiting)
        TabContent(store: store)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          .environment(\.notchCutout, notchCutout?.offsetBy(dx: -SidebarLayout.width(columns: sidebarColumns), dy: 0))
      }
      // Under a utility's cover the tabs stay mounted, out of sight and reach.
      .opacity(isCovered ? 0 : 1)
      .allowsHitTesting(!isCovered)
      .accessibilityHidden(isCovered)
      if let id = store.eraseConfirmation, let feature = store.features.first(where: { $0.id == id }) {
        EraseConfirmation(store: store, feature: feature)
      }
      if let cover {
        // As the window lays it out, the notch where it cuts in.
        cover
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .environment(\.notchCutout, notchCutout)
      }
    }
    .overlay(alignment: .bottom) {
      if !isCovered, let id = store.removedForUndo, let feature = store.features.first(where: { $0.id == id }) {
        UndoToast(store: store, feature: feature)
          .padding(.bottom, 16)
          .transition(.opacity)
      }
    }
    .animation(.easeOut(duration: 0.2), value: store.removedForUndo)
    // As large as the window chrome lays it out: the regular size, or the large one for the catalog and for a tab that
    // asks for it.
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .font(.system(size: 13))
    .foregroundStyle(VortexColor.primaryText)
  }
}

private struct TabContent: View {
  let store: StoreOf<ShellFeature>

  var body: some View {
    Group {
      switch store.selectedTab {
      case .settings:
        SettingsView(store: store)
      case .catalog:
        CatalogView(store: store)
      case let .catalogPage(id):
        if let feature = store.features.first(where: { $0.id == id && !$0.isBuiltIn }) {
          FeaturePageView(store: store, feature: feature)
        } else {
          CatalogView(store: store)
        }
      case let .feature(id):
        // Only a running feature's tab is made; the selected tab leaves a feature that stops.
        if store.state.isAvailable(.feature(id)), let tab = FeatureViews.shared.tab(id) {
          tab
            .environment(\.windowRequest) { request in store.send(.windowRequested(id, request)) }
            // The catalog takes the window: the tab gives its focus back first, or the catalog would wait for it.
            .environment(\.showCatalog) {
              store.send(.windowRequested(id, .regular))
              store.send(.tabSelected(.catalog))
            }
            // So does another feature's tab, as a click on its widget on Home opens it.
            .environment(\.showFeature) { feature in
              store.send(.windowRequested(id, .regular))
              store.send(.tabSelected(.feature(feature)))
            }
            .overlay(alignment: .top) {
              // Safe mode explains itself over Home, which shows no widgets meanwhile.
              if store.isSafeMode, store.features.contains(where: { $0.id == id && $0.isBuiltIn }) {
                SafeModeBanner(store: store)
                  .padding(.top, VortexMetrics.headerHeight)
                  .padding(.leading, 10)
                  .padding(.trailing, 18)
              }
            }
        } else {
          SettingsView(store: store)
        }
      }
    }
    .environment(\.homeWidgets, homeWidgets)
    .environment(\.utilitiesDock, utilitiesDock)
  }

  /// Home's utilities dock: the running utility actions in catalog order, with their words from their features, the
  /// keys of their shortcuts, their warnings and the states they switch; a button runs its action as its shortcut does.
  private var utilitiesDock: UtilitiesDock {
    let state = store.state
    let buttons = state.dockActions.compactMap { info -> UtilitiesDockButton? in
      guard let action = FeatureViews.shared.utilityActions(info.feature).first(where: { $0.id == info.id }) else {
        return nil
      }
      return UtilitiesDockButton(
        id: info.id, symbol: action.symbol, label: action.label, keys: state.dockKeys[info.id],
        warning: state.dockWarning(info), state: state.utilityButtons[info.id]
      )
    }
    return UtilitiesDock(
      buttons: buttons,
      isOpen: state.isDockOpen,
      toggle: { store.send(.dockToggled) },
      close: { store.send(.dockClosed) },
      run: { store.send(.utilityActionPressed($0)) }
    )
  }

  /// Widgets of the running features, in sidebar order, with their feature's name and symbol: Home lays them out.
  private var homeWidgets: [HomeWidget] {
    store.runningFeatures.flatMap { feature in
      FeatureViews.shared.homeWidgets(feature.id).map { widget in
        var widget = widget
        widget.featureTitle = feature.title
        widget.featureSymbol = feature.symbol
        return widget
      }
    }
  }
}

/// Feature icons in the user's order, then the catalog and settings, kept at the bottom. Icons are reordered by
/// dragging one onto another, and scroll when there are more than fit. While they don't fit one column, the arrow at the
/// top, ‹ ›, switches to two (`SidebarLayout`): the icons go left to right, then down, and the catalog and Settings sit
/// side by side.
private struct SidebarView: View {
  let store: StoreOf<ShellFeature>
  /// As the window has them, which grows by the second column, half at each side.
  @Environment(\.sidebarColumns) private var columns

  var body: some View {
    let spacing = SidebarLayout.spacing
    let grid = Array(repeating: GridItem(.fixed(VortexMetrics.hitTarget), spacing: spacing), count: columns)
    let bottom = columns > 1 ? AnyLayout(HStackLayout(spacing: spacing)) : AnyLayout(VStackLayout(spacing: spacing))
    VStack(spacing: spacing) {
      ScrollView(.vertical, showsIndicators: false) {
        LazyVGrid(columns: grid, spacing: spacing) {
          ForEach(store.sidebarFeatures) { feature in
            SidebarButton(
              symbol: feature.symbol,
              title: Text(feature.title),
              isSelected: store.selectedTab == .feature(feature.id),
              // A permission the feature needs is off.
              warning: store.state.permissionOff(for: feature)
            ) {
              store.send(.tabSelected(.feature(feature.id)))
            }
            .reorderable(feature.id, in: store)
            .contextMenu {
              // A built-in feature has no page in the catalog and can't be removed: it has no menu.
              if !feature.isBuiltIn {
                let title = String(localized: feature.title)
                Button {
                  store.send(.tabSelected(.catalogPage(feature.id)))
                } label: {
                  Text("About \(title)", bundle: .module)
                }
                Button {
                  store.send(.featureRemoved(feature.id))
                } label: {
                  Text("Remove \(title)", bundle: .module)
                }
              }
            }
          }
        }
      }
      .scrollBounceBehavior(.basedOnSize)
      bottom {
        SidebarButton(
          symbol: "puzzlepiece.extension",
          title: Text("Features", bundle: .module),
          isSelected: store.selectedTab.isCatalog,
          // A feature is new, stopped after a crash, or waits in safe mode.
          hasDot: store.catalogDot
        ) {
          store.send(.tabSelected(.catalog))
        }
        SidebarButton(
          symbol: "gearshape",
          title: Text("Settings", bundle: .module),
          isSelected: store.selectedTab == .settings
        ) {
          store.send(.tabSelected(.settings))
        }
      }
    }
    .padding(.top, VortexMetrics.headerHeight)
    .padding(.bottom, SidebarLayout.bottomMargin)
    .frame(width: SidebarLayout.width(columns: columns))
    // In the header, centered over the columns: the window grows or shrinks by half a column at each side, so the arrow
    // keeps its place under the pointer.
    .overlay(alignment: .top) {
      if store.showsSidebarArrow {
        SidebarArrow(columns: columns) { store.send(.sidebarArrowTapped) }
          .frame(height: VortexMetrics.headerHeight)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Text("Sections", bundle: .module))
  }
}

/// The arrow at the sidebar's top while its icons don't fit one column, an expand control: two chevrons pointing out,
/// ‹ ›, for two columns, and in, › ‹, for one again. Small, in a 44 pt target.
struct SidebarArrow: View {
  let columns: Int
  let action: () -> Void
  @State private var isHovered = false

  /// Its chevrons, left to right: pointing out in one column, ‹ ›, and in, › ‹, in two.
  static func chevrons(columns: Int) -> [String] {
    columns > 1 ? ["chevron.right", "chevron.left"] : ["chevron.left", "chevron.right"]
  }

  var body: some View {
    let isTwo = columns > 1
    Button(action: action) {
      HStack(spacing: 2) {
        ForEach(Self.chevrons(columns: columns), id: \.self) { Image(systemName: $0) }
      }
      .font(.system(size: 10, weight: .semibold))
      .foregroundStyle(isHovered ? VortexColor.secondaryText : VortexColor.tertiaryText)
      .frame(width: VortexMetrics.hitTarget, height: VortexMetrics.hitTarget)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
    .help(isTwo ? Text("Show the icons in one column", bundle: .module) : Text("Show the icons in two columns", bundle: .module))
    .accessibilityLabel(isTwo ? Text("One column", bundle: .module) : Text("Two columns", bundle: .module))
  }
}

private struct SidebarButton: View {
  let symbol: String
  let title: Text
  let isSelected: Bool
  /// A yellow dot on the icon: decoration with its own tooltip ("Notifications are off"); a click on it opens the tab
  /// like the icon.
  var warning: Permission?
  /// A plain dot on the icon: something there waits for the user.
  var hasDot = false
  let action: () -> Void
  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 16))
        .frame(width: VortexMetrics.hitTarget, height: VortexMetrics.hitTarget)
        .foregroundStyle(foreground)
        .background(
          RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(isSelected ? VortexColor.raised : .clear)
        )
        .overlay(alignment: .topTrailing) {
          if let warning {
            WarningMark(warning, style: .dot).padding(9)
          } else if hasDot {
            Circle()
              .fill(VortexColor.accent)
              .frame(width: 6, height: 6)
              .padding(11)
              .accessibilityHidden(true)
          }
        }
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
    .help(title)
    .accessibilityLabel(title)
    .accessibilityValue(warning.map { Text($0.offLabel) } ?? Text(verbatim: ""))
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private var foreground: Color {
    if isSelected { return VortexColor.primaryText }
    return isHovered ? VortexColor.secondaryText : VortexColor.tertiaryText
  }
}

extension View {
  /// Lets a feature's row or icon be dragged onto another one to reorder features.
  /// Only feature ids of this app count as a drop; anything else is refused.
  func reorderable(_ id: FeatureID, in store: StoreOf<ShellFeature>) -> some View {
    draggable(id)
      .dropDestination(for: String.self) { items, _ in
        guard let dragged = items.first, store.features.contains(where: { $0.id == dragged }) else { return false }
        store.send(.featureDropped(dragged, onto: id))
        return true
      }
  }
}
