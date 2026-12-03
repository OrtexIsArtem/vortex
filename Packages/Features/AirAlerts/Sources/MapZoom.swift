import CoreGraphics

/// How far the tab's map is zoomed in, and to where: the whole map's frame scaled `scale` times about its top left
/// corner, then moved by `offset`, in points. From 1× to 6×; zoomed in, the map always covers its frame, so it never
/// leaves it. A view's own state: never saved.
struct MapZoom: Equatable, Sendable {
  /// Enough to read one oblast's raions.
  static let maxScale: CGFloat = 6

  var scale: CGFloat = 1
  var offset: CGSize = .zero

  var isZoomed: Bool { scale > 1 }

  /// Takes a point of the whole map's frame to where it shows.
  var transform: CGAffineTransform {
    CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: offset.width, ty: offset.height)
  }

  /// Zoomed `factor` times more about `anchor`, a point of the frame of `size`, as a pinch there does: what shows under
  /// the anchor stays under it, as far as the frame allows. The scale stays within 1× and 6×.
  func zoomed(by factor: CGFloat, at anchor: CGPoint, in size: CGSize) -> MapZoom {
    let newScale = min(max(scale * factor, 1), Self.maxScale)
    let ratio = newScale / scale
    let offset = CGSize(
      width: anchor.x - (anchor.x - offset.width) * ratio,
      height: anchor.y - (anchor.y - offset.height) * ratio
    )
    return MapZoom(scale: newScale, offset: offset).clamped(to: size)
  }

  /// Moved by `delta`, as a scroll or a drag does, as far as the frame allows.
  func panned(by delta: CGSize, in size: CGSize) -> MapZoom {
    MapZoom(scale: scale, offset: CGSize(width: offset.width + delta.width, height: offset.height + delta.height))
      .clamped(to: size)
  }

  /// The offset held so the zoomed map covers the frame of `size`: its left and top edges never come in past the
  /// frame's, nor its right and bottom ones.
  func clamped(to size: CGSize) -> MapZoom {
    let least = CGSize(width: size.width * (1 - scale), height: size.height * (1 - scale))
    return MapZoom(
      scale: scale,
      offset: CGSize(width: min(max(offset.width, least.width), 0), height: min(max(offset.height, least.height), 0))
    )
  }
}
