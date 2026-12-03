import SwiftUI
import VortexCore
import VortexPlatform

/// The tab's map, which a trackpad pinch zooms from 1× to 6×, anchored where the fingers are. Zoomed, a two-finger
/// scroll or a drag pans it, never past its frame, and a button in its corner glides back to the whole map. The zoom is
/// this view's own: never saved; the Home widgets' maps have none.
struct ZoomableAlertMap: View {
  let map: UkraineMap
  let areas: [String: AreaState]
  let ownOblast: Set<String>
  let showsCityNames: Bool
  @State private var zoom = MapZoom()
  /// The zoom the pinch going on started from: each change of the pinch scales it anew.
  @State private var pinchStart: MapZoom?
  /// Whether a pinch is going on. SwiftUI resets it when the pinch ends and also when it is cancelled, which `onEnded`
  /// never hears of, so the next pinch starts from the zoom on screen.
  @GestureState private var isPinching = false
  /// Where the drag going on last was.
  @State private var dragPoint: CGPoint?

  var body: some View {
    GeometryReader { proxy in
      let size = proxy.size
      AlertMapView(map: map, areas: areas, ownOblast: ownOblast, showsCityNames: showsCityNames, zoom: zoom)
        // AppKit-backed: SwiftUI on macOS 14 has no scroll events outside a scroll view.
        .overlay { ScrollDragArea { pan($0, in: size) } }
        // The pinch reaches this gesture through the area above, which takes only scrolls and drags.
        .gesture(
          MagnifyGesture()
            .updating($isPinching) { _, isPinching, _ in isPinching = true }
            .onChanged { value in
              let start = pinchStart ?? zoom
              pinchStart = start
              set(start.zoomed(by: value.magnification, at: value.startLocation, in: size))
            }
        )
        .onChange(of: isPinching) { _, isPinching in
          if !isPinching { pinchStart = nil }
        }
        .overlay(alignment: .topTrailing) {
          if zoom.isZoomed {
            ResetZoomButton {
              withAnimation(.easeOut(duration: 0.25)) { zoom = MapZoom() }
            }
            .transition(.opacity)
          }
        }
      #if DEBUG
        .onChange(of: QAMapZoom.shared.scale, initial: true) { _, scale in
          guard let scale, size.width > 0 else { return }
          zoom = MapZoom().zoomed(by: scale, at: qaAnchor(in: size), in: size)
        }
      #endif
    }
    .aspectRatio(map.bounds.width / map.bounds.height, contentMode: .fit)
    .clipped()
  }

  /// A two-finger scroll or a drag moves the zoomed map with the fingers; at 1× neither moves it.
  private func pan(_ event: ScrollDragEvent, in size: CGSize) {
    switch event {
    case let .scrolled(delta):
      // A mouse wheel's notch is about a line.
      let step: CGFloat = delta.isPrecise ? 1 : 12
      set(zoom.panned(by: CGSize(width: delta.x * step, height: delta.y * step), in: size))
    case let .pressed(point):
      dragPoint = point
    case let .dragged(point):
      if let last = dragPoint {
        set(zoom.panned(by: CGSize(width: point.x - last.x, height: point.y - last.y), in: size))
      }
      dragPoint = point
    case .released:
      dragPoint = nil
    }
  }

  /// Only a change draws the map again: a pan at 1× or past an edge changes nothing.
  private func set(_ next: MapZoom) {
    if next != zoom { zoom = next }
  }

  #if DEBUG
    /// Where QA's zoom is anchored: the middle of the person's oblast, else of the map.
    private func qaAnchor(in size: CGSize) -> CGPoint {
      let oblast = map.shapes.filter { ownOblast.contains($0.id) }.reduce(CGRect.null) { $0.union($1.path.boundingRect) }
      guard !oblast.isNull else { return CGPoint(x: size.width / 2, y: size.height / 2) }
      return CGPoint(x: oblast.midX, y: oblast.midY).applying(AlertMapView.fit(map.bounds, in: size))
    }
  #endif
}

/// Back to the whole map: a quiet round button with a large target, in the zoomed map's corner.
private struct ResetZoomButton: View {
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: "arrow.down.right.and.arrow.up.left")
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(VortexColor.primaryText)
        .frame(width: 26, height: 26)
        .background(Circle().fill(VortexColor.raised))
        .overlay(Circle().strokeBorder(VortexColor.primaryText.opacity(0.15), lineWidth: 1))
        .frame(width: VortexMetrics.hitTarget, height: VortexMetrics.hitTarget)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help(Text("Reset zoom", bundle: .module))
    .accessibilityLabel(Text("Reset zoom", bundle: .module))
  }
}
