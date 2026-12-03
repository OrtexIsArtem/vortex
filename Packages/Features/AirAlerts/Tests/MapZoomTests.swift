import CoreGraphics
import Testing

@testable import FeatureAirAlerts

/// The tab map's zoom: from 1× to 6×, anchored where the pinch is, and the map never leaves its frame.
struct MapZoomTests {
  /// The tab's map frame.
  let size = CGSize(width: 380, height: 253)

  /// Where a point of the whole map's frame shows, and the other way.
  func shown(_ point: CGPoint, _ zoom: MapZoom) -> CGPoint { point.applying(zoom.transform) }
  func underneath(_ point: CGPoint, _ zoom: MapZoom) -> CGPoint { point.applying(zoom.transform.inverted()) }

  @Test
  func theScaleStaysBetween1And6() {
    let middle = CGPoint(x: 190, y: 126)
    #expect(MapZoom().zoomed(by: 10, at: middle, in: size).scale == MapZoom.maxScale)
    #expect(MapZoom().zoomed(by: 0.5, at: middle, in: size) == MapZoom())
    let zoomed = MapZoom().zoomed(by: 4, at: middle, in: size)
    #expect(zoomed.scale == 4 && zoomed.isZoomed)
    // Zoomed out past 1×: the whole map again, where it was.
    #expect(zoomed.zoomed(by: 0.1, at: CGPoint(x: 20, y: 200), in: size) == MapZoom())
    #expect(!MapZoom().isZoomed)
  }

  /// What shows under the pinch stays under it, step after step, away from the frame's edges.
  @Test
  func aPinchIsAnchoredWhereItIs() {
    let first = CGPoint(x: 190, y: 126)
    let start = MapZoom()
    let twice = start.zoomed(by: 2, at: first, in: size)
    #expect(twice.scale == 2)
    #expect(underneath(first, twice) == underneath(first, start))

    let second = CGPoint(x: 100, y: 50)
    let thrice = twice.zoomed(by: 1.5, at: second, in: size)
    #expect(thrice.scale == 3)
    let before = underneath(second, twice)
    let after = underneath(second, thrice)
    #expect(abs(before.x - after.x) < 0.001 && abs(before.y - after.y) < 0.001)

    // At a corner, the corner stays.
    let corner = MapZoom().zoomed(by: 3, at: .zero, in: size)
    #expect(corner.offset == .zero && shown(.zero, corner) == .zero)
  }

  /// A pan moves the map as far as the frame allows, and not at all at 1×; a pinch near an edge keeps it covered too.
  @Test
  func theMapNeverLeavesItsFrame() {
    #expect(MapZoom().panned(by: CGSize(width: 50, height: -30), in: size) == MapZoom())

    let zoomed = MapZoom().zoomed(by: 2, at: CGPoint(x: 190, y: 126), in: size)
    let moved = zoomed.panned(by: CGSize(width: 40, height: -20), in: size)
    #expect(moved.offset == CGSize(width: zoomed.offset.width + 40, height: zoomed.offset.height - 20))

    // Far past every edge: the map's corners stay on the frame's.
    let topLeft = zoomed.panned(by: CGSize(width: 5000, height: 5000), in: size)
    #expect(topLeft.offset == .zero)
    let bottomRight = zoomed.panned(by: CGSize(width: -5000, height: -5000), in: size)
    #expect(bottomRight.offset == CGSize(width: -380, height: -253))
    #expect(shown(CGPoint(x: 380, y: 253), bottomRight) == CGPoint(x: 380, y: 253))

    // Zoomed in at the right edge, then out at the middle: the anchor gives way, and the map's right edge stays on the
    // frame's instead of coming inside.
    let edge = MapZoom().zoomed(by: 3, at: CGPoint(x: 380, y: 126), in: size)
    #expect(edge.offset.width == -760 && shown(CGPoint(x: 380, y: 0), edge).x == 380)
    let out = edge.zoomed(by: 0.5, at: CGPoint(x: 190, y: 126), in: size)
    #expect(out.scale == 1.5 && out.offset.width == -190 && shown(CGPoint(x: 380, y: 0), out).x == 380)
    for zoom in [moved, topLeft, bottomRight, edge, out] {
      #expect(zoom.offset.width <= 0 && zoom.offset.width >= size.width * (1 - zoom.scale))
      #expect(zoom.offset.height <= 0 && zoom.offset.height >= size.height * (1 - zoom.scale))
    }
  }
}
